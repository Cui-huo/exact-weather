---
skill:
  name: exact-weather
  description: 精确天气查询技能。中国境内使用高德API，国外使用wttr.in。支持城市名+国家、经纬度查询。需要调用方提供精确的地点信息。
---

## 调用协议

**大模型负责地点消歧，技能只负责执行查询。**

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
# 中国郑州（明确国家）
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\weather.ps1" -City "郑州" -Country "CN"

# 英国牛津（明确国家，避免与美国Oxford混淆）
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\weather.ps1" -City "Oxford" -Country "UK"

# 美国纽约
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\weather.ps1" -City "New York" -Country "US"

# 法国诺曼底
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\weather.ps1" -City "Normandy" -Country "FR"

# 尼泊尔珠峰大本营（经纬度最精确）
powershell -ExecutionPolicy Bypass -File "$env:WORKSPACE\skills\exact-weather\weather.ps1" -Lat 27.95 -Lon 86.82
```

### 输出格式

JSON 格式，包含：
- 准确地点信息
- 当前天气（温度、湿度、风力、天气状况）
- 未来预报（按天/小时）

### 注意事项

1. **大模型必须先做地点消歧**：例如用户说"牛津"，大模型要判断是英国的牛津大学还是美国密西西比州的Oxford，然后传递精确信息给技能。
2. **经纬度优先级最高**：如果提供了 Lat/Lon，技能会直接使用，不再解析城市名。
3. **中国境内（除港澳台）**：使用高德 API，数据更精准（包含区县级别）。
4. **国外和港澳台地区**：使用 wttr.in，支持全球任意地点。

## 大模型消歧示例

**用户输入：** "查一下牛津的天气"

**大模型思考：**
- 用户提到"牛津"，可能指：
  1. 英国牛津（Oxford, UK）- 著名大学城
  2. 美国密西西比州 Oxford - 小城
- 结合上下文（用户之前查询过大学），判断为英国牛津大学
- **传递给技能：** `-City "Oxford" -Country "UK"`

**用户输入：** "查一下香港天气"

**大模型思考：**
- 香港是中国特别行政区
- **传递给技能：** `-City "香港" -Country "CN"`（或直接用中文）
