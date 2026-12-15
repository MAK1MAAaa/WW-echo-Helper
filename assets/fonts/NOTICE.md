# Web 中文字体

`EchoHan.ttf` 为 [Noto Sans SC](https://github.com/google/fonts/tree/a85815a42757630ce188fdad368c2dfc444d4773/ofl/notosanssc) 的简体中文子集，原始文件为 [NotoSansSC[wght].ttf](https://raw.githubusercontent.com/google/fonts/a85815a42757630ce188fdad368c2dfc444d4773/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf)，SHA-256 为 `a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da`。原字体及子集遵循 [SIL Open Font License 1.1](OFL.txt)。

项目使用 HarfBuzz 15.2.0 固定字重 400，移除字形微调指令，保留可打印 ASCII、界面代码与内置数据使用的非 ASCII 字符及 GB 2312 一级汉字。Web 端以 `Echo Han` 注册，桌面端继续使用系统字体。用户输入超出子集的字符时，浏览器可能需要联网加载其他字体。

更新角色、技能等数据或界面用字后，在仓库根目录使用 Node.js 20 或以上版本及 `hb-subset` 重新生成子集。运行应用不需要这些工具。

```sh
node scripts/subset_web_font.mjs '/path/to/NotoSansSC[wght].ttf'
```
