# LumaView

<p align="center"><img src="docs/promotion/lumaview-overview-zh.webp" width="790" alt="LumaView — 轻松看图 打开文件夹即浏览 浏览图片、查看 EXIF，也能阅读 PDF。"></p>

**一款轻巧、便捷的 Mac 原生看图软件。**

打开图片或文件夹，用方向键翻图，常用操作顺手就能找到。

**下载 LumaView 2.0.1** — [Apple Silicon 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-AppleSilicon-Notarized.dmg) · [Intel 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-Intel-Notarized.dmg) · [官网](https://ixiehao.github.io/LumaView/zh/) · [English](README.md) · [日本語](docs/i18n/README.ja.md) · [变更记录](docs/CHANGELOG.md)

macOS 12+ · Apple Silicon / Intel 独立安装包 · 每个约 2 MB

苹果菜单 → **关于本机**：M 系列芯片选 Apple Silicon，Intel 处理器选 Intel。

## LumaView 与 LumaxView

LumaView 源于光影与视觉的结合。Luma 代表影像中的亮度，寓意光线与影像，View 代表观看与欣赏。LumaxView 延续这一理念，加入象征探索、扩展与无限可能的 X。LumaView 是原有的开源品牌，在 GitHub 提供下载；LumaxView 是面向 Mac App Store 的品牌。两者共享同一套核心源码，致力于为每一位 Mac 用户提供轻巧、流畅、优雅的图像浏览体验。

*让光影呈现更多可能。*

[了解 LumaxView 品牌](https://github.com/ixiehao/LumaxView)

## 软件实机截图

| 打开文件 | 浏览文件夹 |
| --- | --- |
| ![LumaView 中文欢迎界面，提供打开文件或文件夹的按钮](website/assets/lumaview-welcome-zh.webp) | ![LumaView 图片浏览界面，显示文件夹位置和前后浏览操作](website/assets/lumaview-browse.webp) |

## 功能

- **浏览文件夹** — 从访达打开、选择文件或文件夹，也可直接拖入，用 `←` / `→` 查看上一张、下一张。
- **查看细节** — 适合窗口、缩放、平移、旋转、打印，以及查看内嵌 EXIF 信息。
- **播放与阅读** — 播放 GIF 和动态 WebP；用 `↑` / `↓` 翻阅 PDF，保留阅读进度。
- **多图对比** — 每张图片独立成窗，各自保留缩放与浏览位置。
- **原生体验** — SwiftUI 界面、七种语言、浅色 / 深色 / 跟随系统，并可设置默认打开格式。

## 支持的格式

- **图片：** JPEG（`.jpg`、`.jpeg`）、PNG、HEIC / HEIF、GIF、WebP、TIFF（`.tif`、`.tiff`）、BMP、ICO、ICNS、JPEG 2000（`.jp2`、`.j2k`）；支持播放 GIF 和动态 WebP。
- **相机 RAW：** `.raw`、DNG、CR2、NEF、ARW、ORF、RW2 等 macOS 支持的格式。
- **文档：** 多页 PDF；Sketch（`.sketch`）文档内嵌预览。
- **取决于系统：** AVIF、JPEG XL（`.jxl`）以及 macOS 识别的其他图片格式。

能否解码取决于 macOS 版本、系统解码能力和文件本身；识别扩展名不代表所有文件都能打开。Sketch 显示的是预览，不能编辑图层。

## 安装

1. 下载对应的 [Apple Silicon 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-AppleSilicon-Notarized.dmg)或 [Intel 版](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-Intel-Notarized.dmg) DMG。
2. 打开它，将 **LumaView.app** 拖进“应用程序”。
3. 从“应用程序”打开 LumaView；也可在访达中右键图片，选择“打开方式” → **LumaView**。

可在「帮助 → 检查更新…」手动查询。发现新版后，「查看新版本」会打开发布页并保留现有窗口。覆盖安装前请按 `⌘Q` 退出，也可在更新对话框中选择「前往下载并退出」。

### 签名与首次启动

LumaView 2.0.1 的 Apple Silicon 和 Intel 安装包均采用 Developer ID 签名并通过 Apple 公证。macOS 若询问是否打开从互联网下载的应用，选择 **“打开”** 即可。

若 macOS 提示无法验证开发者或应用已损坏，请从 [GitHub Releases](https://github.com/ixiehao/LumaView/releases/latest) 重新下载当前安装包，或[反馈问题](https://github.com/ixiehao/LumaView/issues)。参见 [Apple 的 App 打开说明](https://support.apple.com/zh-cn/102445)。早期 ad-hoc 签名版本的安装方法见 [1.3.13 安装指南](https://github.com/ixiehao/LumaView/blob/v1.3.13/README.zh-CN.md#首次打开被系统拦截时)。

### 设为默认看图软件

在访达中选中一张图片 → 按 `⌘I` → 在“打开方式”中选择 **LumaView** → 点按“全部更改…”。

DMG 只是安装包。删除它不会删除 LumaView 或任何图片；如需卸载，只需退出应用，再将“应用程序”中的 `LumaView.app` 移入废纸篓。

## 快捷键

| 操作 | 快捷键 |
| --- | --- |
| 退出 LumaView | `⌘ Q` |
| 关闭当前窗口 | `⌘ W` |
| 设置 | `⌘ ,` |
| 打开文件或文件夹 | `⌘ O` |
| 在新窗口中打开文件 | `⌘ ⇧ O` |
| PDF 上一页 / 下一页 | `↑` / `↓` 或 `Page Up` / `Page Down` |
| 显示图片信息 | `⌘ I` |
| 始终显示文件信息 | `⌃ ⌘ I` |
| 切换全屏 | `⌃ ⌘ F` |
| 上一张 / 下一张 | `←` / `→` |
| 放大 / 缩小 | `⌘ +`（或 `⌘ =`）/ `⌘ -` |
| 适合窗口 | `⌘ 0` |
| 向左 / 向右旋转 | `⌘ [` / `⌘ ]` |
| 在访达中显示 | `⌘ ⇧ R` |
| 打印当前图片 | `⌘ P` |
| 将当前文件移到废纸篓 | `Delete`（首次使用会提示） |

多页 PDF 可点击页码，或选择「浏览 → 跳转到页面…」。

## 从源码构建

构建环境请参考[开发说明](docs/DEVELOPMENT.md)中的 macOS / Xcode 工具链。编译后的应用支持 macOS 12 及以上，以及 Apple Silicon 和 Intel Mac。

```sh
open LumaView.xcodeproj
# 选择 LumaView scheme，再按 ⌘R。
```

提交 Pull Request 前请运行：

```sh
./Scripts/validate-project.sh
```

发版打包、人工验收和性能基线分别见[发布说明](docs/RELEASE.md)、[QA 说明](docs/QA.md)和[性能基线](docs/PERFORMANCE_BASELINE.md)。

## 反馈与贡献

遇到问题或有功能想法？请使用结构化的[问题反馈](https://github.com/ixiehao/LumaView/issues/new?template=bug_report.yml)或[功能建议](https://github.com/ixiehao/LumaView/issues/new?template=feature_request.yml)。开发协作请阅读[贡献说明](docs/CONTRIBUTING.md)；本地数据行为见[隐私说明](docs/PRIVACY.md)，安全问题请参考[安全说明](docs/SECURITY.md)。

LumaView 使用 [MIT License](LICENSE)。Tabler 图标归属见 [THIRD-PARTY-NOTICES.md](docs/THIRD-PARTY-NOTICES.md)。

## 开发与维护文档

[文档索引](docs/README.md) · [开发与验证](docs/DEVELOPMENT.md) · [官网维护](docs/WEBSITE.md)。

官网源码统一位于 `website/`，`docs/` 用于开发与维护文档。
