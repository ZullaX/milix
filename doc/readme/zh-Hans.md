# Milix

[English](../../README.md)

**适用于 macOS 的平铺式终端**

拆分窗格、管理会话，并同时向多个终端发送输入。

[下载 Apple 芯片版](https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg) · [下载 Intel 版](https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg) · [发行版本](https://github.com/ZullaX/milix/releases)

Milix 是 [Linux 版 Tilix](https://github.com/gnunn1/tilix) 的独立 macOS 实现，使用 Swift、AppKit 和 [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) 构建。

## 安装

Milix 需要 **macOS 13 或更高版本**。下载适合你这台 Mac 的 DMG 文件，打开文件，然后将 Milix 拖到**应用程序**文件夹。首次打开已安装的应用时，如果磁盘映像仍处于挂载状态，Milix 可以推出映像并将安装程序移到废纸篓。

从 DMG 手动安装一次 **v0.2.2 或更高版本**即可启用 Sparkle。之后可以选择 **Milix → 检查更新…**，也可以开启退出时自动安装。公开发行版采用临时签名（ad hoc），Gatekeeper 的行为取决于 Mac 的安全设置。[Apple 的安全打开应用指南](https://support.apple.com/zh-cn/102445)

界面默认使用英语。前往 **Milix → 设置 → 外观 → 语言**修改语言，然后重新启动 Milix。

## 功能

- 水平或垂直拆分终端，在窗口间拖动窗格和标签页，并通过标签页或边栏缩略图切换会话。
- 将输入同步到会话中的多个终端，每个窗格均可单独选择是否参与。
- 配置 Shell、字体、调色板、透明度和各窗格的固定网格。支持导入或导出 JSON 格式的 Tilix 配色方案。
- 将布局存储为 `.tilix` 文稿，在 Finder 或“文件”菜单中重新打开。
- 使用全局快捷键打开下拉终端，或在 Finder 中通过 **Open in Milix** 在当前文件夹中启动 Milix。
- 查找回滚历史、使用书签和高级粘贴，并从钥匙串插入密码。

## 构建与贡献

使用 Xcode 和 Swift 6。

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

生成的 DMG 位于 `dist/`。只需构建应用时，请运行 `./scripts/build_app.sh`。开发相关内容请参阅[文档索引](../README.md)。如需贡献翻译，请参阅[本地化指南](../localization.md)。

## 许可与贡献者

[ZullaX](https://github.com/ZullaX) 维护 macOS 版 Milix。Gerald Nunn 和其他贡献者创建了原始的 Linux 版 Tilix。Milix 采用 [MPL‑2.0](../../LICENSE) 许可。另见[贡献者名单](../../CREDITS.md)和[图标许可声明](../../Resources/AppIcon.LICENSE)。
