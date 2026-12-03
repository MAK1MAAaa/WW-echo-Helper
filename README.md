# 声骸助手

《鸣潮》Flutter 离线桌面客户端，支持五星声骸的止损计算和单角色配装评分。应用使用 Dart，支持 macOS 和 Windows。

## 界面预览

![止损计算、自动资源和已有声骸对比](docs/images/stop-calculator.png)

## 使用

- **止损计算**　选择角色、权重预设及 COST，输入实际主词条和已开副词条。主词条数值留空时按该词条满级值评分。目标分基于 +25 成品，先强化再调谐时可选择已经到达的强化阶段。按经验、调谐器的紧缺程度调整材料权重，稀缺的同主词条胚子可以填入估价。
- **资源紧缺**　在止损页选择「自动」，填入背包剩余的声骸经验和调谐器数量，或手动选择「偏缺经验」「均衡」或「偏缺调谐器」。下次打开会直接恢复上次的资源倾向和背包余量。资源倾向会与当前止损目标、新胚子估价一起用于计算建议。自动模式下，若模型建议继续但背包材料不足以开下一条，结果会提示暂缓并显示缺口。
- **已有声骸对比**　在止损页从声骸库选择一到两件参考声骸。参考分按当前角色、预设及各自的 COST 计算。结果显示当前胚子拉满到 +25 后严格超过每件参考声骸显示分的概率。选两件时，也会显示同时超过两件的概率。
- **用参考声骸作目标**　选好参考声骸后开启「用参考声骸作目标」。选一件时直接以该件的参考分为门槛，选两件时可切换「超过任意一件」或「同时超过两件」。止损建议结合资源紧缺程度和新胚子估价计算。清空参考声骸后，建议会暂停，直到重新选中参考声骸。
- **角色配装**　将自定义声骸存入声骸库，为每个角色预设装备最多五件声骸，总 COST 上限 12。每件满分 50，角色总分上限 250。
- **跨端同步**　用窗口右上角的「导出 JSON」备份声骸、配装、背包余量和资源倾向。在另一台电脑导入时可合并或替换。合并时，同 ID 的声骸、同角色预设的配装和备份中的资源设置以导入文件为准。旧备份缺少的资源字段在合并时沿用本地值，替换时恢复默认。

桌面端把声骸库、配装和资源设置保存到 Flutter 的应用支持目录下，文件为 `ww_echo_helper/library.json`。首次运行会尝试从旧客户端的应用数据目录读取档案。也可在旧客户端导出 JSON，再用新版导入。客户端运行和计算均可离线。

## 从源码运行和打包

使用 Flutter 3.47 或以上版本。本项目在 Flutter 3.50.1 上通过以下检查。

```sh
flutter pub get
flutter analyze
flutter test
```

macOS 使用完整 Xcode 工具链，Windows 使用已安装「使用 C++ 的桌面开发」工作负载的 Visual Studio。使用 `flutter doctor -v` 检查本机环境。[macOS 环境配置](https://docs.flutter.dev/platform-integration/macos/setup) · [Windows 环境配置](https://docs.flutter.dev/platform-integration/windows/setup)

| 平台 | 运行 | 发布构建 |
| --- | --- | --- |
| macOS | `flutter run -d macos` | `flutter build macos --release`，应用位于 `build/macos/Build/Products/Release/` |
| Windows x64 | `flutter run -d windows` | `flutter build windows --release`，分发时保留 `build/windows/x64/runner/Release/` 的完整目录 |

面向 `main` 的 PR 会运行 [GitHub Actions 桌面构建](.github/workflows/desktop.yml)，生成 macOS Apple Silicon 和 Windows x64 的 ZIP。登录 GitHub 后可从构建结果的 Artifacts 区域下载。

## 计算依据

评分使用项目内置的 Loping151 权重快照和评分规则。韩服官方概率表按每种词条的公布概率总和归一化。最终达标率和超越概率均按开满五条计算，词条种类在剩余池中等概率抽取，档位使用该词条的条件概率。[内置权重](data/loping151_builtin_weights.json) · [评分规则](data/loping151_echo_scoring_rules.md)

对比一件时计算 `P(+25 显示分 > 参考分)`。选两件时，超过任意一件用较低的参考分，同时超过两件用较高的参考分。用参考声骸作目标时，止损也按同样的严格超分门槛计算。

止损建议比较继续开与回收重来的期望材料成本。模型假定能继续获得同 COST、同主词条的新胚子，回收按 75% 经验、30% 调谐器估算。强化阶段使用 +0、+5、+10、+15、+20、+25 检查点。

自动模式比较 `调谐器数量 × 1,200` 与剩余声骸经验。前者较少时偏缺调谐器，较多时偏缺经验，相等时归为均衡，两项均为 0 时也归为均衡。计算策略成本时，偏缺经验、均衡、偏缺调谐器分别将 1 个调谐器折合 600、1,200、2,400 经验。

## 参考网站

- 角色内置权重和网页评分逻辑。[Loping151 权重站](https://www.loping151.site/builtin) · [取样时的网页评分脚本](https://www.loping151.site/assets/index-BdXFwO1K.js)
- 调谐词条类型与数值档位概率见公告第 3–10 页。[库洛韩服公告入口](https://wutheringwaves.kurogames.com/p/language_ko/product_info.html) · [公告 PDF](https://sdk-prod-cdn-aws.kurogame-service.com/pro/agreement/common/language_ko/product_info.pdf)
