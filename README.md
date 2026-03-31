# 《故乡来信》 / Hometown Letters

一个可直接运行的全栈 Web demo：你每天隔着一扇窗，看见仍留在故乡时间线里的“年少自己”，ta 会把小城里的雾、方言、傍晚和风写成明信片寄回来。

这不是静态页面，也不是只做了前端壳子的 mockup。项目已经包含：

- Next.js + React + TypeScript 前端
- Next.js Route Handlers 后端 API
- 文本模型与图像模型两套独立 AI 服务层
- 浏览器内可编辑、可保存、可立即生效的设置页
- 本地 JSON 持久化
- 故乡 onboarding、每日模拟、明信片收藏、记忆页
- 内置 `湖南省 / 郴州市 / 资兴市` 丰富种子内容

## 1. 概念与情绪目标

《故乡来信》想做的是一种很轻的每日仪式感。

- 你已经离开故乡，但有一部分少年时期还留在那里
- 你每天只做一个很小的选择
- 窗里的“故乡自我”会替你去湖边、老街、小学门口、巷子转角
- ta 把那天的光线、天气和心情做成明信片寄回来

整体情绪关键词：

- 温软
- 克制
- 怀旧
- 小城烟火
- 旧明信片

## 2. 游戏循环

核心循环如下：

1. 输入故乡信息
2. 后端先解析故乡上下文
3. 文本模型生成结构化故乡档案
4. 确认后进入游戏
5. 每天从“窗”中看见故乡自我去了哪里
6. 选择一个小动作
7. 点击“模拟下一天”
8. 后端调用文本模型生成当天场景与明信片文本
9. 后端再调用图像模型生成明信片插图
10. 明信片进入收藏页，地点与记忆逐步解锁

## 3. 双 AI 系统架构

这是本项目最重要的设计之一：文本模型与图像模型完全分离。

### 文本模型系统

负责：

- 故乡档案生成
- 每日场景生成
- 心情与事件摘要生成
- 明信片标题 / 正文生成
- 文化片段生成

对应代码：

- `src/services/textModel.ts`
- `src/app/api/text/generate-profile/route.ts`
- `src/app/api/text/generate-daily/route.ts`
- `src/app/api/text/generate-postcard/route.ts`

### 图像模型系统

负责：

- 根据文本模型给出的画面提示词生成明信片图像

对应代码：

- `src/services/imageModel.ts`
- `src/app/api/image/generate-postcard/route.ts`

### 调用流程

1. 前端调用 `/api/game/next-day`
2. 后端读取已保存运行时设置
3. 文本模型先生成 daily scene 与 postcard text
4. 图像模型再根据 `imagePrompt` 生成图片
5. 若图像失败，则回退到内置 SVG postcard fallback
6. 结果持久化到本地 JSON

## 4. 设置页说明

设置页不是占位符，而是完整可用功能。

页面：`/settings`

支持：

- 文本模型设置
- 图像模型设置
- 保存到本地后端文件
- 页面刷新后继续保留
- 保存后立即生效
- 不需要重启项目
- 可直接在页面测试连接
- 可恢复默认值

### 文本模型设置字段

- Provider Label
- Base URL
- API Key
- Model Name
- Temperature
- Max Tokens
- Extra Headers JSON

### 图像模型设置字段

- Provider Label
- Base URL
- API Key
- Model Name
- Image Size
- Quality
- Style

### 存储方式

运行时设置保存在：

- `data/runtime/settings.json`

前端不会直接请求第三方 AI API，而是统一走本地后端路由。

## 5. 后端接口概览

已实现接口：

- `GET /api/settings`
- `POST /api/settings`
- `POST /api/settings/test-text`
- `POST /api/settings/test-image`

- `POST /api/hometown/resolve`
- `GET /api/game/init`
- `POST /api/game/init`
- `POST /api/game/next-day`

- `POST /api/text/generate-profile`
- `POST /api/text/generate-daily`
- `POST /api/text/generate-postcard`

- `POST /api/image/generate-postcard`

## 6. 页面说明

### `/`

欢迎页 + onboarding：

- 输入省 / 市 / 区县
- 请求后端解析故乡上下文
- 请求文本模型生成故乡档案
- 预览后确认进入游戏

### `/game`

主游戏页：

- 左侧是窗
- 右侧是信箱
- 下方是每日小动作选择
- 点击“模拟下一天”触发完整前后端链路

### `/postcards`

明信片收藏页：

- 网格浏览
- 关键词筛选
- 点击查看详情

### `/memory`

故乡记忆页：

- 故乡档案
- 已解锁地点
- 地方文化
- 方言提示
- 记忆标签

### `/settings`

运行时模型设置页：

- 文本模型与图像模型独立配置
- 可直接测试连接
- 可保存并即时生效

## 7. 资兴默认种子内容

内置了 `湖南省 / 郴州市 / 资兴市` 的高质量 fallback，确保在模型不可用时仍然有完整体验。

种子包含：

- 东江湖
- 老街
- 小学放学路
- 小店灯光
- 湖边清风
- 小城黄昏
- 方言线索
- 小城烟火感

对应文件：

- `src/data/seed.ts`

## 8. 本地安装与运行

### 安装依赖

```bash
npm install
```

### 启动开发环境

```bash
npm run dev
```

然后打开：

[http://localhost:3000](http://localhost:3000)

## 9. 运行时 API 设置如何工作

默认情况下，项目会先读取 `.env` 中提供的默认配置；如果你在设置页保存了新设置，则后续请求优先使用运行时保存值。

优先级：

1. `data/runtime/settings.json`
2. `.env` 中的默认值
3. 代码中的兜底默认值

这意味着你可以：

- 先用 `.env` 提供基础默认
- 再在浏览器设置页里切换到别的模型服务
- 无需改文件、无需重启

## 10. `.env` 默认值

项目附带 `.env.example`，可选字段如下：

- `DEFAULT_TEXT_MODEL_PROVIDER`
- `DEFAULT_TEXT_MODEL_BASE_URL`
- `DEFAULT_TEXT_MODEL_API_KEY`
- `DEFAULT_TEXT_MODEL_NAME`
- `DEFAULT_TEXT_MODEL_TEMPERATURE`
- `DEFAULT_TEXT_MODEL_MAX_TOKENS`

- `DEFAULT_IMAGE_MODEL_PROVIDER`
- `DEFAULT_IMAGE_MODEL_BASE_URL`
- `DEFAULT_IMAGE_MODEL_API_KEY`
- `DEFAULT_IMAGE_MODEL_NAME`
- `DEFAULT_IMAGE_MODEL_IMAGE_SIZE`
- `DEFAULT_IMAGE_MODEL_QUALITY`

## 11. 失败回退策略

为了保证 demo 不会因为第三方服务短暂失败而完全不可用，项目实现了多层 graceful fallback：

### 文本生成失败

- 故乡档案回退到内置故乡种子或泛化模板
- 每日场景回退到本地事件种子
- 明信片正文回退到本地模板

### 图像生成失败

- 仍然生成明信片文字
- 自动生成一张内置 SVG postcard 风格图片
- 页面继续展示，不会崩溃

### 设置缺失或错误

- 测试连接接口会给出错误反馈
- 生成流程失败时会显示错误或进入 fallback

## 12. 项目结构

```text
hometown-letters-fullstack
├── data
│   └── runtime
├── public
├── src
│   ├── app
│   │   ├── api
│   │   ├── game
│   │   ├── memory
│   │   ├── postcards
│   │   ├── settings
│   │   ├── globals.css
│   │   ├── layout.tsx
│   │   └── page.tsx
│   ├── components
│   ├── data
│   ├── lib
│   ├── services
│   └── types
├── .env.example
├── package.json
└── README.md
```

## 13. OpenAI-compatible 说明

当前实现默认按 OpenAI-compatible 接口风格调用：

- 文本接口：`/chat/completions`
- 图像接口：`/images/generations`

因此比较适合：

- OpenAI 兼容网关
- 自建兼容服务
- 第三方兼容平台代理

如果你要接入非兼容协议，可继续扩展 `src/services/textModel.ts` 和 `src/services/imageModel.ts` 中的 provider 分发逻辑。

## 14. 后续可扩展方向

- 增加“回信”系统，让玩家对 postcard 回复
- 把天气与季节做成更长期状态
- 接入 SQLite 替代 JSON 文件
- 增加多存档
- 增加音效与轻交互动画
- 增加更丰富的地方知识检索服务
- 扩展成真正的每日登录节律产品
