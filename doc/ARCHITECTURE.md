# 声骸助手技术架构与维护规范

适用于 macOS、Windows 的 Flutter 客户端与同项目的本地浏览器预览。界面、交互和可访问性验收见 [界面设计规范](DESIGN.md)，开发入口与图鉴出处见 [README](../README.md)。

## 应用边界

角色、图鉴、权重和技能数据随应用分发。评分、概率、止损策略与属性面板在本地计算。声骸库与配装由用户维护，通过 JSON 交换快照。应用无需登录或后端服务。`pnpm dev` 只启动开发预览使用的 Flutter Web Server，桌面客户端与浏览器复用同一份 Dart 代码。[入口](../lib/main.dart) · [资产声明](../pubspec.yaml) · [预览脚本](../scripts/preview.mjs)

```mermaid
flowchart LR
    A[内置数据] --> B[Flutter 启动入口]
    B --> U[止损计算、角色配装、声骸仓库]
    U --> M[Dart 领域计算]
    M --> U
    U --> B
    B --> S[LibraryStore]
    S <--> P[桌面文件或浏览器本地存储]
    S <--> J[用户导入导出的 JSON]
```

## 模块与依赖

| 位置 | 职责 |
| --- | --- |
| `lib/main.dart` | 装载资产，注入图鉴、权重与存储，管理窗口内导航和共享档案，统一查询本地状态和提交修改。[启动与共享状态](../lib/main.dart) |
| `lib/ui/` | 处理表单、展示、交互与后台计算的发起。三页共用角色选择与评分，仓库、止损参考与配装选声骸弹窗共用筛选、排序及卡片。配装使用仓库中保存的声骸。[角色选择](../lib/ui/character_fields.dart) · [声骸筛选](../lib/ui/echo_inventory.dart) · [声骸编辑](../lib/ui/echo_editor.dart) · [配装](../lib/ui/collection.dart) |
| `lib/domain/` | 定义声骸和评分预设、权重与词条、概率模型、材料权重、武器和配装属性计算。无需 Flutter 界面或平台存储。`loadout_effects.dart` 使用 `lib/data` 中的声骸图鉴解析装配关联。[评分](../lib/domain/scoring.dart) · [止损](../lib/domain/stop_model.dart) · [配装效果](../lib/domain/loadout_effects.dart) |
| `lib/data/` | 图鉴的 JSON 解析和索引、用户档案的校验合并、桌面与 Web 存储适配。档案和图鉴解析使用领域模块提供的词条、COST 和角色预设定义。[声骸图鉴](../lib/data/echo_encyclopedia.dart) · [档案格式](../lib/data/library.dart) · [存储入口](../lib/data/library_store.dart) |
| `data/` | 应用内置的权重、属性与图鉴快照。档位表维护在领域源码，同时服务编辑、档案校验和概率计算。[权重](../data/loping151_builtin_weights.json) · [档位表](../lib/domain/echo_rolls.dart) |
| `macos/`、`windows/`、`web/` | Flutter 平台入口、构建与运行配置。桌面文件操作和浏览器存储通过 Dart 条件导出分离。[macOS](../macos) · [Windows](../windows) · [Web 入口](../web/index.html) · [存储入口](../lib/data/library_store.dart) |

新增玩法计算放在领域层，界面调用同一套评分与校验规则。平台文件操作放在对应存储适配中。复用已有的档案与界面组件，新增共享接口时应说明调用方和数据约束。[界面组件约定](DESIGN.md#共用交互)

## 启动与运行状态

1. `main()` 初始化 Flutter，并行加载 `pubspec.yaml` 声明的七份 JSON 并解析为类型化图鉴。必需资产损坏时展示内置数据读取失败，停止进入工作区。Web 同时注册 [本地中文字体子集](../assets/fonts/NOTICE.md)，桌面端使用系统字体。[启动逻辑](../lib/main.dart) · [资产声明](../pubspec.yaml)
2. `LibraryStore` 并行读取现有档案与主题偏好。找不到档案时以空库启动。已读取的档案无效时显示错误，停用普通写入和导出，用户可以通过「替换本地」恢复。支持处理桌面端文件选择器授权的旧档。[工作区状态](../lib/main.dart) · [桌面存储](../lib/data/library_store_io.dart)
3. `_HomeState` 持有当前档案和最后保存成功的快照。修改背包余量和资源倾向时，通过 `ValueNotifier<Library>` 只刷新止损页，避免每次按键都重建仓库与配装。配装和仓库在首次访问时构建，随后通过 `IndexedStack` 保留各页状态。仓库与选槽弹窗按可见范围构建卡片，评分与排序按声骸列表和预设缓存。仓库与配装共用所选角色和预设，止损页维护独立的角色、目标、参考和计算状态。共鸣链与条件加成属于面板预览，同一预设下切换宽窄布局后仍保留。持久档案保存的是声骸、各角色预设的配装、背包余量与资源倾向。[共享状态](../lib/main.dart) · [止损页](../lib/ui/calculator.dart) · [角色面板](../lib/ui/character_panel.dart)
4. 普通修改在保存成功后替换页面档案。声骸编辑弹窗等待写入结束再关闭，失败时保留草稿。若检测到其他窗口改动，可在表单中重新加载档案，再按新配装校验 COST。载入本身不写入档案。只有原件全部存档字段都未变化时才允许继续改写原 ID，否则只能以新 ID 另存。背包余量与资源倾向先更新控件，再按写入结果确认。写入失败时显示错误，并在该修改仍为当前版本时回退到最近一次保存成功的档案。支持退出请求的平台等待表单写入结果及队列中后续任务。正在写入的表单失败或仍在导入时取消退出。[保存入口](../lib/main.dart)

## 内置数据与维护

| 资源 | 关键关联 |
| --- | --- |
| 角色与评分预设 | `characterId` 和 `presetFile` 共同定位配装。`presetFile` 取权重快照中预设的 `file` 字段，名称用于显示。[角色权重](../data/loping151_builtin_weights.json) · [规则说明](../data/loping151_echo_scoring_rules.md) |
| 声骸及合鸣 | 图鉴物种 ID 与用户声骸 ID 分开。`catalogId` 定位物种，`setId` 定位套装。异相图鉴按 `baseEchoId` 沿用本体的完整套装列表。旧档缺物种 ID 时用名称和 COST 唯一匹配。缺套装 ID 时只采用名称索引中的唯一结果。图鉴只有一种套装时可回退显示该套装。[图鉴资产](../data/echo_catalog.json) · [图鉴解析](../lib/data/echo_encyclopedia.dart) |
| 角色属性、武器与专武 | 属性按角色 ID 索引。武器使用自己的 `id`，根据角色武器类型决定可装备性。可选的 `signatureCharacterId` 用于标注与搜索专武，解析时校验角色武器类型匹配。[角色属性](../data/character_stats.json) · [共鸣效率基值核对](https://mc.appfeng.com/avatar/1302) · [武器图鉴](../data/weapon_catalog.json) · [武器解析](../lib/domain/weapon_catalog.dart) |
| 配装效果 | 固有技能与共鸣链关联角色 ID，武器技能、声骸技能与合鸣效果分别关联武器、声骸物种与套装 ID。描述文本和结构化加成分别维护。涉及数值的更新应核对适用角色、配装要求和战斗触发条件。[角色技能与共鸣链](../data/loadout_character_effects.json) · [武器技能](../data/loadout_weapon_effects.json) · [声骸和套装技能](../data/loadout_echo_effects.json) |

更新快照时保留来源、版本或采样日期以及上游稳定 ID。显式区分可稳定计算的属性与描述中的其他效果。修改关联 ID 前核对旧档和图鉴引用。新增资产时更新 Flutter 资产清单，并用资产测试验证解析成功及跨资产引用覆盖。[资产声明](../pubspec.yaml) · [图鉴测试](../test/echo_encyclopedia_test.dart) · [武器测试](../test/weapon_catalog_test.dart) · [技能快照覆盖](../test/loadout_effects_test.dart)

## 用户档案与兼容性

### JSON v1

档案采用 UTF-8，解析接受开头的 BOM，大小上限为 2 MiB。根对象要求 `format` 为 `ww-echo-helper`、`version` 为 `1`，并包含 `echoes` 和 `loadouts` 两个列表。桌面与 Web 共用同一个解析器，读入、导出和保存使用相同的格式校验。[档案实现](../lib/data/library.dart) · [档案测试](../test/library_test.dart)

| 字段 | 规则 |
| --- | --- |
| `echoes[]` | `id` 必须唯一。每件声骸使用合法的 COST 和主词条类型。第一和第二主词条数值均为非负有限数，并且不超过各自满级值。副词条最多五条、类型不重复且必须命中档位表。`catalogId`、`setId`、`setName` 为可选元数据。 |
| `loadouts[]` | `characterId` 与 `presetFile` 的组合唯一，必须在当前权重中存在。`slots` 恰有五项，空槽为 `null`。有值的槽位引用档案中不同的声骸 ID，合计 COST 最多 12。`weaponId` 可选，未知武器 ID 也可随档案保留。 |
| `resourceMode` | 可选。有效值为 `auto`、`experience`、`balanced`、`tuners`。未指定时界面使用「均衡」，导出快照亦补为 `balanced`。 |
| `resourceInventory` | 可选。须包含 `experience` 与 `tuners`，各为非负安全整数或 `null`。可选的 `tubes` 对象按 `premium`、`advanced`、`medium`、`basic` 记录各档密音筒数量，只保存已填档位。提供明细时，`experience` 必须等于按数量折算的合计。数量和总经验上限均为 `2^53 - 1`。 |

从打开文件选择器到导入完成，暂停当前窗口中的其他档案修改。合并前分别校验两份档案，再按声骸 ID 与角色预设组合覆盖同键记录。`resourceMode` 和 `resourceInventory` 分别覆盖，其中库存对象整体替换，来档缺少的顶层资源字段沿用本地值。合并后的全量数据重新校验，包含声骸更新后影响既有配装的 COST 变化。替换以导入档为完整档案。删除仓库声骸时移除所有引用，配装仅剩武器时仍保留。图鉴元数据与武器 ID 支持保留暂时未知的条目，校验与可装备性分别处理。[档案合并](../lib/data/library.dart) · [删除与导入](../lib/main.dart) · [配装状态](../lib/ui/collection.dart)

### 存储适配

导入、导出与保存均按 UTF-8 字节数检查 2 MiB 上限。入库时对副词条和配装槽位创建只读快照。`Library.validatedJson` 按声骸列表复用已校验的 JSON 前缀和 ID 索引。修改配装、资源档位或背包时只重新校验并编码这些字段，随后检查合成档案的大小。声骸列表有变化时重建索引和前缀。校验和写入依提交顺序[排队](../lib/data/library_write_queue.dart)，单次失败不会中断后续保存。编辑已装备的声骸时，所有引用它的预设都必须满足 COST 上限。

- 桌面使用平台应用支持目录中的 `ww_echo_helper/library.json`。找不到 Flutter 档案时尝试只读旧 Electron 路径，后续保存写入 Flutter 路径。写入时通过 `library.json.lock` 协调进程，以原始字节比对上次快照。超限文件只记录大小及时间戳。锁被占用时返回错误，外部修改或删除后拒绝用旧档覆盖。通过校验后在同目录的临时目录写入并刷新，再重命名替换。导出另选位置，检查实际路径和文件标识，避免通过链接覆盖工作档案、旧档案、主题或锁文件。[桌面存储](../lib/data/library_store_io.dart)
- 浏览器使用当前站点的 `localStorage`，键为 `ww-echo-helper.library`。写入前比较上次读取或保存的原文，检测到其他标签页的修改或删除就拒绝写入。支持 Web Locks 的浏览器在同一个独占锁内完成比较和写入。缺少该接口时仍会比较原文，但不能保证同时写入的原子性。不同站点及设备间通过 JSON 文件手动交换数据。[Web 存储](../lib/data/library_store_web.dart)
- 通过 `library_store.dart` 条件导出保持平台 API 一致。新增档案字段时为旧 v1 文件保留缺省行为，测试导入、导出、合并和再次打开。若确需破坏性结构调整，先定义迁移规则和旧档用例。[条件导出](../lib/data/library_store.dart) · [存储测试](../test/library_store_test.dart)

## 截图识别

1. 在本地定位详情栏。桌面端解码高分辨率截图时先按比例缩小，若黑边或窗口缩放使详情栏的有效高度不足，再从原图取样。Web 保持单次解码。利用主副词条的缩进和行距校验行位置，缺一行数值时仍保留原槽位。[布局定位](../lib/data/echo_screenshot_layout.dart)
2. Web 首次成功定位截图后才加载同站点的 [ONNX Runtime 脚本](../lib/data/echo_ocr_session_web.dart)、字典和模型。脚本下载失败时移除失败的节点，下一次操作可以重试。单线程 Wasm 在代理 Worker 中推理，重复录入复用识别会话。桌面端从[应用资源](../lib/data/echo_ocr_session_native.dart)加载模型。将短数值列与长文本列分批送入识别模型。仅对不确定的行调整裁剪或对比度重读，按数字、单位和合法档位交叉验证。名称读数不确定时收窄裁剪再读。副词条已通过两次读数核对时保留结果，只有仍不确定的词条才进行第三次采样。已知的少数套装误读必须由两次高置信读数和图鉴候选共同确认。结果冲突时留空。若推理返回重复的张量标识，按唯一标识释放并重试一次，拒绝错配的类型和维度。[本机识别](../lib/data/echo_screenshot_ocr.dart) · [字段解析](../lib/domain/echo_screenshot.dart)
3. 编辑器只保留最近一次识别前的表单快照，截图不写入档案。异步粘贴结果不能覆盖读取期间的手工编辑。快捷键仅接管图片粘贴。[录入表单](../lib/ui/echo_editor.dart)

## 计算规则与性能

### 声骸评分

单件原始分是数值乘以当前预设对应的主副词条权重之和。主词条含第一主词条及 COST 对应的固定第二主词条。按该预设和 COST 的上限归一化到 50 分并向下截断到两位，截断分大于 49.95 时显示 50。单件评级使用归一化比例。配装累计各件显示分，总分最高 250，配装评级取总分除以 250。[评分实现](../lib/domain/scoring.dart) · [评分测试](../test/scoring_test.dart) · [取样时的网页评分脚本](https://www.loping151.site/assets/index-BdXFwO1K.js)

止损草稿使用 +25 主词条评估，仓库与配装使用各件保存的实际主词条数值。新建或更换主词条类型时使用满级值，编辑旧档的其他字段时保留原数值。仓库、参考比较与配装共用 `scoreSavedEcho`，避免同一件声骸在同一预设下出现不同分数。[词条编辑](../lib/ui/echo_editor.dart) · [止损草稿](../lib/ui/calculator.dart) · [评分实现](../lib/domain/scoring.dart)

### 达标概率、止损与资源

- 计算条件为已开副词条、已强化阶段、满级主词条贡献、当前权重及目标。剩余词条类型等概率无放回抽取，条件档位概率按每类的公布数值归一化。概率以最终开启五条为准。手动目标使用显示分 `>=`，参考使用严格 `>`。两个参考的「超过任意一件」取较低分，「同时超过两件」取较高分。[库洛韩服概率公告第 3–10 页](https://sdk-prod-cdn-aws.kurogame-service.com/pro/agreement/common/language_ko/product_info.pdf) · [档位表](../lib/domain/echo_rolls.dart) · [止损模型](../lib/domain/stop_model.dart) · [参考入口](../lib/ui/calculator.dart)
- 期望成本模型比较继续调谐与回收后换同 COST、同主词条新胚子。强化阶段与已开词条数分别影响经验和调谐器，当前回收按 75% 经验和 30% 调谐器估算。状态递推选择更低的期望成本，新胚子的重试成本通过迭代求解。最高可能分未达门槛时直接给出止损结论。[成本与状态递推](../lib/domain/stop_model.dart)
- 特级、高级、中级、初级密音筒分别提供 5,000、2,000、1,000、500 点经验。填入任一档后，未填档按零计算。全部清空表示经验未知，显式填零表示库存为零。无明细的旧档保留经验总数，首次填写数量时替换总数，单独修改调谐器不会清除旧经验。[密音筒资料](https://wuthering.gg/zh-Hans/items/development-materials)
- 自动资源档以 `调谐器数 × 1,200` 与背包经验比较。相等时均衡，缺任一输入时提示补齐。经验权重为 1，三档调谐器权重依次为 600、1,200、2,400。自动档建议继续但材料无法开下一条时，页面提示暂缓并列出缺口。[资源偏好](../lib/domain/resource_preference.dart) · [结果展示](../lib/ui/calculator.dart)
- 当前评分随编辑更新，概率和建议只在点击「应用计算」后计算。桌面用 `compute` 执行分析，浏览器先绘制忙碌态再计算，计算仍占用浏览器主事件循环。输入修订号防止旧结果覆盖新输入。模型用已出类型的位掩码、分数上下界与末槽累计分布减少遍历，在显示分临界点保持原判定。同一次分析可复用第四条各档位对应的末槽达标门槛，累加顺序保持不变。最近一次新胚子成本按完整计算条件缓存。只有迭代值精确收敛时才复用未强化状态的策略。[分析入口](../lib/ui/calculator.dart) · [计算实现](../lib/domain/stop_model.dart)

### 角色属性与技能效果

面板原值汇总 90 级基础、满级属性节点及原快照内已计入的常驻固有技能、90 级武器基础属性和声骸词条。攻击百分比乘角色和武器的基础攻击之和，生命和防御百分比乘角色对应的基础数值，再加固定值。配装效果在此基础上按来源加总，扣除原值已计入的同一常驻固有效果。全属性伤害加成按当前角色元素展示。高亮随当前预设，配装后的额外增益独立于声骸评分。[角色面板计算](../lib/domain/character_stats.dart) · [角色面板展示](../lib/ui/character_panel.dart)

合鸣按套装 ID 与声骸种类计数。异相优先通过图鉴的 `baseEchoId` 找到本体，旧档名称回退时只移除「异相」前缀，保留「梦魇」「共鸣回响」「双极」等前缀。同套装的同种声骸只计一件有效件数，选槽时排除当前槽位，按其余装备的套装与种类建立一次冲突索引。选槽弹窗共用这份索引来显示警告和筛选候选。槽位贡献柱直接读取每槽已有评分，柱高以 50 分为上限，合鸣去重与槽位评分独立。[配装效果](../lib/domain/loadout_effects.dart) · [配装界面](../lib/ui/collection.dart) · [合鸣测试](../test/loadout_effects_test.dart)

达到有效件数后才可应用合鸣效果，首位声骸技能以第一槽位判定。已结构化的角色限定和联动装备由当前配装判断。共鸣链从 0 链开始预览，选定链数后启用已解锁节点的常驻加成。战斗触发加成由用户勾选，界面确保同组互斥选项单选。武器技能快照按谐振 1 阶。面板直接计算自身属性，单招倍率、抗性、无视防御、伤害加深和仅作用于队友的效果保留说明。[配装效果与条件](../lib/domain/loadout_effects.dart) · [条件选择](../lib/ui/loadout_effects.dart) · [加成测试](../test/loadout_effects_test.dart)

## 开发与变更验收

| 变更范围 | 应核对的行为 |
| --- | --- |
| 评分、规则、档位 | 同一预设的仓库、配装与参考分一致。核对显示分临界值、门槛比较方向、最高可能分和两种参考目标。[评分测试](../test/scoring_test.dart) · [止损测试](../test/stop_model_test.dart) |
| 配装、角色属性、技能 | 校验槽位与 COST、角色武器类型、已计入加成去重、合鸣件数、首位效果及互斥条件，覆盖快照中角色与物种 ID。[属性测试](../test/character_stats_test.dart) · [技能测试](../test/loadout_effects_test.dart) |
| 数据与保存 | 验证合法 v1 旧档、未知元数据、重复项、缺失引用、破损或超限档案、导入的合并或替换，以及写入顺序与失败恢复。[档案测试](../test/library_test.dart) · [存储测试](../test/library_store_test.dart) |
| 页面和交互 | 覆盖宽窄窗口、左右等高对齐、筛选与选择、角色切换、评分高亮、对比度与 Tooltip 可读性、卡片完整内容和对话框开关，再检查滚动、键盘与提示。[界面规范](DESIGN.md) · [Widget 测试](../test/widget_test.dart) |

本地运行、浏览器预览和桌面打包入口见 [README](../README.md)。桌面工作流锁定 Flutter 版本，依次检查锁文件、格式、静态分析和测试，再按 macOS Apple Silicon 与 Windows x64 生成及校验 ZIP。应用发布版本取自 `pubspec.yaml`，备份兼容版本取自 `Library.version`。[发布工作流](../.github/workflows/desktop.yml) · [应用版本](../pubspec.yaml) · [档案版本](../lib/data/library.dart)
