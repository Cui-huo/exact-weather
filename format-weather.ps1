# Weather display formatter — v6.0
# 展示层：支持高德 + wttr.in 双数据源
# 确保国家+地区格式正确 (最终兜底由 validate-china-prefix.ps1 完成)

param(
    [string]$WeatherJson,
    [string]$OriginalCity,
    [string]$OriginalCountry = ""
)

# Convert JSON to object
$weatherData = $WeatherJson | ConvertFrom-Json

# ========== 数据源探测 ==========
$isAmap = ($weatherData.status -eq '1')

if ($isAmap) {
    # ===== 高德 API 格式 =====
    $city = if ($weatherData.forecasts) { $weatherData.forecasts[0].city } else { $OriginalCity }

    # 高德 extensions=all 返回 forecasts，extensions=base 返回 lives
    # 当前使用 extensions=all，故从 forecasts.casts[0] 取今日数据作为"当前天气"
    $hasLives = ($weatherData.lives -and $weatherData.lives.Count -gt 0)
    $forecast = $weatherData.forecasts[0].casts[0]

    if ($hasLives) {
        $live = $weatherData.lives[0]
        $temp = $live.temperature
        $feelsLike = $temp
        $humidity = $live.humidity
        $weatherDesc = $live.weather
        $windDir = $live.winddirection
        $windSpeed = $live.windpower
        $reportTime = $live.reporttime
    } else {
        # 仅有 forecasts 时，用今日预报数据
        $temp = "$($forecast.nighttemp)~$($forecast.daytemp)"
        $feelsLike = $temp
        $humidity = 'N/A'
        $weatherDesc = "$($forecast.dayweather) / $($forecast.nightweather)"
        $windDir = $forecast.daywind
        $windSpeed = $forecast.daypower
        $reportTime = $weatherData.forecasts[0].reporttime
    }

    # Display location
    if ($OriginalCountry -eq 'CN' -or $OriginalCountry -eq 'China' -or $OriginalCountry -eq '中国') {
        $displayLocation = "中国 $city"
    } elseif ($OriginalCountry) {
        $displayLocation = "$OriginalCountry $city"
    } else {
        $displayLocation = $city
    }

    $todayMax = $forecast.daytemp
    $todayMin = $forecast.nighttemp
    $dayWeather = $forecast.dayweather
    $nightWeather = $forecast.nightweather

    $output = @"
📍 $displayLocation
🌡️  温度: $temp°C
💧 湿度: $humidity
🌤️  天气: $weatherDesc
💨 风力: $windDir $windSpeed
📊 更新时间: $reportTime

---

📅 今日预报
最高 ${todayMax}°C / 最低 ${todayMin}°C
☀️ 白天: $dayWeather | 🌙 夜间: $nightWeather

⏰ 未来几日:
"@
    # Multi-day forecast
    $casts = $weatherData.forecasts[0].casts
    for ($i = 1; $i -lt [Math]::Min(4, $casts.Count); $i++) {
        $c = $casts[$i]
        $output += "`n$($c.date) | $($c.week) | $($c.dayweather) | $($c.daytemp)°C / $($c.nighttemp)°C"
    }
} else {
    # ===== wttr.in 格式 (保持原有逻辑) =====
    $location = $weatherData.nearest_area[0]
    $country = $location.country[0].value
    $areaName = $location.areaName[0].value
    $region = $location.region[0].value

    # Display location
    function Get-DisplayLocation {
        param($OrigCity, $OrigCountry, $DetectedCountry, $AreaName, $Region)

        if ($OrigCity -match '^(台湾|台北|高雄|台中|台南|桃园|新北|金门|马祖|基隆|新竹|嘉义|彰化|屏东|宜兰|花莲|台东|澎湖|南投|苗栗|云林)$') {
            return "中国 $OrigCity"
        }
        if ($OrigCity -match '^(香港|香港岛|九龙|新界)$') { return "中国 香港" }
        if ($OrigCity -match '^澳门$') { return "中国 澳门" }
        if ($OrigCountry -eq 'CN' -or $OrigCountry -eq 'China' -or $OrigCountry -eq '中国') { return "中国 $OrigCity" }
        if ($OrigCountry) {
            $countryMap = @{ 'US'='美国'; 'USA'='美国'; 'UK'='英国'; 'GB'='英国'; 'FR'='法国'; 'France'='法国'; 'JP'='日本'; 'Japan'='日本'; 'KR'='韩国'; 'Korea'='韩国' }
            $cnCountry = $countryMap[$OrigCountry]
            if ($cnCountry) { return "$cnCountry $OrigCity" }
            return "$OrigCountry $OrigCity"
        }
        return "$DetectedCountry $OrigCity"
    }

    $current = $weatherData.current_condition[0]
    $temp = $current.temp_C
    $feelsLike = $current.FeelsLikeC
    $humidity = $current.humidity
    $weatherDesc = $current.weatherDesc[0].value
    $windSpeed = $current.windspeedKmph
    $windDir = $current.winddir16Point
    $pressure = $current.pressure
    $uvIndex = $current.uvIndex

    $displayLocation = Get-DisplayLocation -OrigCity $OriginalCity -OrigCountry $OriginalCountry -DetectedCountry $country -AreaName $areaName -Region $region

    $output = @"
📍 $displayLocation
🌡️  温度: ${temp}°C (体感 ${feelsLike}°C)
💧 湿度: ${humidity}%
🌤️  天气: $weatherDesc
💨 风力: $windDir ${windSpeed} km/h
📊 气压: ${pressure} hPa
☀️  UV指数: $uvIndex

---

📅 今日预报
"@

    $today = $weatherData.weather[0]
    $output += "最高 $($today.maxtempC)°C / 最低 $($today.mintempC)°C"
    if ($today.astronomy) {
        $astro = $today.astronomy[0]
        $output += "`n🌅 日出: $($astro.sunrise) | 🌇 日落: $($astro.sunset)"
    }

    $output += "`n`n⏰ 今日时段:"
    $hourly = $today.hourly
    $keyHours = $hourly | Where-Object { $_.time -in @('900','1200','1500','1800') }
    foreach ($hour in $keyHours) {
        $time = switch ($hour.time) { '900' { '09:00' } '1200' { '12:00' } '1500' { '15:00' } '1800' { '18:00' } default { $hour.time } }
        $hourTemp = $hour.tempC
        $hourDesc = $hour.weatherDesc[0].value
        $hourRain = $hour.chanceofrain
        $output += "`n$time | ${hourTemp}°C | $hourDesc | 降雨几率 ${hourRain}%"
    }
}

return $output
