# Axiligence

**Intelligence, entirely yours.**  智能，尽在掌握。

Axiligence 是独立的原生 SwiftUI 聊天客户端。模型由 Apple Foundation Models 提供。默认使用端侧模型。它不是 Apple 官方应用。

## 构建与启动

使用带完整 SDK 的 Xcode 26 或更新版本。当前工程在 Xcode 27.2、Swift 6.4.2 和 Apple Silicon 上构建。首次解析 Yams 需要网络。应用最低系统版本为 macOS 15，端侧生成需要 macOS 26 及可用的 Apple 智能。

```bash
swift test
make release-assets
open dist/Axiligence.app
export PATH="$PWD/dist/bin:$PATH"
axiligence --help
seldon --help
```

只构建应用可运行 `make app`。使用 `ditto dist/Axiligence.app "$HOME/Applications/Axiligence.app"` 安装到个人应用程序目录，已有同名应用时请先保留旧副本。打包默认采用本地 ad hoc 签名。发布到另一台电脑前需按自己的分发方式签名和公证。

`dist/bin` 的两个命令指向相同的 App 可执行文件。该 PATH 修改只影响当前 Shell，原有安装和脚本保持不变。独立二进制用于无界面调用。带工具的 tar 包同时提供两个命令、资源包与 Python 工具。SwiftPM 也可以直接执行 `swift run axiligence` 和 `swift run seldon`。

## 交互

- ⌘N 新建对话，⌘F 搜索。右击历史记录可置顶、改名和删除。右上角菜单导出当前会话为 Markdown、TXT 或 JSON。
- Return 发送，Shift+Return 换行，⌘. 停止。编辑重发会替换该条消息及后续回复。每轮从对话文本重建模型上下文，达到上限时可缩短消息或新建会话。
- 输入框左边的加号管理工具与离线模式。右边的模型按钮展开五档回答随机性滑杆，分别对应 Temperature 0、0.35、0.7、1、1.5。点击弹层标题可选择可用模型。设置中还可以精调至 2。随机性与模型推理强度无关。
- 麦克风只听写。蓝色波形按钮启用语音输入并朗读下一次回复。需要麦克风与语音识别权限，仅在用户启动后使用本地语音识别。若语言或设备不支持则提示。听写结束后可修改文字，需手动发送。
- ⌘, 打开设置。自定义欢迎词支持 {name} 和 {weekday}。欢迎词只在启动或新对话时抽取。等待词只表示客户端正在等待。勾选“离线模式”会停止当前生成，关闭网络工具及私有云选项。
- Apple Private Cloud Compute 需要 Apple 授予 com.apple.developer.private-cloud-compute。当前本地 ad hoc 包没有该权限，菜单禁用云模型。保留旧的云端选择时会阻止发送，必须手动切换至端侧。用户选中该模型后，上下文将发给 Apple 私有云计算。工具联网另有独立开关。
- 聊天文本在本机以明文 JSON 保存到 ~/Library/Application Support/Axiligence/。临时对话不写入历史。首次运行在该目录内保留旧 Seldon 和 com.singe.seldon 目录的副本，仅导入格式兼容的 conversations.json 和 settings.json。旧程序及脚本不会由迁移器执行。清除历史不会清理旧目录和备份。

## CLI

```bash
axiligence --cli --temperature 0.2
axiligence --prompt "用一句话解释潮汐" --system "请用中文回答"
seldon --prompt "Use calculator for 321 * 123" --tools tools.example.yaml
```

单次请求以最终文本输出，交互模式流式输出。传入 `--tools` 显式授权 CLI 在 YAML 所在目录执行该文件定义的程序，只应使用自己信任的配置。工具通过 Process 和独立参数调用。GUI 只允许内置 Python 脚本和参数形式。calculator 在本机执行，web_search 和 fetch_url 会分别向网络发送查询和网址。需要 /usr/bin/python3。

## 图标和本地资源

原始 Apple智能.png 保持不变。用 Icon Composer 打开 Branding/AppIcon.icon 可编辑浅色和深色背景，以及 Assets/Ribbon.png 彩色前景。需要重新提取透明层时，从仓库根目录运行 `swift scripts/extract.swift`。前景内部沿用原始 RGB，边缘按亮度估计透明度。系统负责外框、玻璃材质、Clear 和 Tinted 外观。运行 `scripts/preview-icon.sh` 可以导出预览，必要时用 ICTOOL 指定 Icon Composer 自带的 ictool。打包时 actool 从 .icon 和 Assets.xcassets 编译 Assets.car 和 AppIcon.icns，并合并图标元数据。欢迎页单独使用本机 SF Symbols 的 apple.intelligence 表示 Apple 智能功能，渐变取自原图的八个颜色样本。

## 来源和版权

Axiligence 的原创贡献采用 [MIT + NO CLAUDE License（MITNC-1.0）](LICENSE)，许可证原文来自 [the-shop/mitnc](https://github.com/the-shop/mitnc/blob/main/versions/MITNC-1.0/LICENSE)。该许可证允许符合条款的个人及商业使用、修改、再分发及销售，但明确排除 Anthropic 及条款定义的相关主体、服务和用途。独立第三方为自身非 Anthropic 目的选择工具的权利，以许可证第 2(c) 节为准。该许可证并非标准 MIT，也不属于 OSI 认可的开源许可证。授权仅限 qssedalto 有权授权的原创贡献，不改变上游 Seldon 和第三方依赖的许可或权利状态。

基于 [Seldon](https://github.com/singe/seldon) by Dominic White (@singe)，基准提交 a93e944。该快照未附单独的 LICENSE，保留原作者权利。未改变上游许可。欢迎词参考 [AERTEX selectWorkTexGreeting](https://github.com/qssedalto/qssed.studio/blob/12eb54cbe19e253fc15a92ee4eab61031387ae21/studio/ui-work-tex-welcome.js)。

Yams、KaTeX 0.16.25、marked 15.0.12、highlight.js 11.11.1 和 DOMPurify 3.3.1 的许可证位于 Sources/seldon/Renderer/Licenses。消息正文通过本地 WebKit 渲染，脚本、样式和数学字体随应用打包。
