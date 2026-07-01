# query-weather.ps1 — 统一入口 (v6.0)
# 内部流水线: 查询层 → 展示层 → 确认层
# 输出: 最终格式化文本（已通过确认层校验）

param(
    [string]$City,
    [string]$Country,
    [double]$Lat,
    [double]$Lon
)

# 强制 UTF-8 输出，避免中文/emoji 乱码
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = [Text.Encoding]::UTF8

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot

# ========== Step 1: 查询层 — weather.ps1 (子进程，因其有 exit 逻辑) ==========
$weatherArgs = @()
if ($City)    { $weatherArgs += '-City';    $weatherArgs += $City }
if ($Country) { $weatherArgs += '-Country'; $weatherArgs += $Country }
if ($PSBoundParameters.ContainsKey('Lat') -and $Lat) {
    $weatherArgs += '-Lat'; $weatherArgs += $Lat.ToString('F6')
}
if ($PSBoundParameters.ContainsKey('Lon') -and $Lon) {
    $weatherArgs += '-Lon'; $weatherArgs += $Lon.ToString('F6')
}

$weatherScript = Join-Path $scriptRoot 'weather.ps1'
$json = & powershell -NoProfile -ExecutionPolicy Bypass -File $weatherScript @weatherArgs
if ($LASTEXITCODE -ne 0 -or -not $json) {
    Write-Error "weather.ps1 failed (exit code: $LASTEXITCODE)"
    exit 1
}
$json = ($json | Out-String).Trim()

# ========== Step 2: 展示层 — format-weather.ps1 (进程内 splat，避免 JSON 参数截断) ==========
$formatScript = Join-Path $scriptRoot 'format-weather.ps1'
$formatArgs = @{ WeatherJson = $json }
if ($City)    { $formatArgs['OriginalCity'] = $City }
if ($Country) { $formatArgs['OriginalCountry'] = $Country }
$formatted = & $formatScript @formatArgs
$formatted = ($formatted | Out-String).Trim()

# ========== Step 3: 确认层 — validate-china-prefix.ps1 (进程内) ==========
$confirmScript = Join-Path $scriptRoot 'validate-china-prefix.ps1'
$final = & $confirmScript -Text $formatted
$final = ($final | Out-String).Trim()

# ========== 输出最终文本 ==========
Write-Output $final
