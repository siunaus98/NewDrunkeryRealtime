# GodotPrompter 技能速查与使用示例

本文用于说明当前已安装的 GodotPrompter。它是一组供 Codex 读取的 Godot 4.x 开发技能，不是 Godot 编辑器插件，也不会在 Godot 的“插件”面板中出现。

## 一、怎么使用

通常只需要用自然语言描述任务，Codex 会根据任务自动匹配相关技能。例如：

```text
请使用 GodotPrompter 的 godot-debugging 技能，分析当前项目这个报错，先定位原因，再提出修复方案。
```

也可以直接说明希望使用的技能：

```text
请使用 godot-code-review 技能检查 Scripts/UI/OrderHud.gd，只报告问题，不修改文件。
```

新建系统时，建议遵循这个顺序：

1. 需求还不清楚：先使用 `godot-grill`，把需要决定的问题集中确认。
2. 需求已经确定：使用对应的领域技能设计和实现。
3. 完成后：使用 `godot-code-review` 检查 Godot 特有问题。
4. 运行测试或验证脚本，确认修改没有破坏现有流程。

对于已经存在的系统，修改一个字段、增加一个状态或修复普通 Bug 时，优先遵循项目现有代码和文档；只有在替换架构、重新设计系统或遇到 Godot 特有问题时，才加载相应技能。

## 二、技能分类速查

### 1. 基础流程与质量

| 技能 | 用途 |
|---|---|
| `using-godot-prompter` | 说明 GodotPrompter 的技能分类、调用方式和工作边界。 |
| `godot-project-setup` | 创建新的 Godot 4.x 项目结构、输入映射、自动加载和基础设置。 |
| `godot-brainstorming` | 设计新功能的场景树、节点选择、数据流和实现步骤。 |
| `godot-grill` | 在开始新系统前，分轮提出关键设计问题并记录决定。 |
| `godot-code-review` | 按 Godot 最佳实践检查节点结构、脚本、信号、性能和资源管理。 |
| `godot-debugging` | 分析 Godot 报错、远程调试器输出、信号链和运行时问题。 |
| `godot-testing` | 使用 GUT 或 gdUnit4 设计和编写 Godot 测试。 |
| `godot-mentor` | 教学模式：解释 Godot 概念、编辑器设置、代码和验证方法。 |

示例：

```text
请使用 godot-code-review 检查当前项目的订单 HUD，重点看节点结构、信号连接和运行时性能，只报告问题。
```

### 2. 架构与代码组织

| 技能 | 用途 |
|---|---|
| `scene-organization` | 设计场景树、场景拆分、组合与继承关系。 |
| `state-machine` | 选择枚举式、节点式或 Resource 式状态机，并设计状态转换。 |
| `event-bus` | 用 Autoload 和类型化信号实现跨系统解耦通信。 |
| `component-system` | 用组件组合代替过深继承，设计可复用节点组件。 |
| `resource-pattern` | 使用自定义 Resource 保存物品、属性、配置和编辑器数据。 |
| `dependency-injection` | 选择 Autoload、服务定位器、`@export` 注入或场景注入。 |

示例：

```text
我们准备新增一个“夜间事件系统”，请先用 godot-grill 确认需求，再用 godot-brainstorming、event-bus 和 scene-organization 设计场景树、信号和数据流，暂时不要写代码。
```

### 3. 玩家、输入与常见玩法系统

| 技能 | 用途 |
|---|---|
| `player-controller` | 设计 CharacterBody2D/3D 移动、加速度、冲刺和常见移动手感。 |
| `input-handling` | 处理 Input Map、键鼠、手柄、触摸和按键重绑定。 |
| `animation-system` | 使用 AnimationPlayer、AnimationTree、混合树和动画状态机。 |
| `tween-animation` | 使用 Tween 做 UI、物体和数值的平滑动画。 |
| `inventory-system` | 设计基于 Resource 的物品、槽位、堆叠和库存 UI。 |
| `ability-system` | 设计技能消耗、冷却、施法、Buff、Debuff 和属性修改。 |
| `dialogue-system` | 不依赖第三方插件时，设计分支对话、条件和对话 UI。 |
| `save-load` | 设计 ConfigFile、JSON 或 Resource 存档方案。 |
| `ai-navigation` | 实现 NavigationAgent、巡逻、追逐、转向和行为树式移动。 |
| `camera-system` | 设计跟随、边界、区域切换、震屏和镜头过渡。 |
| `audio-system` | 设计音频总线、音乐管理、空间音频和音效复用。 |
| `localization` | 使用 TranslationServer、CSV/PO、多语言切换、复数和 RTL。 |
| `procedural-generation` | 使用噪声、BSP、细胞自动机、WFC 和随机种子生成内容。 |

示例：

```text
请使用 player-controller 和 input-handling，检查当前玩家的移动与冲刺逻辑；只修复输入和移动手感问题，不重构其他战斗代码。
```

### 4. UI、HUD 与分辨率适配

| 技能 | 用途 |
|---|---|
| `godot-ui` | 使用 Control 节点、容器、锚点和 Theme 构建界面。 |
| `responsive-ui` | 处理不同分辨率、宽高比、拉伸模式和 DPI 缩放。 |
| `hud-system` | 设计血条、得分、提示、伤害数字、小地图等游戏内 HUD。 |

示例：

```text
请使用 godot-ui、responsive-ui 和 hud-system，检查当前结算面板在 1920×1080 和 1280×720 下的布局，先给出问题清单，不修改文件。
```

### 5. 物理、2D、3D 与视觉效果

| 技能 | 用途 |
|---|---|
| `physics-system` | 处理刚体、碰撞形状、Area、射线、布娃娃、Jolt 和物理插值。 |
| `2d-essentials` | 处理 TileMap、视差、2D 光照、CanvasLayer、2D 粒子和自定义绘制。 |
| `3d-essentials` | 处理材质、光照、阴影、环境、GI、雾、LOD、遮挡和 Decal。 |
| `rendering-pipeline` | 选择渲染器、抗锯齿、光照策略、分辨率缩放和 SubViewport。 |
| `shader-basics` | 编写 Godot Shader、Visual Shader 和后处理效果。 |
| `particles-vfx` | 使用 GPUParticles2D/3D、发射器、轨迹、吸引器和碰撞制作特效。 |
| `math-essentials` | 处理向量、变换、插值、曲线、路径和随机数。 |

示例：

```text
请使用 particles-vfx 和 shader-basics，为当前沙漠场景设计一个低成本的风沙预警效果，先说明节点结构、材质和性能代价。
```

### 6. 联网、多人和后台服务

| 技能 | 用途 |
|---|---|
| `multiplayer-basics` | 设计 MultiplayerAPI、ENet/WebSocket、RPC 和权限模型。 |
| `multiplayer-sync` | 处理状态同步、插值、预测和延迟补偿。 |
| `dedicated-server` | 设计无头导出、服务器架构、房间和部署。 |
| `web-services` | 使用 HTTPRequest、REST/JSON、WebSocket、TLS、重试和鉴权。 |

示例：

```text
请使用 multiplayer-basics 和 multiplayer-sync，设计双人合作料理的订单状态同步方案，只输出架构和风险，不改代码。
```

### 7. 发布、优化、资源与编辑器工具

| 技能 | 用途 |
|---|---|
| `export-pipeline` | 配置桌面平台导出、导出预设和 GitHub Actions。 |
| `web-export` | 处理浏览器导出、线程、COOP/COEP、托管和 `user://` 持久化。 |
| `godot-optimization` | 使用 Profiler 分析 CPU、GPU、绘制调用、物理和内存瓶颈。 |
| `addon-development` | 开发 EditorPlugin、`@tool` 脚本、自定义 Inspector 和停靠面板。 |
| `assets-pipeline` | 管理图片压缩、3D 导入、音频格式和资源导入设置。 |
| `mobile-development` | 处理 Android/iOS 导出、签名、权限、插件和移动端性能。 |
| `multithreading` | 使用 WorkerThreadPool、Thread、Mutex、Semaphore 和线程加载。 |

示例：

```text
请使用 godot-optimization 检查当前 Demo 在敌人较多时的性能瓶颈。先告诉我需要收集哪些 Profiler 数据，再给优化顺序。
```

### 8. GDScript、C# 与原生扩展

| 技能 | 用途 |
|---|---|
| `gdscript-patterns` | 处理静态类型、`await`、Lambda、`match`、导出变量和常用 GDScript 写法。 |
| `gdscript-advanced` | 处理 GDScript 性能、元编程、`@tool` 生命周期和异步陷阱。 |
| `gdextension` | 使用 godot-cpp 或 Rust gdext 编写原生扩展。 |
| `csharp-godot` | 处理 Godot C# 规范、GodotSharp API 和项目设置。 |
| `csharp-signals` | 声明、发送、连接和等待 C# 信号，以及 C#/GDScript 互操作。 |

示例：

```text
请使用 gdscript-patterns 和 gdscript-advanced，检查这段 GDScript 是否存在类型、await、信号连接或每帧分配方面的问题，只报告问题。
```

### 9. 第三方 Godot 插件技能

下面的技能只有在对应插件已经安装到项目后才应该使用。它们提供的是插件专用知识，不会自动安装插件。

| 技能 | 用途 |
|---|---|
| `limboai` | LimboAI 行为树和分层状态机。 |
| `beehave` | Beehave 的 GDScript 行为树、组合器、装饰器和黑板。 |
| `popochiu` | Popochiu 点选式冒险框架、房间、角色、道具和对话。 |
| `dialogue-manager` | Dialogue Manager 的 `.dialogue` 文件、分支、条件、突变和运行时气泡。 |
| `phantom-camera` | Phantom Camera 2D/3D 的优先级、跟随、注视和镜头过渡。 |

示例：

```text
当前项目已经安装 Dialogue Manager。请使用 dialogue-manager，检查这个对话文件的条件和分支是否符合 Godot 4.x 写法。
```

## 三、专用 AI 角色

GodotPrompter 还提供 9 个面向不同工作的专用角色。通常只要描述任务，Codex 会按需要使用它们。

| 角色 | 适合的任务 |
|---|---|
| `godot-game-architect` | 新系统架构、场景树、状态机、信号和跨系统设计。 |
| `godot-game-dev` | 具体实现 Godot 功能、修复实现层 Bug。 |
| `godot-code-reviewer` | 审查 GDScript/C# 的结构、性能和 Godot 陷阱。 |
| `godot-shader-author` | 编写 Shader、后处理、Compositor 和材质效果。 |
| `godot-performance-profiler` | 根据 Profiler 数据定位卡顿、绘制、物理或内存问题。 |
| `godot-animator` | AnimationTree、混合树、IK、骨骼和动画重定向。 |
| `godot-csharp-engineer` | C# 优先开发、信号、GC 和 C# 性能。 |
| `godot-ui-designer` | Control 树、主题、响应式 UI、本地化界面。 |
| `godot-tools-engineer` | EditorPlugin、自定义 Inspector、Gizmo 和 `@tool` 工具。 |

## 四、针对本项目的推荐组合

我们的项目是 Godot 4.x 的 2D 即时制合作料理游戏，已经有完整原型和大量现有系统。推荐优先使用：

- 新机制：`godot-grill` → `godot-brainstorming` → 对应领域技能。
- 现有 Bug：`godot-debugging`，必要时加 `physics-system`、`godot-ui` 或 `input-handling`。
- 订单、结算、商店和教学界面：`godot-ui`、`hud-system`、`responsive-ui`。
- 玩家、搬运、碰撞和设施摆放：`player-controller`、`input-handling`、`physics-system`。
- 敌人和 Boss 行为：`ai-navigation`、`state-machine`、`animation-system`。
- 音乐、NPC 音效和料理台音效：`audio-system`。
- 风沙、流沙、技能和 Boss 特效：`particles-vfx`、`shader-basics`、`tween-animation`。
- 代码整理和大型功能完成后的检查：`godot-code-review`。

推荐提示词：

```text
请按照当前项目已有的代码风格和 Docs 文档处理这个问题。
这是对已有系统的修改，不要重新设计整体架构。
如果需要 Godot 专项知识，请使用最相关的 GodotPrompter 技能。
先说明你选择的技能和修改范围，再修改文件，最后运行相关验证脚本。
```

## 五、使用时的注意事项

1. Skill 是参考规范，不是自动执行器；仍然需要说明目标、范围和验收标准。
2. 不要一次要求加载全部技能。一次任务通常加载 1～3 个相关技能就够了。
3. 第三方插件技能不会替你安装插件，项目中没有对应插件时不要使用它们。
4. GodotPrompter 的通用建议必须服从本项目现有的代码风格、设计文档和验证脚本。
5. 做完修改后，仍然要运行 Godot 启动检查、专项验证或实际试玩。

