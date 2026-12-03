# 声骸助手

《鸣潮》的离线声骸工具，支持五星声骸强化止损、声骸仓库管理和单角色配装评分。使用 Flutter 和 Dart，支持 macOS、Windows 及本地浏览器预览。

[技术架构与维护规范](doc/ARCHITECTURE.md) · [界面与交互规范](doc/DESIGN.md)

## 功能与用法

| 页面 | 用法 |
| --- | --- |
| 止损计算 | 选择角色、预设、COST 和主词条类型，再录入已开的副词条。设好目标和资源倾向后，点右侧「应用计算」，查看最终达标率、参考声骸比较和继续强化或止损的建议。 |
| 角色配装 | 左侧选择角色、预设和武器，右侧从仓库装备最多五件声骸，总 COST 上限为 12。六张等高卡片展示总分和每件声骸的完整词条，每件上限 50 分，整套上限 250 分。 |
| 声骸仓库 | 从图鉴选择声骸或自定义录入。按名称、套装、COST 和第一主词条组合筛选，也可按当前角色与预设的评分排序。悬停查看词条，点「编辑」修改。 |

- **止损目标**　可输入目标分数，也可选一件或两件已有声骸作目标。对比使用 +25 显示分严格超越的概率，选两件时可切换「超过任意一件」或「同时超过两件」。修改计算条件后重新点「应用计算」。
- **背包资源**　「自动」按 1 个调谐器约等于 1,200 经验比较余量。建议继续但材料不足时，会提示开下一条的缺口。也可手动选择偏缺经验、均衡或偏缺调谐器。余量和资源倾向会在下次打开时恢复。
- **角色面板**　按 90 级满技能显示原值和加成后总值，高亮与当前评分预设相符的属性，并用颜色标注固有技能、武器技能、合鸣套装和声骸技能的贡献。「技能与套装」可查看说明，战斗触发加成可按条件勾选预览。
- **装备与录入**　武器按角色适用类型筛选，可按武器名或专武角色搜索，悬停查看 90 级属性及一阶谐振技能。仓库图鉴沿用当前筛选的可用套装。主词条直接选类型，副词条可用下拉或悬停滚轮切换档位。

下图为早期版本的止损界面预览。

![止损计算、自动资源和已有声骸对比](docs/images/stop-calculator.png)

## 本地档案与跨端备份

在顶部用「导出 JSON」备份声骸、配装与武器选择、背包余量和资源倾向。另一端可合并或替换。合并时，同 ID 的声骸和同角色、同预设的配装以导入文件为准。旧备份缺少的资源字段在合并时沿用本地值，替换时按导入内容和默认值恢复。

| 使用环境 | 数据位置 |
| --- | --- |
| macOS、Windows | 应用支持目录下的 `ww_echo_helper/library.json`。新档不存在时会尝试读取旧客户端档案，也可手动导入旧版导出的 JSON。 |
| 浏览器预览 | 当前站点的浏览器本地存储。可用同一份 JSON 与桌面客户端或其他浏览器交换。 |

备份采用 `ww-echo-helper` 格式第 1 版，支持最大 2 MiB 的 UTF-8 文件。运行、评分和计算使用内置数据，可以离线进行。[档案格式与兼容说明](doc/ARCHITECTURE.md)

## 从源码启动

项目要求 Flutter 3.47 或以上版本，桌面构建工作流固定使用 Flutter 3.50.1。浏览器预览还需要 Node.js 和 pnpm。

### 浏览器本地预览

在仓库根目录执行 `pnpm dev`，然后打开 [http://127.0.0.1:4173/](http://127.0.0.1:4173/)。预览使用同一套 Flutter 界面和计算逻辑，无需 Xcode。脚本依次使用 `FLUTTER_BIN`、已有 Flutter 项目配置和 `PATH` 查找 SDK。修改 `pubspec.yaml` 的资源声明后重启预览并刷新页面。按 `Ctrl+C` 停止预览。[预览脚本](scripts/preview.mjs)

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
```

桌面打包工作流支持面向 `main` 的 PR 和手动触发。成功运行会生成 macOS Apple Silicon 与 Windows x64 的 ZIP，版本号取自 `pubspec.yaml`。登录 GitHub 后可从对应运行的 Artifacts 下载，产物保留 90 天。[Actions 运行记录](https://github.com/MAK1MAAaa/WW-echo-Helper/actions/workflows/desktop.yml) · [工作流配置](.github/workflows/desktop.yml)

## 内置数据与参考

- 角色评分采用 Loping151 权重快照。达标概率和止损建议使用官方公开的调谐类型和档位概率。[Loping151 权重站](https://www.loping151.site/builtin) · [内置权重](data/loping151_builtin_weights.json) · [评分规则](data/loping151_echo_scoring_rules.md) · [库洛韩服公告及概率表](https://wutheringwaves.kurogames.com/p/language_ko/product_info.html)
- 2026-12-03 简中快照覆盖 61 个配装角色的 90 级属性及技能节点，并收录 187 种声骸、42 个异相变体和 37 套合鸣效果。[Encore.moe 角色](https://api.encore.moe/zh-Hans/character) · [Encore.moe 声骸](https://api.encore.moe/zh-Hans/echo) · [角色属性快照](data/character_stats.json) · [声骸图鉴快照](data/echo_catalog.json)
- 3.8 武器图鉴收录 43 件四星和 51 件五星武器，标注 41 件已核对的专武归属。[Encore.moe 武器](https://api-v2.encore.moe/api/zh-Hans/weapon) · [库洛官方攻略站](https://mcguide.kurogames.com/) · [武器图鉴快照](data/weapon_catalog.json)
- 固有技能、武器技能、合鸣套装和声骸说明随应用提供。面板预览使用能直接换算到角色自身属性的效果，其余效果可在说明中查阅。[角色固有技能](data/loadout_character_effects.json) · [武器技能](data/loadout_weapon_effects.json) · [声骸技能与合鸣](data/loadout_echo_effects.json)
