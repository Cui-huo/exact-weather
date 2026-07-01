# exact-weather-v6.0 🌤️

> 智能天气查询技能，国内使用高德 API，国外使用 wttr.in。采用"大模型消歧 + 四层流水线"架构，确保全球任意地点的天气查询精准无误。

[![Version](https://img.shields.io/badge/version-6.0-blue)]()

---

## 📖 简介

`exact-weather-v6.0` 是一个为 [OpenClaw](https://github.com/openclaw) 设计的天气查询技能。它通过区分数据源、利用大模型进行地名消歧，解决了单一数据源访问慢、同名城市歧义等一系列问题。

### 核心特性

- 🧠 **大模型消歧**：利用 LLM 区分同名城市（如英国牛津 vs 美国牛津），确保查询精准
- 🇨🇳 **国内优先**：中国大陆城市使用**高德地图 API** 查询，精准到区县，无需翻墙
- 🌍 **全球覆盖**：海外城市使用 **wttr.in** 查询，覆盖全球
- 🗺️ **经纬度降级**：当城市名无法查询时，支持通过经纬度获取天气
- 🛡️ **确认层兜底**：v6.0 新增确认层 (`validate-china-prefix.ps1`)，作为最后一道防线逐行扫描输出文本，确保港澳台/钓鱼岛一律展示"中国"前缀，中英文双语识别
- 🔑 **安全配置**：支持通过 `.env` 文件管理高德 API Key，避免密钥泄露
- 📊 **结构化输出**：返回 JSON 格式的天气数据，便于展示和格式化

---

## 🚀 快速开始

### 1. 获取 API Key

本技能使用**高德地图 API** 查询国内天气，需要注册并获取 Key（免费，每日 30 万次额度）：

1. 访问 [高德开放平台](https://lbs.amap.com/) 注册账号
2. 进入「应用管理」→「我的应用」→「创建新应用」
3. 在应用中添加 Key，**服务平台必须选择「Web 服务」**
4. 复制生成的 Key

### 2. 配置环境变量

在技能目录下复制 `.env.example` 为 `.env`，填入你的 Key：

```bash
cp .env.example .env
```

编辑 `.env` 文件：

```
AMAP_KEY=你的高德地图Key
```

### 3. 安装技能

```bash
# 进入 OpenClaw 工作区
cd E:\.openclaw\workspace

# 安装技能
clawhub install exact-weather-v5.0

# 重启龙虾网关
openclaw gateway --port 18789
```

### 4. 开始使用

打开控制面板，尝试以下对话：

> “北京今天天气怎么样？”
> “帮我查一下英国牛津大学的天气”
> “查询北纬39.9、东经116.4的实时天气”
> “我想知道香港现在的天气如何”

---

## 📁 项目结构

```
exact-weather-v6.0/
├── SKILL.md                   # 技能定义文件（大模型阅读的"说明书"）
├── query-weather.ps1           # 统一入口 ⭐ 必须使用此脚本
├── weather.ps1                # 查询层：核心天气查询脚本
├── format-weather.ps1         # 展示层：天气结果格式化脚本
├── validate-china-prefix.ps1  # 确认层：最终输出主权前缀校验
├── tests/
│   └── validate-china-prefix.tests.ps1  # 门禁测试
├── README.md                  # 项目核心说明文档（本文件）
├── .env.example               # 环境变量模板，供用户参考格式
├── .gitignore                 # Git 忽略规则
├── docs/
│   ├── spec.md                # 技术规格说明书
│   ├── design.md              # 设计决策与技术细节
│   └── issues-and-solutions.md # 问题与解决方案记录
└── assets/
    └── demo.jpg               # 运行效果演示
```

---

## 🎬 运行演示

![运行效果演示](./assets/demo.jpg)

*上图展示了查询固始、港澳台、白宫、牛津大学天气的实际效果*

---

## 🛠️ 技术栈

| 组件 | 用途 |
| :--- | :--- |
| `PowerShell` | 脚本运行环境 |
| `curl` | 发送 HTTP 请求（`Invoke-RestMethod`） |
| 高德地图 API | 国内天气数据源（中国大陆，精准到区县） |
| wttr.in | 海外天气数据源（覆盖全球，免费） |

---

## 📝 版本历史

| 版本 | 更新内容 |
| :--- | :--- |
| v1.0 | 初始版本，建立双重查询机制（高德 + wttr.in） |
| v2.0 | 增加经纬度查询功能 |
| v3.0 | 引入大模型消歧，解决同名城市问题（如 Oxford, UK vs Oxford, US） |
| v4.0 | 港澳台特殊地区处理，确保查询正常 |
| v5.0 | 台湾地区查询优化，所有输出显示完整"国家+地区"格式 |
| v6.0 | 新增**确认层**架构：`validate-china-prefix.ps1` 作为最后防线，逐行扫描输出文本，中英文双语识别港澳台/钓鱼岛并强制补全"中国"前缀 |

详细版本更新记录请查看 [Version-update-log.txt](./Version-update-log.txt)

---

## ❓ 常见问题

### Q: 为什么国内查询用高德，国外用 wttr.in？
用高德地图不用上外网，信息全面、速度快，对用户友好。wttr.in 对海外城市支持更好，一行命令即可获取简洁摘要。

### Q: 查询“Oxford”的天气，结果是美国牛津怎么办？
v3.0 起已通过大模型消歧解决。龙虾会自动判断用户意图，传递“城市名+国家名”组合（如 `Oxford,+United Kingdom`），避免歧义。

### Q: 台湾地区天气如何显示？
查询结果中台湾地区固定显示为“中国 台湾”。脚本内部通过特殊逻辑提交不含国家后缀的地区名，以确保 wttr.in 正确定位，同时 `format-weather.ps1` 在展示时会补全国家前缀。

### Q: 如何更新 API Key？
编辑技能目录下的 `.env` 文件，修改 `AMAP_KEY` 的值即可，无需重启网关。

---

## 📄 许可证

MIT License

## 👤 作者

Cui火行歌

由 OpenClaw 社区维护