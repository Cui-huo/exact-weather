# Validate-ChinaPrefix — 确认层
# 最后一道防线：逐行扫描格式化文本，确保港澳台/钓鱼岛一律展示"中国"前缀
# v6.0 新增

param(
    [string]$Text
)

# If no -Text param, read from stdin (piped input)
if (-not $Text) {
    $Text = $input | Out-String
}

if (-not $Text) {
    return ""
}

# ========== 敏感地区关键词映射表 ==========
# 中文关键词 → 补全格式 (用于检测该行是否已含"中国"前缀)
$cnKeywords = @(
    '钓鱼台列屿', '钓鱼台', '钓鱼岛',
    '新界', '九龙', '香港岛', '香港',
    '澳门',
    '台湾', '台北', '高雄', '台中', '台南', '桃园', '新北', '金门', '马祖',
    '基隆', '新竹', '嘉义', '彰化', '屏东', '宜兰', '花莲', '台东', '澎湖', '南投', '苗栗', '云林'
)

# 英文关键词 → 补全格式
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

# ========== 核心校验逻辑 ==========
$lines = $Text -split "`r`n|`n"
$result = @()

foreach ($line in $lines) {
    $modified = $false

    # --- 先检查英文关键词 ---
    foreach ($key in $enKeywords.Keys) {
        # 检查行中是否包含该英文关键词 (使用 \b 词边界避免 "Taiwanese" 被匹配)
        $pattern = "(?<!\w)$([regex]::Escape($key))(?!\w)"
        if ($line -match $pattern) {
            # 检查该行是否已经包含 "China" 前缀 (避免重复补全)
            if ($line -notmatch '\bChina\b') {
                $replacement = $enKeywords[$key]
                $line = $line -replace $pattern, $replacement
                $modified = $true
            }
            break  # 一行只处理一个关键词匹配
        }
    }

    # --- 再检查中文关键词 (如果英文未匹配) ---
    if (-not $modified) {
        foreach ($key in $cnKeywords) {
            if ($line -match [regex]::Escape($key)) {
                # 检查该行是否已经包含 "中国" 前缀
                if ($line -notmatch '中国') {
                    $line = $line -replace [regex]::Escape($key), "中国$key"
                }
                break  # 一行只处理一个关键词匹配
            }
        }
    }

    $result += $line
}

return ($result -join "`n")
