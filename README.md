# 轻译 · LiteTranslate

面向 Apple Silicon Mac 的原生划词翻译工具。Swift + AppKit，菜单栏常驻，无 Dock 图标。需要 macOS 15 或更高版本。可选的系统离线翻译需要 macOS 26 或更高版本并已安装中英文翻译资源。

## 安装和更新

在已安装新版 Command Line Tools（macOS 26 SDK 或更高版本）的 Mac 上执行以下命令。首次安装开发工具可运行 `xcode-select --install`。

```sh
git clone https://github.com/Shuwei-Song/LiteTranslate.git
cd LiteTranslate
./build.sh
open dist
```

首次安装时将 LiteTranslate.app 拖到“应用程序”，再从那里打开。在另一台 Apple Silicon Mac 上可以直接传输 dist/LiteTranslate.zip 并解压安装，无需编译工具。应用未经 Apple 公证。若系统阻止打开，优先在目标机器上从源码构建。

更新时先运行 `git pull --ff-only && ./build.sh`。脚本检查候选应用能否满足已安装版本的签名要求。检查失败时只保留测试构建，不发布新版到 dist，不要手动覆盖已安装应用。跨设备更新需在目标机运行 `./check-update.sh /Applications/LiteTranslate.app /路径/LiteTranslate.app`。只在检查通过后退出并替换应用。

首次签名前可运行 `git config --local litetranslate.signingidentity <证书指纹>` 固定本仓库在当前 Mac 使用的代码签名身份。环境变量 `LITETRANSLATE_SIGN_IDENTITY` 可覆盖本机配置。两者都未指定时使用 ad hoc 签名，代码变动通常会改变身份。签名私钥只保存在签名机的钥匙串中，不要提交到仓库。另一台 Mac 建议使用签名机生成的 ZIP，首次安装时单独授权。

从临时签名切换到证书签名也会改变身份。签名检查无法代替系统权限判断。`./build.sh candidate` 仅在 .build 中生成用于核对签名的候选包，不发布、不安装。

## 首次使用

1. 在轻译设置中点“允许辅助功能…”，进入系统设置 → 隐私与安全性 → 辅助功能，允许轻译，然后退出并重新打开。
2. 打开菜单栏“文 A” → 设置。可先勾选 macOS 离线翻译并点击“测试连接”，看到中文后保存。若缺少语言包，可在系统设置 → 通用 → 语言与地区 → 翻译语言中管理。轻译不会自行下载语言包。
3. 使用 Azure 时，在国际版 Azure 创建 **Translator F0** 资源，从“密钥和终结点”复制一枚密钥，按资源填写区域标识（如 eastasia，global 可留空）。测试成功后保存。应用不核验定价层，请在 Azure 门户确认 F0。不要将密钥发到 GitHub 或写入源码。两台 Mac 分别配置，使用相同资源会共享额度。
4. 用鼠标或触控板双击英文单词，或拖选正文。松开 200 ms 后读取选区。按 Esc、重新选择或点击窗口外关闭。菜单栏的「译文字号」可选 15、18、20、22 pt，默认 18 pt，下次划词生效。菜单栏可暂停、切换登录启动、排除当前应用，点击已排除的应用可恢复。默认排除 Visual Studio Code。

## 翻译与隐私

- 选区同时包含汉字和 ASCII 英文字母时，直接跳过翻译。其余选区按字母和汉字计数，ASCII 英文字母与简繁转换发生变化的字符合计不足 30% 时跳过。超过 5,000 个字符时跳过。繁简转换采用 OpenCC 地区用词表和系统字形转换。论文断行、跨行连字符、术语、公式和引用处理均为启发式，空行分段。
- 1–5 词优先查询英文 Wiktionary。点击词典来源可以查看原条目和许可，点击喇叭播放 Wikimedia Commons 美式录音。缺少录音时可使用系统合成语音，检测到多组读音时避免用合成语音猜测。词典模板及中译覆盖不完整，可能缺少词性、变形或音标。内置少量常用释义补充。仅单词词典结果和录音使用本地缓存，按文件内容大小限制为 20 MB，淘汰最久未使用的项。
- 普通英文翻译优先发往 Azure。未配置或请求失败时，仅在已勾选备用服务后调用系统翻译。**启用备用服务仍会联网查词和获取录音。** 不保存句段历史。密钥存于登录钥匙串。
- 识别到的邮箱、网址及部分密钥格式会在本机跳过或替换，无法识别所有秘密。阅读敏感信息时请暂停或排除相应应用。辅助功能无法获取选区时会模拟 ⌘C，尝试恢复原剪贴板。第三方剪贴板记录器可能留下副本，异步复制、并发写入或特殊数据类型可能影响恢复。无法安全备份时跳过。
- 退出轻译并移除应用前，可在菜单栏关闭登录启动。单词缓存位于 `~/Library/Caches/io.github.shuwei-song.LiteTranslate/Words`，如需移除密钥，可在钥匙串访问中查找 `io.github.shuwei-song.LiteTranslate` 的 Azure 项。

## 验证

```sh
./build.sh test
./build.sh test --live
swiftc Sources/{Text,Dictionary,Result,Popup,Services}.swift Tests/Panel.swift -o .build/panel
.build/panel
```

第一项不联网。第二项会查询固定的 Wiktionary 样例、获取录音并尝试系统翻译，输出供人工核对。第三项短暂显示测试窗并断言窗口尺寸、滚动内容和双发音按钮。建议另在 Safari、预览和日常 PDF 阅读器中测试划词、剪贴板恢复、排除规则与连续换选区。

## 来源

- [OpenCC](https://github.com/BYVoid/OpenCC) 的 TWPhrasesRev.txt 按 Apache-2.0 使用，许可随资源保留。
- [Wiktionary](https://en.wiktionary.org/) 词典文本由各条目贡献者提供，按 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 等适用条款使用。展示时提取、简化并组合部分字段。录音许可见 [Commons](https://commons.wikimedia.org/) 各录音文件页。仓库不包含第三方录音。
