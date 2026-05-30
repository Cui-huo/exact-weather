# Taiwan weather display formatter
# Ensures "中国 台湾" format for Taiwan regions while using Taiwan-only queries for wttr.in

param(
    [string]$WeatherJson,
    [string]$OriginalCity,
    [string]$OriginalCountry = ""
)

# Convert JSON to object
$weatherData = $WeatherJson | ConvertFrom-Json

# Get location info from weather data
$location = $weatherData.nearest_area[0]
$country = $location.country[0].value
$areaName = $location.areaName[0].value
$region = $location.region[0].value

# Format display location based on original input and detected location
function Get-DisplayLocation {
    param($OrigCity, $OrigCountry, $DetectedCountry, $AreaName, $Region)
    
    # Taiwan special handling: always show "中国 台湾" regardless of query format
    if ($OrigCity -match '^(台湾|台北|高雄|台中|台南|桃园|新北|金门|马祖)$') {
        return "中国 台湾"
    }
    
    # Hong Kong and Macau
    if ($OrigCity -match '^(香港|香港岛|九龙|新界)$') {
        return "中国 香港"
    }
    if ($OrigCity -match '^澳门$') {
        return "中国 澳门"
    }
    
    # China mainland
    if ($OrigCountry -eq 'CN' -or $OrigCountry -eq 'China' -or $OrigCountry -eq '中国') {
        return "中国 $OrigCity"
    }
    
    # Other countries
    if ($OrigCountry) {
        $countryMap = @{
            'US' = '美国'
            'USA' = '美国' 
            'UK' = '英国'
            'GB' = '英国'
            'FR' = '法国'
            'France' = '法国'
            'JP' = '日本'
            'Japan' = '日本'
            'KR' = '韩国'
            'Korea' = '韩国'
        }
        $cnCountry = $countryMap[$OrigCountry]
        if ($cnCountry) {
            return "$cnCountry $OrigCity"
        }
        return "$OrigCountry $OrigCity"
    }
    
    # Default: use detected info
    return "$DetectedCountry $OrigCity"
}

# Get current weather
$current = $weatherData.current_condition[0]
$temp = $current.temp_C
$feelsLike = $current.FeelsLikeC
$humidity = $current.humidity
$weatherDesc = $current.weatherDesc[0].value
$windSpeed = $current.windspeedKmph
$windDir = $current.winddir16Point
$pressure = $current.pressure
$uvIndex = $current.uvIndex

# Format output
$displayLocation = Get-DisplayLocation -OrigCity $OriginalCity -OrigCountry $OriginalCountry -DetectedCountry $country -AreaName $areaName -Region $region

$output = @"
📍 $displayLocation
🌡️  温度: $temp°C (体感 $feelsLike°C)
💧 湿度: $humidity%
🌤️  天气: $weatherDesc
💨 风力: $windDir $windSpeed km/h
📊 气压: $pressure hPa
☀️  UV指数: $uvIndex

---

📅 今日预报
"@

# Add today's forecast
$today = $weatherData.weather[0]
$output += "最高 $today.maxtempC°C / 最低 $today.mintempC°C"
if ($today.astronomy) {
    $astro = $today.astronomy[0]
    $output += "`n🌅 日出: $($astro.sunrise) | 🌇 日落: $($astro.sunset)"
}

# Add hourly forecast for key periods
$output += "`n`n⏰ 今日时段:"
$hourly = $today.hourly
$keyHours = $hourly | Where-Object { $_.time -in @('900', '1200', '1500', '1800') }
foreach ($hour in $keyHours) {
    $time = switch ($hour.time) {
        '900' { '09:00' }
        '1200' { '12:00' }
        '1500' { '15:00' }
        '1800' { '18:00' }
        default { $hour.time }
    }
    $hourTemp = $hour.tempC
    $hourDesc = $hour.weatherDesc[0].value
    $hourRain = $hour.chanceofrain
    $output += "`n$time | $hourTemp°C | $hourDesc | 降雨几率 $hourRain%"
}

return $output