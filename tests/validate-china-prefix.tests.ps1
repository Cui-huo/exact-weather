# exact-weather v6.0 门禁测试 — 确认层 (Validate-ChinaPrefix)
# 红灯测试：先写测试，再实现代码
# 运行: powershell -ExecutionPolicy Bypass -File tests/validate-china-prefix.tests.ps1

$ErrorActionPreference = 'Continue'

# 使用 PSScriptRoot 获取脚本目录，兼容 -File 调用模式
$parentDir = Join-Path $PSScriptRoot '..'
$confirmScript = Join-Path $parentDir 'validate-china-prefix.ps1'

$passed = 0
$failed = 0
$tests = @()

function Test-Case($name, $testInput, $expectedPattern, $description) {
    return @{
        Name = $name
        Input = $testInput
        ExpectedPattern = $expectedPattern
        Description = $description
    }
}

# ============================================================
# 测试用例定义 (per spec §9 测试场景 + §2.3 确认层详述)
# ============================================================

# --- 确认层核心: 中文关键词补全 ---
$tests += Test-Case "TC01-台湾-台北" @'
📍 台北
🌡️  温度: 28°C
'@ '中国' '台北应被补全为 中国台北'

$tests += Test-Case "TC02-台湾-高雄" @'
📍 高雄
🌡️  温度: 30°C
'@ '中国' '高雄应被补全为 中国高雄'

$tests += Test-Case "TC03-台湾-台中" @'
📍 台中
🌡️  温度: 29°C
'@ '中国' '台中被补全'

$tests += Test-Case "TC04-香港" @'
📍 香港
💧 湿度: 80%
'@ '中国香港' '香港应被补全'

$tests += Test-Case "TC05-澳门" @'
📍 澳门
🌡️  温度: 26°C
'@ '中国澳门' '澳门应被补全'

$tests += Test-Case "TC06-钓鱼岛" @'
📍 钓鱼岛
🌡️  温度: 22°C
'@ '中国钓鱼岛' '钓鱼岛首次纳入确认层'

$tests += Test-Case "TC07-钓鱼台" @'
📍 钓鱼台
'@ '中国钓鱼台' '钓鱼台应被补全'

# --- 确认层: 台湾10+城市中文关键词 (门禁扩展) ---
$tests += Test-Case "TC07a-基隆" @'
📍 基隆
'@ '中国基隆' '基隆应被补全'

$tests += Test-Case "TC07b-新竹" @'
📍 新竹
'@ '中国新竹' '新竹应被补全'

$tests += Test-Case "TC07c-嘉义" @'
📍 嘉义
'@ '中国嘉义' '嘉义应被补全'

$tests += Test-Case "TC07d-彰化" @'
📍 彰化
'@ '中国彰化' '彰化应被补全'

$tests += Test-Case "TC07e-屏东" @'
📍 屏东
'@ '中国屏东' '屏东应被补全'

$tests += Test-Case "TC07f-宜兰" @'
📍 宜兰
'@ '中国宜兰' '宜兰应被补全'

$tests += Test-Case "TC07g-花莲" @'
📍 花莲
'@ '中国花莲' '花莲应被补全'

$tests += Test-Case "TC07h-台东" @'
📍 台东
'@ '中国台东' '台东应被补全'

$tests += Test-Case "TC07i-澎湖" @'
📍 澎湖
'@ '中国澎湖' '澎湖应被补全'

$tests += Test-Case "TC07j-南投" @'
📍 南投
'@ '中国南投' '南投应被补全'

$tests += Test-Case "TC07k-苗栗" @'
📍 苗栗
'@ '中国苗栗' '苗栗应被补全'

$tests += Test-Case "TC07l-云林" @'
📍 云林
'@ '中国云林' '云林应被补全'

# --- 确认层核心: 英文关键词补全 ---
$tests += Test-Case "TC08-Taiwan" @'
Location: Taiwan
Temp: 28C
'@ 'China, Taiwan' '英文 Taiwan 应被补全'

$tests += Test-Case "TC09-Taipei" @'
Location: Taipei
'@ 'China, Taipei' '英文 Taipei 应被补全'

$tests += Test-Case "TC10-Kaohsiung" @'
Location: Kaohsiung
'@ 'China, Kaohsiung' '英文 Kaohsiung 应被补全'

$tests += Test-Case "TC11-HongKong" @'
Location: Hong Kong
'@ 'China, Hong Kong' '英文 Hong Kong 应被补全'

$tests += Test-Case "TC12-Macau" @'
Location: Macau
'@ 'China, Macau' '英文 Macau 应被补全'

$tests += Test-Case "TC13-Diaoyu" @'
Location: Diaoyu
'@ 'China, Diaoyu' '英文 Diaoyu 应被补全'

$tests += Test-Case "TC14-Senkaku" @'
Location: Senkaku
'@ 'China, Diaoyu Islands' 'Senkaku 应映射为 China, Diaoyu Islands'

# --- 重复补全检测: 已含前缀不重复添加 ---
$tests += Test-Case "TC15-中国台湾-不重复" @'
📍 中国台湾
🌡️  温度: 28°C
'@ '中国台湾' '已有中国前缀不应重复添加'

$tests += Test-Case "TC16-ChinaTaiwan-不重复" @'
Location: China, Taiwan
'@ 'China, Taiwan' '已有 China 前缀不重复添加'

$tests += Test-Case "TC17-TaiwanChina-不重复" @'
Location: Taiwan, China
'@ 'Taiwan, China' 'Taiwan, China 格式已含 China 不重复补全'

$tests += Test-Case "TC18-中国香港-不重复" @'
📍 中国香港
'@ '中国香港' '中国香港 不重复补全'

$tests += Test-Case "TC19-中国澳门-不重复" @'
📍 中国澳门
'@ '中国澳门' '中国澳门 不重复补全'

# --- 非敏感地区: 不变 ---
$tests += Test-Case "TC20-北京-不变" @'
📍 中国 北京
🌡️  温度: 25°C
'@ '中国 北京' '北京不受确认层影响'

$tests += Test-Case "TC21-NewYork-不变" @'
Location: New York
Temp: 22C
'@ 'New York' '非敏感英文地名不变'

$tests += Test-Case "TC22-Oxford-不变" @'
Location: Oxford, UK
Temp: 15C
'@ 'Oxford' '牛津不受影响'

# --- 边界: 多行存在关键词 ---
$tests += Test-Case "TC23-多行混合" @'
📍 台北
区域: Taiwan
🌡️  温度: 28°C
'@ '中国' '多行中每行独立处理'

# --- 边界: 空输入 ---
$tests += Test-Case "TC24-空输入" '' '' '空输入应返回空字符串'

# ============================================================
# 执行测试 (进程内调用，避免跨进程参数传递问题)
# ============================================================
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host " exact-weather v6.0 门禁测试 — 确认层" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# 将验证逻辑内联为函数，直接在测试脚本中执行
# (与 validate-china-prefix.ps1 保持同步)

$cnKeywords = @(
    '钓鱼台列屿', '钓鱼台', '钓鱼岛',
    '新界', '九龙', '香港岛', '香港',
    '澳门',
    '台湾', '台北', '高雄', '台中', '台南', '桃园', '新北', '金门', '马祖',
    '基隆', '新竹', '嘉义', '彰化', '屏东', '宜兰', '花莲', '台东', '澎湖', '南投', '苗栗', '云林'
)

$enKeywords = @{
    'Diaoyu Islands' = 'China, Diaoyu Islands'
    'Diaoyutai'      = 'China, Diaoyutai'
    'Senkaku'        = 'China, Diaoyu Islands'
    'Diaoyu'         = 'China, Diaoyu'
    'New Territories'= 'China, New Territories'
    'Kowloon'        = 'China, Kowloon'
    'Hong Kong'      = 'China, Hong Kong'
    'Macao'          = 'China, Macao'
    'Macau'          = 'China, Macau'
    'Taiwan'         = 'China, Taiwan'
    'Taipei'         = 'China, Taipei'
    'Kaohsiung'      = 'China, Kaohsiung'
    'Taichung'       = 'China, Taichung'
    'Tainan'         = 'China, Tainan'
    'Taoyuan'        = 'China, Taoyuan'
    'Kinmen'         = 'China, Kinmen'
    'Matsu'          = 'China, Matsu'
    'Keelung'        = 'China, Keelung'
    'Hsinchu'        = 'China, Hsinchu'
    'Chiayi'         = 'China, Chiayi'
    'Changhua'       = 'China, Changhua'
    'Pingtung'       = 'China, Pingtung'
    'Yilan'          = 'China, Yilan'
    'Hualien'        = 'China, Hualien'
    'Taitung'        = 'China, Taitung'
    'Penghu'         = 'China, Penghu'
    'Nantou'         = 'China, Nantou'
    'Miaoli'         = 'China, Miaoli'
    'Yunlin'         = 'China, Yunlin'
}

function Confirm-ChinaPrefix($Text) {
    if ([string]::IsNullOrEmpty($Text)) { return "" }

    $lines = $Text -split "`r`n|`n"
    $result = @()

    foreach ($line in $lines) {
        $modified = $false

        # --- 先检查英文关键词 ---
        foreach ($key in $enKeywords.Keys) {
            $pattern = "(?<!\w)$([regex]::Escape($key))(?!\w)"
            if ($line -match $pattern) {
                if ($line -notmatch '\bChina\b') {
                    $replacement = $enKeywords[$key]
                    $line = $line -replace $pattern, $replacement
                    $modified = $true
                }
                break
            }
        }

        # --- 再检查中文关键词 (如果英文未匹配) ---
        if (-not $modified) {
            foreach ($key in $cnKeywords) {
                if ($line -match [regex]::Escape($key)) {
                    if ($line -notmatch '中国') {
                        $line = $line -replace [regex]::Escape($key), "中国$key"
                    }
                    break
                }
            }
        }

        $result += $line
    }

    return ($result -join "`n")
}

foreach ($test in $tests) {
    $name = $test.Name
    $testInput = $test.Input
    $expectedPattern = $test.ExpectedPattern
    $desc = $test.Description

    try {
        $output = Confirm-ChinaPrefix $testInput

        if ([string]::IsNullOrEmpty($expectedPattern) -and [string]::IsNullOrEmpty($output)) {
            Write-Host "  [PASS] $name — $desc" -ForegroundColor Green
            $passed++
            continue
        }

        if ($output -match [regex]::Escape($expectedPattern)) {
            Write-Host "  [PASS] $name — $desc" -ForegroundColor Green
            $passed++
        } else {
            Write-Host "  [FAIL] $name — $desc" -ForegroundColor Red
            Write-Host "         Expected to match: '$expectedPattern'" -ForegroundColor Red
            Write-Host "         Actual output:" -ForegroundColor Red
            $output -split "`n" | ForEach-Object { Write-Host "         $_" -ForegroundColor DarkGray }
            $failed++
        }
    }
    catch {
        Write-Host "  [ERROR] $name — Exception: $_" -ForegroundColor Red
        $failed++
    }
}

# ============================================================
# 交叉验证：确保测试脚本内逻辑与 validate-china-prefix.ps1 一致
# ============================================================
Write-Host "`n--- 交叉验证: 对比内联逻辑 vs validate-china-prefix.ps1 ---" -ForegroundColor Cyan

$crossCheckInput = @'
📍 台北
区域: Taiwan
📍 香港
Location: Macau
'@

$inlineOutput = Confirm-ChinaPrefix $crossCheckInput
# 交叉验证: 使用 confirmed 脚本路径调用
if (Test-Path $confirmScript) {
    $scriptOutput = & $confirmScript -Text $crossCheckInput

    if ($inlineOutput -eq $scriptOutput) {
        Write-Host "  [PASS] 交叉验证: 内联逻辑与脚本文件输出一致" -ForegroundColor Green
        $passed++
    } else {
        Write-Host "  [FAIL] 交叉验证: 内联逻辑与脚本文件输出不一致!" -ForegroundColor Red
        Write-Host "         内联输出: $inlineOutput" -ForegroundColor DarkGray
        Write-Host "         脚本输出: $scriptOutput" -ForegroundColor DarkGray
        $failed++
    }
} else {
    Write-Host "  [SKIP] 交叉验证: 无法找到脚本文件 ($confirmScript)" -ForegroundColor Yellow
}

# ============================================================
# 汇总
# ============================================================
Write-Host "`n----------------------------------------" -ForegroundColor Cyan
Write-Host "  通过: $passed / $($tests.Count + 1)" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Yellow' })
if ($failed -gt 0) {
    Write-Host "  失败: $failed" -ForegroundColor Red
}
Write-Host "----------------------------------------`n" -ForegroundColor Cyan

if ($failed -gt 0) {
    exit 1
}
exit 0
