<p align="center"><img src="Packaging/Logo.png" width="112" alt="FloatingTasks"></p>
<h1 align="center">FloatingTasks · 任务看板</h1>
<p align="center">随手记下下一步，切回项目时知道从哪里继续。</p>

一款用 SwiftUI 和 AppKit 编写的 macOS 悬浮任务看板。支持 Apple 芯片和 Intel Mac，最低系统版本为 macOS 14。无需注册账号。

## 快速开始

在仓库的 **Releases** 下载 macOS ZIP，解压后把「任务看板.app」拖进「应用程序」。体验版仅做了本地签名，未经 Apple 公证。请确认文件来源并阅读 [Apple 的安全提示](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

1. 按 **Control + Option + N** 快速记录，选择普通或紧急，回车添加。
2. 点任务标题记录进度、设置提醒或关联对话。提醒需要应用保持运行。
3. 用右上角箭头在完整看板、任务列表和统计浮窗间切换。点数字可筛选任务。
4. 点勾结束任务。误操作可撤销，也可以在已完成列表恢复待办。

| 浮窗颜色 | 统计范围 |
| --- | --- |
| 🔴 紧急 | 标记为紧急的未完成任务 |
| 🟡 待办及进行中 | 其余未完成任务 |
| 🔵 已完成 | 全部已完成任务 |

点击 × 隐藏窗口，点击菜单栏图标重新显示。按 Command + 0 把窗口移回屏幕中央。

## 数据和隐私

任务、备注和关联链接保存在当前用户的 `~/Library/Application Support/FloatingTasks/` 下，采用明文 JSON 和本地备份。草稿和窗口偏好存放在本机用户设置中。

对话关联为可选功能。打开选择器后，程序会只读查询本机 `~/.codex/` 中的会话索引，显示 VS Code 会话标题和项目名。也可以手动粘贴 ChatGPT 链接。打开链接时会交给对应客户端或浏览器处理。

## 本地构建

使用带 macOS 26 SDK 的 Xcode 或 Command Line Tools。在仓库根目录运行以下命令。

```bash
bash Packaging/build.sh
open 任务看板.app
```

脚本编译 arm64 和 x86_64 两个架构，合并签名并验证解压后的应用。分享包输出到 `GPT下载/`。macOS 26 使用原生玻璃效果，早期系统使用毛玻璃背景。

## License

[MIT](LICENSE)
