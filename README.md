# 故乡来信 — Godot 4.6 叙事游戏

> Hometown Letters · 一个围绕“过去的我、记忆底色与故乡来信”展开的 AI 叙事游戏原型

## 项目简介

这是一个完全独立运行的 Godot 4.6 项目，不依赖 Web 后端。

项目当前的核心体验是：

- 玩家进入一张桌面场景
- 桌上会出现“今天收到的一沓明信片”
- 可以逐张翻看、写信、写记忆
- 写信偏向主动影响未来
- 记忆偏向长期塑造“过去的我”的人格底色
- 生成图片前会先做地点资料整合，再构建更真实的图像提示词

当文本或图像 API 未配置时，系统会自动回退到本地种子数据，保证项目仍可运行。

## 当前主要特性

- **桌面主界面**：主界面不是三栏网页布局，而是桌面场景 + 明信片堆叠
- **邮箱物件入口**：顶部左侧用独立邮箱图片作为返回桌面的入口，而不是和右侧导航复用同一种木牌按钮
- **横向明信片生成**：图像请求会优先规范成横向尺寸，避免先生成方图再被明信片框大幅裁切
- **图片比例设置与 UI 分离**：设置页里的图片比例/尺寸只影响 AI 出图和明信片裁切，不会改变顶部按钮、邮箱入口或 Next Day 的界面尺寸
- **明信片堆叠系统**：当天收到的明信片会以 stack 形式叠放，可逐张点开
- **明信片详情弹窗**：支持查看、关闭、继续看下一张
- **写信系统**：写给过去的自己，作为较显性的未来影响输入
- **记忆系统**：支持文本为主、并为图片 / 视频 / 音频保留接口
- **记忆册视图**：玩家默认只看到原始记忆、时间、标签和温柔状态提示，不会直接看到结构化 JSON
- **沉浸式画像展示**：Memory 页会把“过去的我”转成玩家可读的模块，例如“我总会想起的地方”“我会先注意到的东西”“过去的我是个怎样的小孩”
- **独立写记忆页**：点击“记下一件小事”会进入单独的 `MemoryWriteScene`，提交后立刻返回，AI 分析在后台继续进行
- **写记忆页图片选择**：独立写记忆页已接入图片选择器，所选图片会作为记忆证据参与后续明信片图像生成
- **记忆详情视图**：Memory 页中的每条记忆都可点击展开，查看完整文本、时间、标签、图片和“这张照片会慢慢影响后续画面”的说明
- **Past Self Profile**：把原始记忆慢慢沉淀成“过去的我”的长期画像
- **记忆调试页**：保留开发调试入口，用于查看“过去的我”当前被塑造成什么样
- **真实场景检索层**：图像生成前先整合地点资料、本地线索与外部检索摘要
- **横图优先生成**：明信片图片默认按 16:9 横图生成，provider 不支持时会自动降级并记录实际生效尺寸
- **明信片收藏页**：网格展示、筛选、点击查看详情
- **设置页**：文本模型 / 图像模型 / 背景音乐统一配置
- **图像尺寸受控回退**：设置页的 `image size` 会真正进入图像请求；如果当前模型不支持该尺寸，系统会选择最接近的受支持横图尺寸，并把请求尺寸 / 实际使用尺寸记录到明信片数据中
- **全局背景音乐**：自动播放 `res://sound_track/面會菜.mp3`，支持循环、开关、音量与持久化
- **本地存档**：玩家状态和设置会保存到 `user://`

## 快速开始

1. 使用 **Godot 4.6+** 打开本项目目录
2. 等待资源首次导入完成
3. 按 **F5** 运行主场景 [Main.tscn](/Users/horseli/code/hometown-letter-godot/scenes/Main.tscn)
4. 首次进入可先在「设置」页配置文本 / 图像 API
5. 即使不配置 API，项目仍可使用本地种子数据运行

## GitHub 与玩家数据

这个项目当前已经把玩家私有数据和游戏工程分开：

- 游戏工程文件：就在仓库目录里
- 玩家存档：`user://player_save.json`
- 模型设置与 API Key：`user://model_settings.json`
- 生成图片缓存：`user://postcards/`

也就是说：

- 你的个人记忆
- 你的 API Key
- 你本地生成过的明信片缓存

默认都不在仓库目录里，而是在 Godot 的用户数据目录中，不会因为 `git add .` 自动进入仓库。

当前仓库还额外通过 [`.gitignore`](/Users/horseli/code/hometown-letter-godot/.gitignore) 忽略了：

- `.godot/`
- `.venv/`
- 导出包目录（如 `builds/`、`dist/`、`exports/`、`release/`）
- 常见临时和备份文件

如果要把游戏发给别人直接玩，而不是让别人安装 Godot：

1. 在 Godot 编辑器中配置 `Export Preset`
2. 导出为对应平台的可执行版本
3. 把导出的安装包或压缩包上传到 GitHub Releases / 网盘 / itch.io

这样别人拿到的是导出的游戏包，不是 Godot 工程本身。

## 当前玩法结构

### 1. 桌面场景

- 打开游戏后会进入桌面主场景
- 桌上会有“今天收到的明信片”堆叠
- 点击最上面一张即可打开详情
- 查看后该卡会从“今日堆”移除，但仍保留在收藏页中

### 2. 写信

- 写信页用于给“过去的自己”留下主动性的提醒、建议、安慰和方向
- 这类内容在生成时影响更直接，偏向“今天会怎么发生”

### 3. 记忆

- 记忆页用于写下长期回忆、印象、场景和情绪
- Memory 主页只保留“记下一件小事”入口、记忆列表和“过去的我”画像区
- 点击后会进入单独的写记忆页，而不是在主页直接填写表单
- Memory 页面会显示当前已经保存的全部记忆条目，而不是只截取最近几条
- 点击保存后，原始记忆会立刻进入记忆册，不阻塞页面
- AI 会在后台异步分析这条记忆，完成后用轻提示告诉玩家
- 记忆不会被设计成立刻机械复述
- 它们会先进入原始记忆池，再逐渐沉淀为 `past_self_profile`
- 玩家在页面里除了能看到自己记下来的事，也能看到“过去的我”正在怎样慢慢长出来
- 影响重点是：
  - 关注什么景物
  - 偏爱什么地点
  - 更容易被什么气味 / 灯光 / 方言 / 黄昏触动
  - 叙述会变得更安静、细腻、怀旧还是克制

### 4. 明信片生成

当前生成链路大致为：

`故乡档案 + 写信 + past_self_profile + 今日动作 + 地点资料检索`
→ 生成当日场景
→ 生成明信片文案
→ 生成图像提示词
→ 图像模型绘制图片

当前图像生成会优先请求横向尺寸，默认是 `1536x864`。如果当前 provider / model 不支持这个尺寸，系统会自动尝试更兼容的横图尺寸，并把：

- `requested_image_size`
- `effective_image_size`
- `used_size_fallback`

写进明信片元数据，方便后续调试。

## 目录结构

```text
├── project.godot
├── README.md
├── art/                          # UI 贴图资源
├── assets/                       # icon / 字体等
├── sound_track/
│   └── 面會菜.mp3                # 全局背景音乐
├── autoload/
│   ├── ApiClient.gd              # API 适配层，推进一天 / 保存记忆 / 保存信件
│   ├── AudioManager.gd           # 全局背景音乐管理
│   ├── GameState.gd              # 全局状态、存档中的明信片 / 信件 / 记忆 / 过去的我画像
│   ├── SaveManager.gd            # 游戏存档持久化
│   ├── SceneRouter.gd            # 场景切换
│   └── SettingsManager.gd        # 设置持久化（文本模型 / 图像模型 / 音频）
├── data/
│   └── SeedData.gd               # 本地回退数据
├── scenes/
│   ├── Main.tscn                 # 根场景（顶部导航 + 内容区）
│   ├── TitleScene.tscn           # 标题页
│   ├── OnboardingScene.tscn      # 启程页
│   ├── GameScene.tscn            # 桌面主界面
│   ├── WriteLetterScene.tscn     # 写信页
│   ├── MemoryScene.tscn          # 记忆页
│   ├── MemoryWriteScene.tscn     # 独立写记忆页
│   ├── PostcardsScene.tscn       # 收藏页
│   ├── SettingsScene.tscn        # 设置页
│   ├── PastSelfDebugScene.tscn   # “过去的我”调试画像页
│   └── components/
│       ├── PostcardCard.tscn
│       ├── PostcardStack.tscn
│       └── PostcardDetailView.tscn
├── scripts/
│   ├── main.gd
│   ├── game_scene.gd
│   ├── write_letter_scene.gd
│   ├── memory_scene.gd
│   ├── memory_write_scene.gd
│   ├── postcards_scene.gd
│   ├── settings_scene.gd
│   ├── past_self_debug_scene.gd
│   └── components/
│       ├── postcard_card.gd
│       ├── postcard_stack.gd
│       └── postcard_detail_view.gd
├── services/
│   ├── HometownResolver.gd       # 故乡上下文解析
│   ├── LlmService.gd             # 文本模型调用
│   ├── ImageService.gd           # 图像模型调用
│   ├── PromptBuilder.gd          # Prompt 生成
│   ├── MemoryStore.gd            # 原始记忆标准化
│   ├── MemoryInterpreter.gd      # 旧规则提取 / fallback 与兼容层
│   ├── MemoryInterpreterLLM.gd   # 单条记忆的 LLM 结构化分析
│   ├── PastSelfProfile.gd        # 长期“过去的我”画像定义
│   ├── ProfileUpdater.gd         # 将记忆分析结果渐进融合进画像
│   └── RetrievalLayer.gd         # 地点资料检索与场景整合
└── themes/
    └── hometown_theme.tres
```

## 关键系统说明

### 1. 写信 vs 记忆

两者在当前实现里是明确分开的：

- **写信**
  - 更偏主动影响未来
  - 影响更直接
  - 更容易作用于“今天会发生什么 / 今天会怎么回应你”

- **记忆**
  - 更偏长期塑造过去的我
  - 影响更缓慢、隐性、累积
  - 更像长期人格、审美和感受底色

### 2. 记忆如何工作

当前记忆系统不是“把玩家刚输入的话下一张就直接复述”，而是：

1. 原始记忆先被保存进记忆册
2. `MemoryInterpreterLLM` 在后台把单条记忆分析成结构化 JSON
3. `ProfileUpdater` 把这些分析结果按“弱影响、累积影响、延迟影响”融合进 `past_self_profile`
4. `PromptBuilder` 注入的是长期画像与最近沉淀中的线索，而不是原始记忆全文

当前画像主要包含：

- 潜在偏爱地点
- 感官偏好
- 情绪底色
- 更容易注意的景物
- 叙述气质
- 身份线索
- 最近正在沉淀、但不应立刻显性出现的主题

单条记忆当前会保留两层数据：

- 原始输入：`text / image / video / audio / tags / keywords`
- 结构化分析：`summary / scene_type / sensory / emotion / narrative_tone / objects / people / place_candidates / identity_signals / visual_clues / memory_weight / explicitness`

默认玩家界面显示的是“记忆册”视图；结构化分析结果只在后台保存，开发调试页才会展示。

当前的真实存储上限仍然保留在 `40` 条：

- 新记忆会插到最前面
- 超过 `40` 条后，最旧的会被裁掉
- 但在这个上限之内，Memory 页面会显示全部已保存记忆

当前玩家可见的画像展示会被转译成更自然的模块，例如：

- 我总会想起的地方
- 我会先注意到的东西
- 过去的我是个怎样的小孩
- 这些事慢慢留了下来

### 3. 多模态记忆支持

目前已经设计成可扩展的多模态结构：

- 文本
- 图片路径
- 视频路径（接口预留）
- 音频路径（接口预留）
- 标签
- 关键词
- 地点提示
- 情绪提示

当前最完整落地的是：

- 文本
- 图片路径
- LLM 结构化分析
- 异步后台分析与状态更新
- 图片记忆优先注入图像 prompt，优先影响构图、场景元素和色彩氛围
- 横图优先尺寸请求与自动降级记录

视频 / 音频的 UI 与解析接口已经预留，但还没有完全接通。

### 4. 真实场景检索与图像生成

图像生成不再是“地点名直接生成”。

当前链路是：

1. 先确定当天地点与主题
2. `RetrievalLayer` 整合：
   - 故乡本地资料
   - 地点描述
   - 生活线索
   - past self 的长期偏好
   - 外部检索摘要（目前含 Wikipedia / Wikimedia Commons 线索）
3. 再由 `PromptBuilder.image_generation_prompt(...)` 生成更“证据驱动”的图像提示词

这一步的目标是让画面尽量像“这个地方真的可能长这样”，而不是空泛旅游海报。

## 设置系统

设置统一通过 [SettingsManager.gd](/Users/horseli/code/hometown-letter-godot/autoload/SettingsManager.gd) 管理，保存在：

- `user://model_settings.json`

当前包含三类配置：

- `textModel`
- `imageModel`
- `audio`

### 背景音乐

项目现在已接入全局 BGM：

- 文件：`res://sound_track/面會菜.mp3`
- 管理器：[AudioManager.gd](/Users/horseli/code/hometown-letter-godot/autoload/AudioManager.gd)

特性：

- 自动播放
- 全局循环
- 页面切换不中断
- 设置页可控制开关与音量
- 音频设置会持久化

## 存档与本地文件

### 游戏存档

- 路径：`user://player_save.json`
- 由 [SaveManager.gd](/Users/horseli/code/hometown-letter-godot/autoload/SaveManager.gd) 管理

### 设置文件

- 路径：`user://model_settings.json`
- 由 [SettingsManager.gd](/Users/horseli/code/hometown-letter-godot/autoload/SettingsManager.gd) 管理

### 生成图片缓存

- 路径：`user://postcards/`
- 由 [ApiClient.gd](/Users/horseli/code/hometown-letter-godot/autoload/ApiClient.gd) 在生成后缓存

## 当前可直接验证的功能

### 1. 桌面收信

运行后进入桌面主场景，推进一天即可看到新的明信片堆。

### 2. 记忆沉淀

进入 `记忆` 页写下几条记忆，玩家会看到它们先进入记忆册；开发阶段仍可单独打开：

- `past_self_debug` 调试页

当前保存体验是：

1. 点击“保存这段记忆”
2. 记忆立刻进入记忆册
3. 页面不会卡住
4. 后台异步完成 AI 分析
5. 完成后会出现自动淡出的轻提示

即可打开调试页，直接观察记忆如何被沉淀成长期画像。

### 3. 背景音乐

进入游戏后会自动播放 BGM；在 `设置` 页可控制：

- 是否播放背景音乐
- BGM 音量

修改后会立即生效，并在重启后保留。

### 4. 重置存档

设置页现在还提供 `重置存档` 按钮：

- 点击后会先弹出二次确认
- 确认后会清除当前 `user://player_save.json` 里的游戏进度
- 会回到第一次打开游戏时的起始标题页，再从那里重新进入选家乡流程
- API / 模型 / 背景音乐设置仍保留在 `user://model_settings.json`

## API 配置说明

设置页支持任何 OpenAI 兼容端点。

### 文本模型

常用字段：

- `baseUrl`
- `apiKey`
- `model`
- `temperature`
- `maxTokens`
- `extraHeaders`

### 图像模型

常用字段：

- `baseUrl`
- `apiKey`
- `model`
- `imageSize`
- `quality`

未配置 API Key 时，项目仍可使用 `SeedData.gd` 和本地回退逻辑运行。

## 当前实现状态

### 已落地

- 桌面主界面与明信片堆叠
- 写信系统
- 记忆输入与记忆存储
- `past_self_profile` 长期画像
- 过去的我调试画像页
- 真实场景检索层基础版
- 证据驱动的图像提示词构建
- 全局 BGM 与设置页控制

### 已设计并预留接口，但仍可继续增强

- 视频 / 音频记忆内容解析
- 更强、更丰富的外部真实场景检索
- 检索结果质量评分与更细的清洗逻辑
- “哪条记忆正在影响生成”的更细粒度可视化

## 开发说明

- 所有全局状态通过 `autoload/` 统一管理
- 所有场景切换都通过 `SceneRouter.goto("scene_name")`
- 文本 / 图像 API 层集中在 `ApiClient.gd`
- 无状态服务集中放在 `services/`
- onboarding 页的木板按钮现在为 `normal / hover / pressed / focus / disabled` 全状态统一样式，不会再在禁用或点击后退回默认灰按钮
- onboarding 现在兼容“独立场景进入”和“Main 内路由进入”两种模式；确认进入游戏后，如果当前不在 `Main` 内，会自动切回 `Main` 再进入主界面
- 如果要继续扩展记忆系统，优先从：
  - `MemoryStore.gd`
  - `MemoryInterpreter.gd`
  - `RetrievalLayer.gd`
  - `PromptBuilder.gd`
 这四处入手
