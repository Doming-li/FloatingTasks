<p align="center"><img src="Packaging/Logo.png" width="84" alt="FloatingTasks"></p>
<h1 align="center">FloatingTasks · 悬浮任务看板</h1>
<p align="center">把正在做的事留在 Mac 桌面上。切回项目时，一眼就知道下一步做什么。</p>
<p align="center"><a href="https://github.com/Doming-li/FloatingTasks/releases/latest"><strong>下载 Mac 版</strong></a>　·　macOS 14+　·　Apple 芯片与 Intel　·　无需注册</p>

<table>
<tr>
<td width="54%" align="center" valign="top">
<strong>完整看板 · 记下下一步</strong><br><br>
<img src="docs/screenshots/board.png" width="370" alt="完整看板，正在发布新版下载页，下一步检查手机端排版，下方还有四项待办">
</td>
<td width="46%" align="center" valign="top">
<strong>统计浮窗 · 看一眼进度</strong><br><br>
<img src="docs/screenshots/summary.png" width="262" alt="统计浮窗，紧急 2 项，其他待办和进行中 3 项，已完成 2 项">
<br><br>
<strong>任务列表 · 切换手头的事</strong><br><br>
<img src="docs/screenshots/list.png" width="314" alt="任务列表，五项未完成任务，可直接开始或完成">
</td>
</tr>
</table>

## 一件任务，三种看法

写完下载页文案，临时要去确认发布邮件？先在「做到哪了」里写下「下一步检查手机端排版」，再切换任务。回来时，看板会把这行备注放在任务标题下面。

- **完整看板**　点标题记录进度、设置提醒或关联 GPT 对话。点图钉让看板保持在其他窗口上方。
- **任务列表**　点 ▶ 开始另一件事，原任务会暂停。点 ✓ 标记完成，误点后可以撤销，或到「已完成」里恢复。
- **统计浮窗**　🔴 紧急、🟡 其余待办和进行中、🔵 已完成。每件事只计一次，点数字就能查看对应任务。

用右上角的箭头逐级收起或展开。上图中有 5 项未完成，其中 1 项正在做，另外 4 项在待办列表里。

## 开始使用

1. 打开 [最新版下载页](https://github.com/Doming-li/FloatingTasks/releases/latest)，在 **Assets** 中选择名称含 macOS 的 ZIP。解压后把「任务看板.app」拖到「应用程序」。
2. 按 **Control + Option + N**，输入任务名，选「普通」或「紧急」，回车保存。
3. 点 × 可隐藏看板，提醒仍会生效。点菜单栏图标重新显示，按 **Command + 0** 把窗口移回屏幕中央。退出应用后提醒会暂停。

体验版仅做了本地签名，未经 Apple 公证。请确认文件来源并阅读 [Apple 的安全提示](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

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
