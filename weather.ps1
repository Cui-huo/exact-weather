param(
    [string]$City,
    [string]$Country,
    [double]$Lat,
    [double]$Lon
)

$ErrorActionPreference = 'Stop'

$envFile = Join-Path $PSScriptRoot '.env'
if (Test-Path $envFile) {
    $line = Get-Content $envFile | Where-Object { $_ -match '^AMAP_KEY=' } | Select-Object -First 1
    if ($line) { $AMAP_KEY = $line.Split('=', 2)[1].Trim() }
}
if (-not $AMAP_KEY) {
    Write-Error "AMAP_KEY not found"
    exit 1
}

function QueryAmap($adcode) {
    $url = "https://restapi.amap.com/v3/weather/weatherInfo?key=$AMAP_KEY&city=$adcode&extensions=all"
    $res = Invoke-RestMethod -Uri $url -UseBasicParsing
    if ($res.status -ne '1') { Write-Error "amap fail: $($res.info)"; return $null }
    return $res
}

function QueryWttr($query) {
    $url = "https://wttr.in/$query`?format=j1"
    try {
        $result = Invoke-RestMethod -Uri $url -UseBasicParsing -TimeoutSec 10
        return $result
    }
    catch { Write-Error "wttr fail: $_"; return $null }
}

# ========== Lat/Lon mode (highest priority) ==========
if ($Lat -and $Lon) {
    $lonStr = $Lon.ToString('F6')
    $latStr = $Lat.ToString('F6')
    # Try Amap regeo first
    $regeo = Invoke-RestMethod -Uri "https://restapi.amap.com/v3/geocode/regeo?key=$AMAP_KEY&location=$lonStr,$latStr" -UseBasicParsing
    $adcode = ''
    if ($regeo.regeocode -and $regeo.regeocode.addressComponent) {
        $adcode = $regeo.regeocode.addressComponent.adcode
    }
    # If valid China adcode, use Amap; else use wttr.in
    if ($adcode -and ($adcode -match '^[1-6]\d{5}$')) {
        $r = QueryAmap $adcode
        if ($r) { $r | ConvertTo-Json -Depth 5 -Compress; exit 0 }
    }
    $r = QueryWttr "$latStr,$lonStr"
    if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
    exit 0
}

# ========== Special regions: HK, Macau, Taiwan → always wttr.in ==========
# Amap geocoding supports these regions (7xxxxx / 8xxxxx adcodes)
# but the weather API returns empty data (no temp/humidity/etc.)

# Taiwan cities → lat,lon for wttr.in (经纬度查询避免中文城市名误解析到辽宁)
$taiwanCoords = @{
    '台湾' = '23.6978,120.9605'
    '台北' = '25.0330,121.5654'
    '高雄' = '22.6273,120.3014'
    '台中' = '24.1477,120.6736'
    '台南' = '22.9999,120.2269'
    '桃园' = '24.9936,121.3010'
    '新北' = '25.0120,121.4657'
    '金门' = '24.4367,118.3180'
    '马祖' = '26.1500,119.9333'
    '基隆' = '25.1276,121.7392'
    '新竹' = '24.8039,120.9647'
    '嘉义' = '23.4800,120.4491'
    '彰化' = '24.0734,120.5130'
    '屏东' = '22.6761,120.4943'
    '宜兰' = '24.7570,121.7530'
    '花莲' = '23.9769,121.6040'
    '台东' = '22.7583,121.1444'
    '澎湖' = '23.5711,119.5793'
    '南投' = '23.9088,120.6860'
    '苗栗' = '24.5643,120.8203'
    '云林' = '23.7092,120.4313'
}

function GetTaiwanCoords($cityName) {
    if ($taiwanCoords.ContainsKey($cityName)) { return $taiwanCoords[$cityName] }
    return $null
}

function GetHkMacauSuffix($cityName) {
    if ($cityName -match '^(香港|香港岛|九龙|新界)$') { return ',Hong+Kong' }
    if ($cityName -match '^澳门$') { return ',Macau' }
    return ''
}

function IsSpecialRegion($cityName) {
    if (GetTaiwanCoords $cityName) { return $true }
    if (GetHkMacauSuffix $cityName) { return $true }
    return $false
}

# ========== City + Country mode ==========
if ($City -and $Country) {
    # Special regions under CN → skip Amap, go directly to wttr.in
    if (($Country -eq 'CN' -or $Country -eq 'China' -or $Country -eq '中国') -and (IsSpecialRegion $City)) {
        $coords = GetTaiwanCoords $City
        if ($coords) {
            # Taiwan: use lat,lon to avoid wttr.in misrouting to Liaoning
            $r = QueryWttr $coords
        } else {
            # HK/Macau: use city name + suffix
            $suffix = GetHkMacauSuffix $City
            $wttrQ = [System.Uri]::EscapeDataString($City) + $suffix
            $r = QueryWttr $wttrQ
        }
        if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
        exit 0
    }
    # China (mainland)
    if ($Country -eq 'CN' -or $Country -eq 'China' -or $Country -eq '中国') {
        $enc = [System.Uri]::EscapeDataString($City)
        $geo = Invoke-RestMethod -Uri "https://restapi.amap.com/v3/geocode/geo?key=$AMAP_KEY&address=$enc" -UseBasicParsing
        if ($geo.geocodes -and $geo.geocodes.Count -gt 0) {
            $adcode = $geo.geocodes[0].adcode
            if ($adcode -and ($adcode -match '^[1-6]\d{5}$')) {
                $r = QueryAmap $adcode
                if ($r) { $r | ConvertTo-Json -Depth 5 -Compress; exit 0 }
            }
        }
        # Fallback to wttr.in if Amap fails
        $r = QueryWttr "$City+$Country"
        if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
        exit 0
    }
    # Non-China: directly use wttr.in with "City,Country" format
    $wttrQ = [System.Uri]::EscapeDataString("$City,$Country")
    $r = QueryWttr $wttrQ
    if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
    exit 0
}

# ========== City only mode (backward compatibility) ==========
if ($City) {
    # Special regions: skip Amap (returns empty weather), go directly to wttr.in
    if (IsSpecialRegion $City) {
        $coords = GetTaiwanCoords $City
        if ($coords) {
            $wttrQ = $coords
        } else {
            $suffix = GetHkMacauSuffix $City
            $wttrQ = [System.Uri]::EscapeDataString($City) + $suffix
        }
        $r = QueryWttr $wttrQ
        if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
        exit 0
    }
    # Try Amap geocoding for Chinese cities
    if ($City -match '[\u4e00-\u9fff]') {
        $enc = [System.Uri]::EscapeDataString($City)
        $geo = Invoke-RestMethod -Uri "https://restapi.amap.com/v3/geocode/geo?key=$AMAP_KEY&address=$enc" -UseBasicParsing
        if ($geo.geocodes -and $geo.geocodes.Count -gt 0) {
            $adcode = $geo.geocodes[0].adcode
            if ($adcode -and ($adcode -match '^[1-6]\d{5}$')) {
                $r = QueryAmap $adcode
                if ($r) { $r | ConvertTo-Json -Depth 5 -Compress; exit 0 }
            }
        }
    }
    # Default to wttr.in
    $wttrQ = [System.Uri]::EscapeDataString($City)
    $r = QueryWttr $wttrQ
    if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
    exit 0
}

# ========== Default: Beijing ==========
$r = QueryAmap '110000'
if ($r) { $r | ConvertTo-Json -Depth 5 -Compress }
