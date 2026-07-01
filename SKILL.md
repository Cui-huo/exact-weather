---
skill:
  name: exact-weather
  description: 精确天气查询技能。中国境内使用高德API，国外使用wttr.in。支持城市名+国家、经纬度查询。需要调用方提供精确的地点信息。
---

## 调用协议

**大模型负责地点消歧，技能只负责执行查询。**

> ⚠️ **必须使用 `query-weather.ps1` 作为唯一入口！** 它内部自动串联查询→展示→确认三层流水线，输出最终格式化文本。

### 参数说明

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `-City` | string | 是 | 城市名（消歧后的精确名称） |
| `-Country` | string | 推荐 | 国家代码或国家名（用于明确归属） |
| `-Lat` | double | 可选 | 纬度（优先于城市名） |
| `-Lon` | double | 可选 | 经度（优先于城市名） |

### 国家代码规范

- 中国：`CN`、`China`、`中国`
- 英国：`UK`、`GB`、`United Kingdom`
- 美国：`US`、`USA`、`United States`
- 法国：`FR`、`France`
- 尼泊尔：`NP`、`Nepal`
- 等等...

### 调用示例

```powershell
# 中国郑州
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -City "郑州" -Country "CN"

# 英国牛津
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -City "Oxford" -Country "UK"

# 美国纽约
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -City "New York" -Country "US"

# 香港（中国特别行政区）
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -City "香港" -Country "CN"

# 台北（中国台湾地区）— 内置经纬度，精确定位
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -City "台北" -Country "CN"

# 高雄
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -City "高雄" -Country "CN"

# 尼泊尔珠峰大本营（经纬度）
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\query-weather.ps1" -Lat 27.95 -Lon 86.82
```

### 输出格式

格式化文本，包含：
- 📍 地点信息（港澳台+钓鱼岛已通过确认层兜底，强制补全"中国"前缀）
- 🌡️ 当前天气（温度、湿度、风力、天气状况）
- 📅 预报信息（按天/小时）

### ⚠️ 展示要求（大模型必须遵守）

技能输出的格式化文本中，**「中国台湾」「中国香港」「中国澳门」「中国钓鱼岛」等国家+地区格式已由确认层校验完毕，必须原封不动保留，不得修改或重新翻译。**

天气数据描述（温度、湿度、风力等）可适当润色调整，但**地点名称中的国家前缀绝对不可改动。**
（例如：输出中显示「中国 台北」→ 你展示时也必须写「中国 台北」，不能改成「台湾 台北」或「Taipei」）

### 内部流水线 (v6.0)

```
query-weather.ps1 (统一入口)
  ├─ weather.ps1          → 查询层：数据源路由（高德/wttr.in），台湾城市使用内置经纬度精确定位
  ├─ format-weather.ps1   → 展示层：解析 JSON，格式化输出（支持高德+wttr.in双格式）
  └─ validate-china-prefix.ps1 → 确认层：逐行扫描兜底，确保港澳台/钓鱼岛含"中国"前缀
      └─ 输出最终格式化文本
```

## 大模型消歧示例

**用户输入：** "查一下牛津的天气"

**大模型思考：**
- 用户提到"牛津"，可能指：
  1. 英国牛津（Oxford, UK）- 著名大学城
  2. 美国密西西比州 Oxford - 小城
- 结合上下文，判断为英国牛津大学
- **传递给技能：** `-City "Oxford" -Country "UK"`

**用户输入：** "查一下香港天气"

**大模型思考：**
- 香港是中国特别行政区
- **传递给技能：** `-City "香港" -Country "CN"`
