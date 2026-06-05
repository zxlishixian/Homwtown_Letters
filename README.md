# 故乡来信 — Godot 4.6 叙事游戏

> Hometown Letters · 一个围绕“过去的我、记忆底色与会慢慢长出真实故乡的明信片系统”展开的 AI 叙事游戏原型

## 项目简介

这是一个 **Godot 客户端 + Python 后端服务** 的双层项目。

## 当前里程碑

当前版本已经达到一个关键里程碑：

- 后端已经能够从网络中持续检索真实中文网页资料
- `real_web_evidence` 已经开始稳定增长，不再只依赖本地种子与 fallback
- `generation_context` 已经接管明信片生成主链
- 搜索到的真实信息已经可以被融合进最终生成的图片，而不再只是停留在日志或缓存里
- 后端已经新增 `Scene Library` 层，系统开始从“生活场景”而不只是“地点标签”进行采样
- `selected_scene` 已进入 `generation_context`，并作为图像生成的主场景骨架
- 明信片文案现在会使用 `past_self_profile` 生成“过去的我口吻锚点”，不再统一套用泛化的小孩日记口吻
- 明信片玩家可见文本新增清洗层，避免“本地事实 / 检索摘要 / 证据”等内部资料标签泄漏到正文
- 写信已经不再只是 flavor 文本，而是会生成 `pending_intent` 与 `letter_signal`
- 写信既能短期影响 next day 的去向，也能长期把新地点 / 新方向种进故乡 world model
- 系统已经开始从 Closed World 走向 Open World：即使玩家写到当前系统从未见过的新地点，也会被接住并触发后续世界扩展

这意味着项目已经从“会生成故乡感的内容”，推进到了“会逐步长出更像真实家乡的世界模型”这一阶段。

项目当前的核心体验是：

- 玩家进入一张桌面场景
- 桌上会出现“今天收到的一沓明信片”
- 可以逐张翻看、写信、写记忆
- 写信偏向主动影响未来
- 记忆偏向长期塑造“过去的我”的人格底色
- 故乡不会静止不变，而是会在后台逐步建立证据库
- 玩家写下的记忆与上传的图片会不断修正这个故乡
- 生成图片前不在 Godot 里联网搜索，而是由后端先检索、缓存、融合证据，再返回给游戏

当文本或图像 API 未配置、或后端不可用时，项目仍会自动回退到本地种子数据与本地画像逻辑，保证原型可运行。

## 当前主要特性

- **桌面主界面**：主界面不是三栏网页布局，而是桌面场景 + 明信片堆叠
- **邮箱物件入口**：顶部左侧用独立邮箱图片作为返回桌面的入口，而不是和右侧导航复用同一种木牌按钮
- **横向明信片生成**：图像请求会优先规范成横向尺寸，避免先生成方图再被明信片框大幅裁切
- **图片比例设置与 UI 分离**：设置页里的图片比例/尺寸只影响 AI 出图和明信片裁切，不会改变顶部按钮、邮箱入口或 Next Day 的界面尺寸
- **明信片堆叠系统**：当天收到的明信片会以 stack 形式叠放，可逐张点开
- **明信片详情弹窗**：支持查看、关闭、继续看下一张
- **明信片文本清洗**：标题、正文与标签展示前会经过 `PostcardTextSanitizer`，过滤内部证据标签与调试式资料说明
- **过去的我口吻锚点**：明信片正文会根据长期画像里的情绪底色、叙述气质、身份线索、感官偏好与注意物来决定“我会怎么写”
- **写信系统**：写给过去的自己，作为较显性的未来影响输入
- **写信 = Intent + World Update Trigger**：写信会生成 `pending_intent`（短期行为约束）与 `letter_signal`（长期地点信号），而不再只是 prompt 背景材料
- **开放地点注入**：写信提到的地点即使尚未存在于 `placesForDailyScenes / Scene Library / evidence` 中，也会被识别成新地点候选并接入系统
- **记忆系统**：支持文本为主、并为图片 / 视频 / 音频保留接口
- **记忆册视图**：玩家默认只看到原始记忆、时间、标签和温柔状态提示，不会直接看到结构化 JSON
- **沉浸式画像展示**：Memory 页会把“过去的我”转成玩家可读的模块，例如“我总会想起的地方”“我会先注意到的东西”“过去的我是个怎样的小孩”
- **独立写记忆页**：点击“记下一件小事”会进入单独的 `MemoryWriteScene`，提交后立刻返回，AI 分析在后台继续进行
- **写记忆页图片选择**：独立写记忆页已接入图片选择器，所选图片会作为记忆证据参与后续明信片图像生成
- **记忆详情视图**：Memory 页中的每条记忆都可点击展开，查看完整文本、时间、标签、图片和“这张照片会慢慢影响后续画面”的说明
- **Past Self Profile**：把原始记忆慢慢沉淀成“过去的我”的长期画像
- **记忆调试页**：保留开发调试入口，用于查看“过去的我”当前被塑造成什么样
- **后端故乡证据系统**：基础故乡建库、记忆理解、图片理解、搜索 query 生成、联网检索、证据缓存与融合都迁移到后端
- **Scene Library（场景库）**：后端会从 `memory + evidence` 中逐步长出多个局部生活场景，scene 是“局部空间片段 / 生活瞬间”，不是简单 place 标签
- **Scene Anchor 边界规则**：每个 scene 带 `scene_anchor`，用于约束局部空间边界，避免“大坝 + 吊桥 + 校门”这类跨场景元素被错误拼到同一 scene
- **故乡证据先种子后补强**：初始化时先立刻写入本地故乡骨架与场景种子证据，外部搜索在后台慢慢补强，避免首次进入或写记忆时卡住
- **真实场景检索层**：Godot 端只保留本地证据整理；真正的联网搜索只在后端执行
- **真实网页证据接入生成**：`real_web_evidence` 会进入 `generation_context` 并参与图像生成，不再只是缓存或调试信息
- **Scene-driven 图像生成**：图像 prompt 已改为先画 `selected_scene`，再用 evidence 补真实性细节，降低固定“湖边模板”的主导性
- **镜头随机化与跨场景抑制**：图像 prompt 会加入 `camera_mode`，并禁止把不属于当前 scene 的大坝 / 吊桥 / 校门 / 小潭等远景地标硬拼进同一张图
- **模型测试与正式生成错误透明化**：设置页模型测试会显示真实 provider 错误；正式出图失败时，明信片元数据也会保留真实错误原因、状态码和 provider error 字段
- **横图优先生成**：明信片图片默认按 16:9 横图生成，provider 不支持时会自动降级并记录实际生效尺寸
- **明信片收藏页**：网格展示、筛选、点击查看详情
- **设置页**：文本模型 / 图像模型 / 背景音乐统一配置
- **隐形后台队列**：初始化故乡、记忆分析、增量证据搜索都在后台执行，不阻塞写记忆、Next Day 或页面跳转
- **后端设置自动落盘**：客户端启动时会自动补齐并保存 backend 配置，避免因为本地设置缺字段而退回旧的纯本地链路
- **图像尺寸受控回退**：设置页的 `image size` 会真正进入图像请求；如果当前模型不支持该尺寸，系统会选择最接近的受支持横图尺寸，并把请求尺寸 / 实际使用尺寸记录到明信片数据中
- **全局背景音乐**：自动播放 `res://sound_track/面會菜.mp3`，支持循环、开关、音量与持久化
- **本地存档**：玩家状态和设置会保存到 `user://`

## 快速开始

1. 使用 **Godot 4.6+** 打开本项目目录
2. 安装后端依赖：
   ```bash
   cd backend
   python3 -m venv .venv
   source .venv/bin/activate
   pip install -r requirements.txt
   ```
3. 启动后端：
   ```bash
   uvicorn app.main:app --host 127.0.0.1 --port 8787 --app-dir backend/app
   ```
4. 回到项目根目录，按 **F5** 运行主场景 [Main.tscn](/Users/horseli/code/hometown-letter-godot/scenes/Main.tscn)
5. 首次进入可先在「设置」页配置文本 / 图像 API
6. 即使不配置 API，项目仍可使用本地种子数据运行；只是“真实故乡证据增长”能力会退回本地弱化模式

## 故乡 Agent 配置与观察

- 设置页现在新增了 `故乡 Agent` 区块
- 可以直接配置：
  - `启用 Agent`
  - `后端地址`
  - `开发者 User ID`
- 可以直接点击：
  - `检查 Agent`
  - `打开观察页`

观察页会显示：

- 当前故乡档案
- 证据库内容
- 单条记忆影响
- 过去的我画像
- 最近变化与差异
- 搜索日志与图片影响链

如果 `检查 Agent` 提示后端未连通，请先确认：

1. 后端 `uvicorn` 进程正在运行
2. 设置页里的 `后端地址` 与启动端口一致
3. `故乡 Agent` 开关处于启用状态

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
- 这类内容现在不再只是“给 prompt 提供一点气氛”
- 系统会优先尝试把信解析成：
  - `pending_intent`
  - `letter_signal`
- `pending_intent` 用来约束 next day：
  - 更可能去哪里
  - `currentPlace` 如何落地
  - `eventSummary` 如何变成“我真的去了”
- `letter_signal` 用来推动故乡长期成长：
  - 进入 memory/world model
  - 增加 recent place signal
  - 触发后续 scene / evidence / search 方向
- 即使玩家写到的是当前系统没见过的新地点，系统也会尽量把它接成一个新的地点方向，而不是直接忽略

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

`故乡基础档案 + 证据缓存 + 玩家写信 + past_self_profile + 最近记忆分析 + Scene Library + 今日动作`
→ 生成当日 daily 状态
→ 选择 `selected_scene`
→ 生成明信片文案
→ 生成图像提示词
→ 图像模型绘制图片

当前这几层的职责已经基本拆开：

- `daily`
  - 更像“今天发生了什么”
- `selected_scene`
  - 更像“今天到底画哪一个生活场景”
- `evidence`
  - 更像“这个 scene 长得像不像真的”
- `past_self_profile`
  - 更像“这个故乡世界长期偏向什么”，也会决定明信片正文里“过去的我”的说话方式、注意力和反应

当前图像生成会优先请求横向尺寸，默认是 `1536x1024`。如果当前 provider / model 不支持这个尺寸，系统会自动尝试更兼容的横图尺寸，并把：

- `requested_image_size`
- `effective_image_size`
- `used_size_fallback`

写进明信片元数据，方便后续调试。

如果正式图像生成失败，系统还会把这些真实错误信息一并写入明信片元数据，方便定位 provider / 参数 / 网络问题：

- `used_image_fallback`
- `image_generation_error`
- `image_failure_reason`
- `image_provider_status_code`
- `image_provider_error_message`
- `image_provider_error_code`
- `image_provider_error_type`

## 目录结构

```text
├── project.godot
├── README.md
├── art/                          # UI 贴图资源
├── assets/                       # icon / 字体等
├── sound_track/
│   └── 面會菜.mp3                # 全局背景音乐
├── backend/
│   ├── requirements.txt
│   └── app/
│       ├── main.py               # FastAPI 入口与 debug 接口
│       └── services/
│           ├── hometown_bootstrap_service.py
│           ├── memory_analysis_service.py
│           ├── evidence_retrieval_service.py
│           ├── evidence_cache_store.py
│           ├── evidence_fusion_service.py
│           ├── profile_updater_service.py
│           └── scene_library_service.py
├── autoload/
│   ├── ApiClient.gd              # API 适配层，推进一天 / 保存记忆 / 保存信件
│   ├── AudioManager.gd           # 全局背景音乐管理
│   ├── GameState.gd              # 全局状态、存档中的明信片 / 信件 / 记忆 / 过去的我画像 / pending_intent / letter_signals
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
│   ├── BackendApiService.gd      # Godot -> 后端桥接
│   ├── PromptBuilder.gd          # 文本 / 图像 Prompt 生成（已支持 selected_scene 主导）
│   ├── PostcardTextSanitizer.gd  # 明信片玩家可见文本清洗，防止内部证据标签泄漏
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
  - 当前已经会生成：
    - `pending_intent`
    - `letter_signal`
  - 前者用于 next day 的短期行为约束，后者用于把新地点 / 新方向种进 world model

- **记忆**
  - 更偏长期塑造过去的我
  - 影响更缓慢、隐性、累积
  - 更像长期人格、审美和感受底色

### 2. 记忆如何工作

当前记忆系统不是“把玩家刚输入的话下一张就直接复述”，而是：

1. 原始记忆先被保存进记忆册
2. Godot 客户端把原始记忆立刻存本地，然后把这条记忆异步发给后端
3. 后端 `MemoryAnalysisService` 用 LLM 把单条记忆分析成结构化 JSON
4. 后端 `EvidenceRetrievalService` 根据地点/物件/图片证据触发增量搜索
5. 后端 `ProfileUpdaterService` 把分析结果按“弱影响、累积影响、延迟影响”融合进长期画像
6. Godot 客户端优先使用后端返回的画像与证据；后端不可用时才回退到本地 `ProfileUpdater`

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

这些画像字段也会进入明信片文案生成：

- `narrative_disposition` 决定句子更安静、直接、克制还是轻快
- `emotional_tones` 决定情绪底色，但只通过小动作和短反应显现
- `scene_attention` 与 `sensory_biases` 决定“过去的我”会先看见什么、听见什么、摸到什么
- `identity_signals` 只影响细小行为和反应，不会被解释成画像报告

因此明信片正文不再只是“像小孩写的日记”，而是尽量像这个玩家记忆里慢慢长出来的“过去的我”会写下来的几句话。

### 3. 多模态记忆支持

目前已经设计成可扩展的多模态结构：

- 文本
- 图片路径
- 视频路径（接口预留）
- 音频路径（接口预留）
- 标签
- 关键词
- 地点提示

## 后端架构

### 1. 职责划分

- **Godot 客户端**
  - 玩家输入与界面展示
  - 本地存档
  - 请求后端 API
  - 绝不主动做联网搜索

- **Python 后端**
  - 故乡基础建库
  - 记忆理解
  - 图片证据理解与增量触发
  - 联网搜索与清洗
  - 证据缓存
  - 长期画像更新
  - 证据融合
  - 开发者调试接口

### 2. 核心后端模块

- `HometownAgent`
  - 一个持续运行的后台 Agent，而不是一次性函数
  - 持续读取：
    - 故乡档案
    - 记忆账本
    - 玩家图片引用
    - 当前证据库
    - 当前画像
  - 每轮判断：
    - 哪些地方还不真实
    - 缺的是地点真实性、生活细节还是视觉证据
  - 再自主规划搜索目标和 query

- `HometownBootstrapService`
  - 初始化故乡时运行
  - 根据省 / 市 / 区县建立 `hometown_base_profile`

- `MemoryAnalysisService`
  - 处理单条记忆
  - 输出：
    - `place_candidates`
    - `scene_keywords`
    - `objects`
    - `sensory`
    - `emotion`
    - `search_queries`
    - `short_term_effect`
    - `long_term_effect`

- `EvidenceRetrievalService`
  - 负责多源搜索与结果清洗
  - 当前优先源：
    - 小红书
    - 游记
    - 博客
    - 论坛
    - 自媒体
  - bootstrap 阶段不再一开始就用很窄的 `site:` 限制，而是先用短 query 做宽召回，再按来源和地点相关性打分
  - query 会按三类模板拆分：
    - 地点模板
    - 生活场景模板
    - 视觉细节模板

- `EvidenceCacheStore`
  - 存：
    - `base_profile`
    - `scene_evidence`
    - `image_evidence`
    - `query_history`
    - `profile_timeline`
    - `memory_ledger`

- `EvidenceFusionService`
  - 融合：
    - 故乡证据
    - 玩家图片
    - 玩家近期记忆
    - 长期画像
    - 当前剧情

- `ProfileUpdaterService`
  - 在后端重建并更新时间线化的 `past_self_profile`

### 3. Agent / Tools / Store 三层

- **HometownAgent（决策层）**
  - 决定下一轮要补哪种证据
  - 控制搜索节奏
  - 维护 agent 状态与冷却

- **Tools（执行层）**
  - `SearchTool`
  - `ExtractTool`
  - `ImageAnalyzeTool`
  - `StoreTool`

- **EvidenceStore / World Model（世界模型）**
  - `hometown_base_profile`
  - `evidence_cache`
  - `memory_ledger`
  - `past_self_profile`
  - `profile_timeline`
  - `agent_state`

### 4. 搜索触发机制

- 初始化故乡时：做一次基础搜索
- 游戏中：
  - 高频地点
  - 新物件
  - 上传图片
  - 新记忆中的强场景词

这些触发不是直接拉起一次性检索函数，而是只负责 **唤醒 Agent**。真正执行时由 `HometownAgent` 后台循环一轮一轮推进。

这些轮次都通过 **后台队列 / BackgroundTasks + Agent loop** 隐形执行，不阻塞：

- 写记忆
- Next Day
- 页面切换

### 5. 图片生成融合策略

- **无玩家图片时**
  - 50% 故乡图片证据
  - 30% 故乡文字证据
  - 20% 文本剧情

- **有玩家图片时**
  - 40% 玩家图片
  - 35% 故乡图片证据
  - 15% 故乡文字证据
  - 10% 文本

### 6. 开发者观察模式

玩家不可见，但后端已经提供调试接口：

- `GET /debug/hometown/{user_id}`
  - 当前故乡档案
  - 证据库
  - 最新画像差异

- `GET /debug/profile/{user_id}`
  - 当前画像
  - 时间线快照
  - 单条记忆分析账本

- `GET /debug/logs/{user_id}`
  - 搜索日志
  - 记忆分析日志
  - 融合日志

- `GET /debug/agent/{user_id}`
  - Agent 当前状态
  - 最近决策轮次
  - 当前排队原因

这些接口可以用来观察：

- 当前系统认为什么是“这个家乡”
- 新记忆触发了哪些搜索
- 哪些地点/景物被强化
- 哪些画像字段发生了变化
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

### 5. 明信片文本安全边界

证据、资料摘要和调试字段只应该服务生成，不应该直接出现在玩家看到的明信片里。

当前有三层保护：

1. `PromptBuilder` 会明确要求模型只把真实资料当作背景理解，正文不得写出“本地事实”“检索摘要”“证据”等内部标签
2. `ApiClient` 在保存新明信片前会清洗标题、正文和标签
3. `PostcardDetailView` 展示旧明信片时也会再次清洗，兼容已经存在于存档里的异常文本

如果文本模型返回空正文或正文被清洗为空，系统会退回到一段简短、温和的本地 fallback 文案，保证明信片仍可读。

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
- 标题页进入启程页时，会优先通过 `Main` 内的 `SceneRouter` 跳转，避免脱离主壳后出现“初始化已写入，但页面停在原页”的假卡住状态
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
