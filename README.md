# 声骸助手

《鸣潮》的离线声骸工具，提供五星声骸强化止损、分级词条高亮、声骸仓库管理和单角色配装评分。使用 Flutter 和 Dart 开发，支持 macOS、Windows 及本地浏览器预览。

首次打开默认为浅色。点击顶栏右侧的月亮或太阳可切换主题，选择会保存在当前设备或浏览器中，不随 JSON 档案导入导出。

[技术架构与维护规范](doc/ARCHITECTURE.md) · [界面与交互规范](doc/DESIGN.md)

## 核心功能

| 页面 | 说明 |
| --- | --- |
| 止损计算 | 选择角色、预设、COST 与第一主词条，录入已开副词条、强化阶段与新胚子估价；设定分数目标或参考声骸与资源倾向后，点击「应用计算」查看达标率、最高分、超分概率及继续或止损建议。 |
| 角色配装 | 左侧选择角色、预设和武器并查看 90 级满技能面板；右侧六格与左栏等高对齐，左上角总分卡展示总分、评级、下一档差值与五槽贡献构成，其余五槽支持按名称、套装、COST 和主词条筛选并按评分排序装备声骸（总 COST 上限 12）。 |
| 声骸仓库 | 从图鉴选择或手工录入声骸，支持名称、合鸣套装、COST、第一主词条组合筛选及按当前角色评分降序排序；悬停查看完整词条，点击查看详情或编辑保存。 |

### 关键特性

- **止损目标与对比**　支持手动目标分（`>=`）或仓库一至两件已有声骸（严格 `>`）；选两件时可切换「超过任意一件」或「同时超过两件」，改动计算条件后需重新应用。
- **背包资源自适应**　在「目标与资源」选择「自动」，按背包填写特级、高级、中级、初级密音筒的数量，每个分别折合 5,000、2,000、1,000、500 经验。只填持有的档位即可，没有密音筒时在任一档填 `0`。填入剩余调谐器数量后，按 `1 调谐器 ≈ 1,200 经验` 判断资源倾向，应用计算后可查看材料缺口。
- **角色属性与技能预览**　面板显示加成后的属性，括号内列出原值和各来源加成。通过「技能、套装、共鸣链」可查阅效果说明、选择共鸣链数，并勾选战斗触发加成。
- **截图快捷录入**　在仓库的「新建声骸」表单点击「截图识别」选择 PNG 或 JPEG，也可以复制简中声骸详情截图后按 `Ctrl+V` 或 `⌘V`，或点击「粘贴截图」。支持 16:10、4:3、超宽屏和带黑边的截图。仅截取详情栏时，请保留名称、主副词条和右侧数值。识别在本机完成，未确认的字段留空。核对副词条后补齐或删除空行。只需确认第一主词条的类型，数值和固定主词条按五星规则生成。点「撤销识别」可恢复上一次识别前的表单。
- **武器与声骸选择**　武器按角色适用类型过滤并支持专武归属搜索，悬停预览 90 级属性及一阶谐振技能；配装槽位弹窗实时按剩余可用 COST 过滤候选声骸。
- **仓库检索**　仓库和选槽弹窗都能用自定义名称或关联的图鉴原名搜索，支持省略间隔号和空格。按评分排序时，同分声骸保留入库顺序。向下浏览长列表后，可点底部的「返回顶部」回到筛选区。

## 本地档案与跨端备份

在顶部用「导出 JSON」备份声骸、配装与武器选择、背包余量和资源倾向。另一端可合并或替换。合并时，同 ID 的声骸和同角色、同预设的配装以导入文件为准。旧备份缺少的资源字段在合并时沿用本地值，替换时按导入内容和默认值恢复。

各档密音筒数量会随档案保存。旧档只有经验总数时，继续使用「原有经验」。首次填写密音筒数量后，新的合计会替换原有经验。

| 使用环境 | 数据位置 |
| --- | --- |
| macOS、Windows | 应用支持目录下的 `ww_echo_helper/library.json`。新档不存在时会尝试读取旧客户端档案，也可手动导入旧版导出的 JSON。 |
| 浏览器预览 | 当前站点的浏览器本地存储。可用同一份 JSON 与桌面客户端或其他浏览器交换。 |

新建或编辑声骸时，保存失败会保留当前表单。桌面端导出备份时，请选择应用档案和设置文件以外的位置。多个窗口或浏览器标签页打开同一份档案时，如果另一处已保存或清除了档案，旧窗口会停止写入。此时可在声骸编辑表单中点击「载入最新档案」。草稿会保留，核对后再保存。若原件已被修改或删除，只能「另存为新声骸」。

导入期间会暂停其他档案编辑，取消后可继续操作。支持拦截退出请求的桌面端会等待保存完成。若正在保存的声骸写入失败，应用会取消这次退出，方便重试。

备份采用 `ww-echo-helper` 格式第 1 版，支持最大 2 MiB 的 UTF-8 文件。运行、评分和计算使用内置数据，可以离线进行。[档案格式与兼容说明](doc/ARCHITECTURE.md)

## 从源码启动

项目要求 Flutter 3.47 或以上版本，桌面构建工作流固定使用 Flutter 3.50.1。浏览器预览还需要 Node.js 和 pnpm。

### 浏览器本地预览

在仓库根目录执行 `pnpm dev`，然后打开 [http://127.0.0.1:4173/](http://127.0.0.1:4173/)。预览使用同一套 Flutter 界面和计算逻辑，无需 Xcode。脚本依次使用 `FLUTTER_BIN`、已有 Flutter 项目配置和 `PATH` 查找 SDK。修改 `pubspec.yaml` 的资源声明后重启预览并刷新页面。按 `Ctrl+C` 停止预览。[预览脚本](scripts/preview.mjs)

预览服务运行时，内置数据和中文字体从本机加载。首次识别截图时才会从本机加载识别组件与模型。Flutter 调试预览可能尝试在线加载 Roboto，断网时内置字体仍可显示数字和常用中文。生僻自定义名称可能需要浏览器联网补充字体。[字体来源与覆盖范围](assets/fonts/NOTICE.md)

### 桌面端

先运行 `flutter pub get --enforce-lockfile`。macOS 需要完整 Xcode，Windows 需要带「使用 C++ 的桌面开发」工作负载的 Visual Studio。可通过 `flutter doctor -v` 检查本地环境。[macOS 环境配置](https://docs.flutter.dev/platform-integration/macos/setup) · [Windows 环境配置](https://docs.flutter.dev/platform-integration/windows/setup)

| 平台 | 开发运行 | 发布构建 |
| --- | --- | --- |
| macOS | `flutter run -d macos` | `flutter build macos --release`，应用位于 `build/macos/Build/Products/Release/` |
| Windows x64 | `flutter run -d windows` | `flutter build windows --release`，分发时保留 `build/windows/x64/runner/Release/` 的完整目录 |

## 验证与打包

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub --platform chrome test/library_store_web_test.dart test/screenshot_clipboard_web_test.dart test/echo_screenshot_layout_test.dart test/echo_screenshot_editor_test.dart
```

桌面打包工作流支持面向 `main` 的 PR 和手动触发。成功运行会生成 macOS Apple Silicon 与 Windows x64 的 ZIP，版本号取自 `pubspec.yaml`。登录 GitHub 后可从对应运行的 Artifacts 下载，产物保留 90 天。[Actions 运行记录](https://github.com/MAK1MAAaa/WW-echo-Helper/actions/workflows/desktop.yml) · [工作流配置](.github/workflows/desktop.yml)

## 内置数据与参考

- 角色评分采用 Loping151 权重快照。达标概率和止损建议使用官方公开的调谐类型和档位概率。[Loping151 权重站](https://www.loping151.site/builtin) · [内置权重](data/loping151_builtin_weights.json) · [评分规则](data/loping151_echo_scoring_rules.md) · [库洛韩服公告及概率表](https://wutheringwaves.kurogames.com/p/language_ko/product_info.html)
- 2026-12-03 简中快照覆盖 61 个配装角色的 90 级属性及技能节点，并收录 187 种声骸、42 个异相变体和 37 套合鸣效果。[Encore.moe 角色](https://api.encore.moe/zh-Hans/character) · [Encore.moe 声骸](https://api.encore.moe/zh-Hans/echo) · [角色属性快照](data/character_stats.json) · [声骸图鉴快照](data/echo_catalog.json)
- 3.8 武器图鉴收录 43 件四星和 51 件五星武器，标注 41 件已核对的专武归属。[Encore.moe 武器](https://api-v2.encore.moe/api/zh-Hans/weapon) · [库洛官方攻略站](https://mcguide.kurogames.com/) · [武器图鉴快照](data/weapon_catalog.json)
- 固有技能、共鸣链、武器技能、合鸣套装和声骸说明随应用提供。面板预览使用能直接换算到角色自身属性的效果，其余效果可在说明中查阅。[角色固有技能与共鸣链](data/loadout_character_effects.json) · [武器技能](data/loadout_weapon_effects.json) · [声骸技能与合鸣](data/loadout_echo_effects.json)
