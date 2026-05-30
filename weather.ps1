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
        # Normalize Taiwan to 中国台湾 for all outputs - check the result, not the query!
        if ($result) {
            # Convert JSON string and replace ALL occurrences of "Taiwan" with "中国台湾"
            $jsonStr = $result | ConvertTo-Json -Depth 5 -Compress
            # Always replace "Taiwan" with "中国台湾" in the output
            $jsonStr = [regex]::Replace($jsonStr, 'Taiwan', '中国台湾')
            return $jsonStr
        }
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
# wttr.in resolves these correctly without ",China" suffix.
function GetSpecialRegionSuffix($cityName) {
    if ($cityName -match '^(香港 | 香港岛 | 九龙 | 新界)$') { return ',Hong+Kong' }
    if ($cityName -match '^澳门$') { return ',Macau' }
    # Taiwan province and its cities - use region name only for wttr.in to avoid CN,Taiwan routing to Liaoning
    if ($cityName -match '^(台湾 | 台北 | 高雄 | 台中 | 台南 | 桃园 | 新北 | 金门 | 马祖)$') { return ',Taiwan' }
    return ''
}

# ========== City + Country mode ==========
if ($City -and $Country) {
    # Special regions under CN → skip Amap, go directly to wttr.in
    if (($Country -eq 'CN' -or $Country -eq 'China' -or $Country -eq '中国') -and ($suffix = GetSpecialRegionSuffix $City)) {
        $wttrQ = [System.Uri]::EscapeDataString($City) + $suffix
        $r = QueryWttr $wttrQ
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
    if ($suffix = GetSpecialRegionSuffix $City) {
        $wttrQ = [System.Uri]::EscapeDataString($City) + $suffix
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
