# exact-weather v8.0 技术规格说明书

> 版本: 8.0 | 作者: Cui火行歌 | 日期: 2025-07-01

---

## 1. 概述

`exact-weather` 是一个为 OpenClaw 网关设计的天气查询技能。采用 **"大模型消歧 + 技能执行"** 架构：大模型负责理解用户意图并消歧地名，技能脚本负责执行实际查询并返回结构化结果。

### 1.1 核心能力

| 能力 | 说明 |
| :--- | :--- |
| 国内天气查询 | 通过高德地图 API 查询中国大陆城市天气，精准到区县 |
| 海外天气查询 | 通过 wttr.in 查询全球任意地点天气 |
| 经纬度查询 | 支持直接传入经纬度，自动反查行政区划并选择数据源 |
| 港澳台特殊处理 | 自动识别港澳台地区，跳过无效数据源，展示时补全"中国"前缀 |
| 渐进降级 | 高德失败 → wttr.in → 明确错误提示 |

### 1.2 非目标

- 不支持多日历史天气回溯
- 不支持天气预警推送
- 不实现缓存机制（每次查询均为实时请求）
- 不支持多语言输出（固定中文展示）

---

## 2. 架构设计

### 2.1 系统架构图

```
┌──────────────────────────────────────────────────────────┐
│                      用户输入                             │
│              "查一下牛津的天气"                             │
└─────────────────────┬────────────────────────────────────┘
                      │
                      ▼
┌──────────────────────────────────────────────────────────┐
│                   OpenClaw 网关                           │
│                                                          │
│  ┌──────────────────────────────────────────────────┐   │
│  │              大模型 (LLM)                          │   │
│  │  • 理解用户意图                                    │   │
│  │  • 地名消歧 (Oxford → UK vs US)                    │   │
│  │  • 输出: City="Oxford", Country="UK"              │   │
│  └──────────────────┬───────────────────────────────┘   │
│                     │ 调用技能                            │
│                     ▼                                     │
│  ┌──────────────────────────────────────────────────┐   │
│  │           exact-weather 技能                       │   │
│  │                                                   │   │
│  │  ┌──────────────────────────────────────────┐    │   │
│  │  │          query-weather.ps1                │    │   │
│  │  │            (统一入口)                      │    │   │
│  │  │  ┌─────────────────────────────────┐     │    │   │
│  │  │  │ weather.ps1 → JSON级前缀校验      │     │    │   │
│  │  │  │  (查询层)       (确认层内嵌)       │     │    │   │
│  │  │  └─────────────────────────────────┘     │    │   │
│  │  └──────────────────────────────────────────┘    │   │
│  │                   │ 已校正 JSON                    │   │
│  │                   ▼                               │   │
│  │              LLM 自行解析格式化                     │   │
│  │                   │                               │   │
│  │                   ▼ 最终文本 → 用户                 │   │
│  │                                                   │   │
│  └─────────┬─────────────────────────────────────────┘   │
└────────────┼──────────────────────────────────────────────┘
             │
      ┌──────┴──────┐
      │             │
      ▼             ▼
┌──────────┐  ┌──────────┐
│ 高德 API  │  │ wttr.in  │
│ (中国大陆) │  │ (海外)    │
└──────────┘  └──────────┘
```

### 2.2 职责分离

| 层级 | 组件 | 职责 | 输入 | 输出 |
| :--- | :--- | :--- | :--- | :--- |
| 消歧层 | 大模型 (LLM) | 理解意图、地名消歧 | 用户自然语言 | City + Country / Lat + Lon |
| 入口层 | query-weather.ps1 | 统一入口：调用 weather.ps1 + JSON 级主权前缀校验 | City, Country, Lat, Lon | 已校正 JSON（港澳台/钓鱼岛含"中国"前缀） |
| 查询层 | weather.ps1 | 数据源路由、HTTP 请求、渐进降级，返回原始 JSON | City, Country, Lat, Lon | 原始天气 JSON |
| 确认层 | validate-china-prefix.ps1 | 独立校验脚本（格式化文本级别），供 CLI 直接调用 | 格式化天气文本 | 校验后文本 |
| 展示层 | LLM | 解析已校正 JSON，自行格式化展示 | 已校正 JSON | 用户可读文本 |

### 2.3 确认层详述

确认层是 v6.0 新增的独立校验逻辑。v6.0 最终架构中，确认逻辑以两种形式存在：

1. **JSON 级校验**（内嵌在 `query-weather.ps1` 入口层）：在 weather.ps1 输出的原始 JSON 字符串上直接做中英文关键词替换，确保 LLM 拿到已校正的 JSON，自然展示"中国"前缀。这是实际运行时生效的路径。
2. **文本级校验**（独立脚本 `validate-china-prefix.ps1`）：供 CLI 直接调用或 format-weather.ps1 管道使用，逐行扫描格式化文本做兜底。

它有且只有一个职责：**检查地区名，确保香港、澳门、台湾、钓鱼岛一律展示"中国"前缀，无论返回的语言是中文还是英文。**

#### 设计动机

v5.0 中，台湾地区的"中国"前缀补全分散在两处：

- `QueryWttr` 中对英文 `Taiwan` 做全局正则替换
- `format-weather.ps1` 对原始输入做展示修正

这种分散设计存在盲区：如果 wttr.in 返回的数据中 `Taiwan` 以外的地方出现（如 `areaName` 字段为 `Taipei` 而非 `Taiwan`），或者钓鱼岛（Diaoyu Islands / Senkaku Islands）这种 v5.0 完全没有覆盖的地区，展示层无法可靠拦截。确认层将所有主权敏感地区的校验集中到一个关卡，在展示层生成文本之后做最终把关——无论展示层有没有遗漏，确认层都会兜底。

#### 确认层数据流

```
格式化文本 (来自 format-weather.ps1)
    │
    ▼
┌──────────────────────────────────────────┐
│   Validate-ChinaPrefix                   │
│                                          │
│   1. 逐行扫描格式化文本                   │
│   2. 匹配敏感地区关键词 (中英文)           │
│   3. 若已含 "中国" 前缀 → 跳过            │
│   4. 若缺少 "中国" 前缀 → 补全            │
│   5. 输出校验后的最终文本                  │
└──────────────────────────────────────────┘
    │
    ▼
最终输出文本 → 用户
```

#### 敏感地区关键词表

确认层维护一份中英文双语的关键词映射表，覆盖所有需要强制"中国"前缀的地区：

| 类别 | 中文关键词 | 英文关键词 | 补全结果 |
| :--- | :--- | :--- | :--- |
| 台湾 | 台湾, 台北, 高雄, 台中, 台南, 桃园, 新北, 金门, 马祖, 基隆, 新竹, 嘉义, 彰化, 屏东, 宜兰, 花莲, 台东, 澎湖, 南投, 苗栗, 云林 | Taiwan, Taipei, Kaohsiung, Taichung, Tainan, Taoyuan, Kinmen, Matsu, Keelung, Hsinchu, Chiayi, Changhua, Pingtung, Yilan, Hualien, Taitung, Penghu, Nantou, Miaoli, Yunlin | 中国台湾 (或保留具体城市名，如"中国 台北") |
| 香港 | 香港, 香港岛, 九龙, 新界 | Hong Kong, Kowloon, New Territories | 中国香港 |
| 澳门 | 澳门 | Macau, Macao | 中国澳门 |
| 钓鱼岛 | 钓鱼岛, 钓鱼台, 钓鱼台列屿 | Diaoyu, Diaoyutai, Senkaku | 中国钓鱼岛 |

#### 校验规则

```
对于格式化文本中的每一行:
│
├─ 匹配中文关键词?
│   ├─ YES → 该行已含 "中国" 前缀?
│   │         ├─ YES → 保持不变
│   │         └─ NO  → 在关键词前插入 "中国" (如 "台湾" → "中国台湾")
│   │
│   └─ NO → 匹配英文关键词?
│             ├─ YES → 该行已含 "China" 前缀?
│             │         ├─ YES → 保持不变
│             │         └─ NO  → 在关键词前插入 "China, " (如 "Taiwan" → "China, Taiwan")
│             │
│             └─ NO → 不匹配任何关键词 → 保持不变
│
└─ 输出处理后的行
```

#### 关键设计决策

1. **输入来源**：确认层的输入是 `format-weather.ps1` 输出的**格式化文本**，而非原始 JSON。这确保了无论展示层如何处理数据，确认层都能在最终呈现给用户之前做最后一次校验。
2. **扫描方式**：逐行扫描格式化文本中所有包含地区名的位置（如 `📍 台北`、`区域: Taiwan` 等），确保没有任何一个位置遗漏。
3. **先检查再补全**：在补全之前先检查目标行是否已经包含"中国"/"China"前缀，避免重复补全（如"中国中国台湾"）。
4. **中英文独立处理**：中文关键词补"中国"，英文关键词补"China, "，保证语言一致性。
5. **钓鱼岛新增**：v5.0 未覆盖钓鱼岛，确认层首次将其纳入主权敏感地区列表。
6. **不影响上游逻辑**：确认层只修改最终输出文本，不修改查询参数也不修改中间 JSON。查询时仍然使用不含"中国"前缀的地区名（避免 wttr.in 误解析）。

#### 边界情况

| 场景 | 处理 |
| :--- | :--- |
| "中国台湾" 已含前缀 | 跳过，不重复补全 |
| "Taiwan, China" 已含前缀 | 跳过，不重复补全 |
| "台湾海峡" 非地区名 | 会匹配"台湾"关键词，补全为"中国台湾海峡"（可接受的过度修正） |
| 钓鱼岛被 wttr.in 返回日文名 | 需在关键词表中追加日文关键词（如 `尖閣諸島`） |
| JSON 中出现 "Taiwan" 且不含 "China" | 替换为 "China, Taiwan"，对应中文展示层再翻译 |

---

## 3. 接口规范

### 3.1 SKILL.md 调用协议

#### 输入参数

| 参数 | 类型 | 必填 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `-City` | string | 条件必填¹ | — | 消歧后的城市名 |
| `-Country` | string | 推荐 | — | 国家代码 (ISO 3166-1) 或中文名 |
| `-Lat` | double | 可选 | — | 纬度，范围 (-90, 90) |
| `-Lon` | double | 可选 | — | 经度，范围 (-180, 180) |

> ¹ 当 `-Lat` / `-Lon` 未提供时，`-City` 为必填。

#### 参数优先级

```
Lat + Lon  (最高)
    │
    └─▶ City + Country
            │
            └─▶ City only  (向后兼容)
                    │
                    └─▶ 默认: 北京 (110000)
```

#### 国家代码映射

| 代码 | 别名 | 中文 |
| :--- | :--- | :--- |
| `CN` | `China`, `中国` | 中国（大陆） |
| `UK` / `GB` | `United Kingdom` | 英国 |
| `US` / `USA` | `United States` | 美国 |
| `FR` | `France` | 法国 |
| `JP` | `Japan` | 日本 |
| `KR` | `Korea` | 韩国 |
| ... | ... | 任意 ISO 3166-1 代码 |

### 3.2 输出格式

#### weather.ps1 输出 (原始 JSON)

成功时 stdout 输出压缩 JSON，包含以下结构：

```jsonc
{
  // 高德 API 返回结构
  "status": "1",
  "count": "1",
  "info": "OK",
  "forecasts": [{ "city": "...", "adcode": "...", "casts": [...] }],
  "lives": [{ "temperature": "...", "humidity": "...", ... }]
}

// 或 wttr.in 返回结构 (经 QueryWttr 处理为 JSON 字符串)
{
  "current_condition": [{ "temp_C": "...", "humidity": "...", ... }],
  "weather": [{ "date": "...", "hourly": [...], "astronomy": [...] }],
  "nearest_area": [{ "country": [...], "areaName": [...], "region": [...] }]
}
```

失败时 stderr 输出错误信息，exit code ≠ 0。

#### format-weather.ps1 输出 (格式化文本)

```
📍 中国 台北
🌡️  温度: 28°C (体感 30°C)
💧 湿度: 75%
🌤️  天气: 晴间多云
💨 风力: 东北风 15 km/h
📊 气压: 1013 hPa
☀️  UV指数: 6

---

📅 今日预报
最高 32°C / 最低 25°C
🌅 日出: 05:03 AM | 🌇 日落: 06:45 PM

⏰ 今日时段:
09:00 | 26°C | 晴 | 降雨几率 10%
12:00 | 30°C | 多云 | 降雨几率 20%
15:00 | 32°C | 晴间多云 | 降雨几率 5%
18:00 | 28°C | 晴 | 降雨几率 10%
```

---

## 4. 数据流详解

### 4.1 查询路由决策树

```
weather.ps1 入口
│
├─ Lat + Lon 提供?
│   ├─ YES → 高德逆地理编码获取 adcode
│   │        ├─ adcode ∈ [1-6]00000..[1-6]99999 → 高德天气API
│   │        │   ├─ 成功 → 输出 JSON，退出
│   │        │   └─ 失败 → wttr.in(lat,lon)
│   │        └─ adcode 不在大陆范围 → wttr.in(lat,lon)
│   │            ├─ 成功 → 输出 JSON，退出
│   │            └─ 失败 → 报错，退出
│   │
│   └─ NO → 进入 City + Country 模式
│
├─ Country ∈ {CN, China, 中国} ?
│   ├─ YES → City 匹配港澳台正则?
│   │        ├─ YES → 跳过 Amap → wttr.in(City+suffix)
│   │        │         输出时 QueryWttr 自动将 Taiwan 替换为 中国台湾
│   │        │
│   │        └─ NO → 高德地理编码获取 adcode
│   │                 ├─ adcode ∈ [1-6]xxxxx → 高德天气API
│   │                 │   ├─ 成功 → 输出 JSON，退出
│   │                 │   └─ 失败 → wttr.in(City+Country)
│   │                 └─ 非大陆 → wttr.in(City+Country)
│   │
│   └─ NO → 非中国 → wttr.in(City,Country)
│              ├─ 成功 → QueryWttr 自动处理 Taiwan 替换
│              └─ 失败 → 报错，退出
│
└─ City only (向后兼容)
    ├─ 匹配港澳台 → wttr.in(City+suffix)
    ├─ City 含中文字符 → 尝试高德
    │   ├─ 成功 → 输出 JSON
    │   └─ 失败 → wttr.in(City)
    └─ 纯英文 → wttr.in(City)
```

### 4.2 四层端到端数据流

```
用户输入 → [消歧层: LLM] → {City, Country}
    │
    ▼
[查询层: weather.ps1]
    ├─ 路由: 高德 vs wttr.in
    ├─ HTTP 请求
    └─ 输出: 原始天气 JSON
    │
    ▼
[展示层: format-weather.ps1]
    ├─ Get-DisplayLocation 生成展示地点
    ├─ 提取天气字段
    └─ 输出: 格式化文本
    │
    ▼
[确认层: Validate-ChinaPrefix]
    ├─ 逐行扫描格式化文本
    ├─ 匹配港澳台/钓鱼岛关键词 (中英文)
    ├─ 已含 "中国"/"China" → 跳过
    ├─ 缺少前缀 → 强制补全 "中国"/"China, "
    └─ 输出: 最终输出文本 → 用户
```

### 4.3 港澳台特殊处理流程 (含确认层)

```
查询香港/澳门/台湾/钓鱼岛
│
├─ GetSpecialRegionSuffix(City)
│   ├─ "香港/香港岛/九龙/新界" → suffix = ",Hong+Kong"
│   ├─ "澳门"                  → suffix = ",Macau"
│   └─ "台湾/台北/高雄/台中/台南/桃园/新北/金门/马祖"
│                                → suffix = ",Taiwan"
│
├─ 拼接 URL: wttr.in/{City}{suffix}?format=j1
│   注意: 不包含 "中国" 前缀，避免 wttr.in 误解析到辽宁
│
├─ QueryWttr 获取结果 → 原始 JSON
│
├─ format-weather.ps1 展示
│   └─ Get-DisplayLocation 生成展示地点
│
└─ [确认层: Validate-ChinaPrefix]
    ├─ 逐行扫描格式化文本
    ├─ 匹配 "Hong Kong" / "Macau" / "Taiwan" 等英文关键词
    ├─ 匹配 "香港" / "澳门" / "台湾" / "钓鱼岛" 等中文关键词
    ├─ 检测到缺失 "中国"/"China" → 在前方补全
    └─ 输出: 最终文本 → 用户
```

---

## 5. 组件详述

### 5.1 weather.ps1

**文件路径:** `./weather.ps1`  
**运行环境:** PowerShell 5.1+ / PowerShell Core  
**执行方式:** `powershell -ExecutionPolicy Bypass -File weather.ps1 [参数]`

#### 函数签名

| 函数 | 参数 | 返回值 | 职责 |
| :--- | :--- | :--- | :--- |
| `QueryAmap` | `$adcode: string` | `$res \| null` | 调用高德天气 API |
| `QueryWttr` | `$query: string` | `$jsonStr \| null` | 调用 wttr.in，返回原始 JSON 字符串 |
| `GetSpecialRegionSuffix` | `$cityName: string` | `string` | 返回港澳台的 wttr.in 后缀，其他返回 "" |

#### 关键常量

| 常量 | 值 | 说明 |
| :--- | :--- | :--- |
| 高德天气 API | `https://restapi.amap.com/v3/weather/weatherInfo` | `extensions=all` 获取预报 |
| 高德地理编码 | `https://restapi.amap.com/v3/geocode/geo` | 城市名 → adcode |
| 高德逆地理编码 | `https://restapi.amap.com/v3/geocode/regeo` | 经纬度 → adcode |
| wttr.in | `https://wttr.in/{query}?format=j1` | JSON 格式 |
| wttr.in 超时 | 10 秒 | `-TimeoutSec 10` |
| 大陆 adcode 正则 | `^[1-6]\d{5}$` | 首位 1-6 表示大陆省份 |

#### 错误处理策略

| 场景 | 行为 |
| :--- | :--- |
| `.env` 不存在或无 `AMAP_KEY` | `Write-Error` + `exit 1` |
| 高德 API `status ≠ '1'` | `Write-Error` + 返回 `$null`，上层降级 |
| wttr.in 网络异常 | `catch { Write-Error }` + 返回 `$null` |
| 所有数据源均失败 | stderr 包含错误信息，无 stdout 输出 |

#### 环境变量

| 变量 | 来源 | 必填 | 说明 |
| :--- | :--- | :--- | :--- |
| `AMAP_KEY` | `.env` 文件 | 是 | 高德地图 Web 服务 API Key |

读取逻辑：从 `$PSScriptRoot/.env` 解析 `AMAP_KEY=xxx` 行，支持引号包裹的值。

### 5.2 Validate-ChinaPrefix (确认层)

**文件路径:** `./validate-china-prefix.ps1` (待实现)  
**运行环境:** PowerShell 5.1+ / PowerShell Core  
**调用时机:** 在 `format-weather.ps1` 输出格式化文本之后、最终呈现给用户之前

#### 函数签名

| 函数 | 参数 | 返回值 | 职责 |
| :--- | :--- | :--- | :--- |
| `Confirm-ChinaPrefix` | `$FormattedText: string` | `string` | 逐行扫描格式化文本，匹配敏感地区关键词，补全"中国"前缀 |

#### 关键词映射表

```powershell
$chinaRegions = @{
    # 中文关键词 → 补全格式
    '台湾'   = '中国台湾'
    '台北'   = '中国台北'
    '高雄'   = '中国高雄'
    '台中'   = '中国台中'
    '台南'   = '中国台南'
    '桃园'   = '中国桃园'
    '新北'   = '中国新北'
    '金门'   = '中国金门'
    '马祖'   = '中国马祖'
    '香港'   = '中国香港'
    '香港岛' = '中国香港岛'
    '九龙'   = '中国九龙'
    '新界'   = '中国新界'
    '澳门'   = '中国澳门'
    '钓鱼岛' = '中国钓鱼岛'
    '钓鱼台' = '中国钓鱼台'

    # 英文关键词 → 补全格式
    'Taiwan'    = 'China, Taiwan'
    'Taipei'    = 'China, Taipei'
    'Kaohsiung' = 'China, Kaohsiung'
    'Taichung'  = 'China, Taichung'
    'Tainan'    = 'China, Tainan'
    'Taoyuan'   = 'China, Taoyuan'
    'Kinmen'    = 'China, Kinmen'
    'Matsu'     = 'China, Matsu'
    'Hong Kong' = 'China, Hong Kong'
    'Kowloon'   = 'China, Kowloon'
    'Macau'     = 'China, Macau'
    'Macao'     = 'China, Macao'
    'Diaoyu'    = 'China, Diaoyu'
    'Diaoyutai' = 'China, Diaoyutai'
    'Senkaku'   = 'China, Diaoyu Islands'
}
```

#### 核心逻辑

1. 将输入格式化文本按行分割
2. 逐行匹配关键词表
3. 匹配时检查该行是否已含 `中国` / `China` 前缀，避免重复补全
4. 将修改后的行重新组合为完整文本返回

#### 重复补全检测

```
匹配到 "台湾" → 检查前面是否已有 "中国"
  ├─ "中国台湾" → 跳过 (已正确)
  └─ "台湾"     → 替换为 "中国台湾"

匹配到 "Taiwan" → 检查前面是否已有 "China"
  ├─ "China, Taiwan" → 跳过 (已正确)
  ├─ "Taiwan, China" → 跳过 (已正确)
  └─ "Taiwan"        → 替换为 "China, Taiwan"
```

---

### 5.3 format-weather.ps1

**文件路径:** `./format-weather.ps1`  
**运行环境:** PowerShell 5.1+ / PowerShell Core

#### 函数签名

| 函数 | 参数 | 返回值 | 职责 |
| :--- | :--- | :--- | :--- |
| `Get-DisplayLocation` | `$OrigCity, $OrigCountry, $DetectedCountry, $AreaName, $Region` | `string` | 生成"国家+城市"展示文本 |

#### 地区显示规则

| 原始 City | 原始 Country | 输出格式 | 示例 |
| :--- | :--- | :--- | :--- |
| 台湾/台北/高雄/... | 任意 | `中国 台湾` | "中国 台湾" |
| 香港/香港岛/九龙/新界 | 任意 | `中国 香港` | "中国 香港" |
| 澳门 | 任意 | `中国 澳门` | "中国 澳门" |
| 任意 | CN/China/中国 | `中国 {City}` | "中国 郑州" |
| 任意 | US/USA | `美国 {City}` | "美国 New York" |
| 任意 | UK/GB | `英国 {City}` | "英国 Oxford" |
| 任意 | 其他 | `{Country} {City}` | "法国 Normandy" |

#### 输出时段

固定提取 09:00、12:00、15:00、18:00 四个关键时段的小时预报。

### 5.4 .env 配置

**文件路径:** `./.env`  
**模板文件:** `./.env.example`

```
AMAP_KEY=你的高德地图Key
```

- 由 `.gitignore` 排除，不纳入版本控制
- 脚本启动时从 `$PSScriptRoot/.env` 读取
- 修改后无需重启网关，下次查询即生效

---

## 6. 安全模型

| 关注点 | 措施 |
| :--- | :--- |
| API Key 泄露 | `.env` 不入库（`.gitignore`），`.env.example` 仅含占位符 |
| 脚本执行策略 | `-ExecutionPolicy Bypass` 在指令中显式声明，不要求用户修改系统策略 |
| 网络请求 | 仅访问高德 API (`restapi.amap.com`) 和 wttr.in (`wttr.in`)，均为 HTTPS |
| 用户隐私 | 不记录查询日志，不缓存用户查询历史 |
| 注入风险 | `[System.Uri]::EscapeDataString()` 对所有用户输入进行 URL 编码 |

---

## 7. 边界条件

### 7.1 输入边界

| 场景 | 处理 |
| :--- | :--- |
| 空参数（无 City 且无 Lat/Lon） | 默认查询北京 (adcode=110000) |
| Lat/Lon 超出范围 (lat>90, lon>180) | 取决于下游 API 行为，无前置校验 |
| City 为纯英文 | 跳过中文检测逻辑，直接走 wttr.in |
| City 同时匹配港澳台多个正则 | 正则匹配顺序决定 (香港→澳门→台湾) |

### 7.2 运行边界

| 场景 | 处理 |
| :--- | :--- |
| 无网络连接 | `Invoke-RestMethod` 抛异常，被 catch 捕获，stderr 输出错误 |
| 高德 API 超时 | 取决于 PowerShell 默认超时 (约 100s)，无显式设置 |
| wttr.in 超时 | 10 秒超时 (`-TimeoutSec 10`) |
| 高德返回非标准 adcode | 正则 `^[1-6]\d{5}$` 不匹配时，降级到 wttr.in |
| wttr.in 返回非标准 JSON | `QueryWttr` 中的 `ConvertTo-Json` 可能抛出异常 |

### 7.3 格式边界

| 场景 | 处理 |
| :--- | :--- |
| wttr.in JSON 中 "Taiwan" 出现在非预期位置 | 全局正则替换，可能误替换（如用户查询台湾省某街道名含"Taiwan"） |
| 小时预报缺少 09:00/12:00/15:00/18:00 | `Where-Object` 返回空，对应时段不显示 |
| 日出日落数据缺失 | 对应行不输出 |

---

## 8. 依赖

### 8.1 运行时依赖

| 依赖 | 版本 | 用途 |
| :--- | :--- | :--- |
| PowerShell | 5.1+ | 脚本运行环境 |
| curl / Invoke-RestMethod | 内置 | HTTP 客户端 |
| 高德地图 API | Web 服务 | 国内天气 + 地理编码 |
| wttr.in | — | 海外天气 |

### 8.2 外部 API 限流

| API | 免费额度 | 限流策略 |
| :--- | :--- | :--- |
| 高德天气 API | 30 万次/日 | 超出后返回错误，脚本降级到 wttr.in |
| wttr.in | 无明确限制 | 建议不超过 1 次/秒 |

---

## 9. 测试场景

### 9.1 核心用例

| 编号 | 输入 | 期望数据源 | 期望行为 |
| :--- | :--- | :--- | :--- |
| T01 | `-City "北京" -Country "CN"` | 高德 | 返回北京天气 |
| T02 | `-City "Oxford" -Country "UK"` | wttr.in | 返回英国牛津天气 |
| T03 | `-City "New York" -Country "US"` | wttr.in | 返回纽约天气 |
| T04 | `-Lat 27.95 -Lon 86.82` | wttr.in | 返回珠峰大本营天气（尼泊尔境内） |
| T05 | `-Lat 39.9 -Lon 116.4` | 高德 | 逆地理 → 北京 → 返回北京天气 |
| T06 | `-City "香港" -Country "CN"` | wttr.in | 跳过 Amap → wttr.in(Hong Kong) |
| T07 | `-City "台北" -Country "CN"` | wttr.in | 跳过 Amap → wttr.in(Taiwan)，输出中将 Taiwan 替换为 中国台湾 |
| T08 | `-City "澳门" -Country "CN"` | wttr.in | 跳过 Amap → wttr.in(Macau) |
| T09 | (无参数) | 高德 | 默认返回北京天气 |

### 9.2 降级用例

| 编号 | 输入 | 模拟条件 | 期望行为 |
| :--- | :--- | :--- | :--- |
| T10 | `-City "郑州" -Country "CN"` | 高德 API 宕机 | 降级到 wttr.in(Zhengzhou+CN) |
| T11 | `-Lat 39.9 -Lon 116.4` | 高德逆地理失败 | 降级到 wttr.in(39.9,116.4) |

### 9.3 边界用例

| 编号 | 输入 | 期望行为 |
| :--- | :--- | :--- |
| T12 | `.env` 不存在 | `Write-Error "AMAP_KEY not found"` → exit 1 |
| T13 | `-City "Tokyo"` (无 Country) | wttr.in(Tokyo) |
| T14 | `-City "上海"` (无 Country) | 高德 (中文检测通过) |
| T15 | `-City "Paris" -Country "FR"` | wttr.in(Paris,FR) → 输出中 Taiwan→中国台湾 替换不触发 |

---

## 10. 版本演进

| 版本 | 日期 | 关键变更 |
| :--- | :--- | :--- |
| v1.0 | — | 双重查询机制：高德 + wttr.in |
| v2.0 | — | 增加 `-Lat`/`-Lon` 经纬度查询 |
| v3.0 | — | 大模型消歧架构，解决同名城市问题 |
| v4.0 | — | 港澳台特殊地区自动切换数据源 |
| v5.0 | — | 台湾查询与展示分离（地区名查询 + "中国台湾"展示），统一"国家+城市"输出格式 |
| v6.0 | 2025-07-01 | 新增**确认层** (Validate-ChinaPrefix)：作为最后一道防线，在展示层输出格式化文本之后逐行扫描校验，集中检查港澳台/钓鱼岛地区名，中英文双语识别，强制补全"中国"前缀 |
| v7.0 | 2025-07-01 | **大模型原样转发**：SKILL.md 展示要求改为全文原样转发，大模型不做任何润色。脚本零改动 |
| v8.0 | 2025-07-01 | 文档完善：README、spec 规格说明书、版本日志全面更新至 v8.0 |

---

## 11. 文件清单

```
exact-weather/
├── SKILL.md                   # 技能定义（大模型阅读的调用协议）
├── query-weather.ps1           # 统一入口：串联查询→展示→确认三层
├── weather.ps1                # 查询层：核心查询引擎
├── format-weather.ps1         # 展示层：结果格式化引擎
├── validate-china-prefix.ps1  # 确认层：最终输出文本主权地区前缀校验
├── tests/
│   └── validate-china-prefix.tests.ps1  # 确认层门禁测试
├── README.md                  # 用户文档
├── .env.example               # 环境变量模板
├── .gitignore                 # Git 忽略规则（仅 .env）
├── Version-update-log.txt     # 版本更新日志
├── assets/
│   └── demo.jpg               # 运行效果截图
└── docs/
    ├── spec.md                # 本文件：技术规格说明书
    ├── design.md              # 设计决策文档
    └── issues-and-solutions.md  # 问题与解决方案记录
```
