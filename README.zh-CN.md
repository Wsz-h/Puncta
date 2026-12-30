# Puncta

[English](README.md) · 简体中文

Puncta 是一款 macOS 访达右键菜单工具。你可以在访达里快速新建文件、用指定应用打开文件或目录，以及批量处理图片。菜单栏应用负责执行访达扩展发出的操作。

## 下载与安装

适用于运行 **macOS 13 或更新版本的 Apple 芯片 Mac**。从 [GitHub Releases](https://github.com/Wsz-h/Puncta/releases/latest) 下载 DMG。

1. 打开 DMG，将 Puncta 拖入「应用程序」。
2. 从「应用程序」打开 Puncta。应用使用临时签名，未经过 Apple 公证。如果 macOS 拦截首次启动，可在「系统设置 → 隐私与安全性」中选择「仍要打开」。
3. 在 Puncta 的「权限指引」里打开访达扩展设置，启用「Puncta Extension」。按需授予文件访问权限。

## 主要功能

- **右键菜单**：按文件类型显示可用工具，自由勾选、置顶和拖动排序。可将已安装的应用加入访达右键一级菜单。
- **文件模板**：新建 TXT、Markdown、代码和 Office 文件，编辑默认内容，或导入现有文件与文件夹作为模板。
- **文件整理**：复制路径、文件名和 Markdown 链接，复制或移动到常用目录，批量重命名前可预览结果。
- **图片批处理**：保存缩放、压缩、去元数据和水印预设。在访达中选中图片，右键选择「图片工具 → 图片批处理…」即可应用，结果另存，原图保留。
- **其他工具**：图片转 PDF、合并 PDF、识别中英文图片文字、预览纯文本、转换 UTF-8，以及导出 Markdown 或 CSV 文件清单。

## 界面截图

### 访达右键菜单

![访达中实际显示的右键菜单和「新建文件」子菜单](docs/screenshots/finder-context-menu.png)

### 右键菜单设置

![在设置中启用、置顶和拖动排序访达菜单功能](docs/screenshots/menu-settings.png)

### 文件模板

![编辑 Markdown 默认内容，以及导入文件和文件夹模板](docs/screenshots/file-templates.png)

### 图片批处理

![深色模式下配置图片缩放、压缩、元数据和水印预设](docs/screenshots/image-batch.png)

## 从源码构建

需要 macOS 13 或更新版本和 Xcode 命令行工具。构建脚本生成 Apple 芯片版（arm64），并使用临时签名。重新生成应用图标时需要 Python 3 和 Pillow。

```bash
./scripts/build.sh    # 构建应用
./scripts/check.sh    # 运行回归测试
./scripts/package.sh  # 打包 DMG 并生成校验文件
```

构建后的应用位于 `build/Puncta.app`，DMG 和 SHA-256 校验文件位于 `dist/`。运行 `./scripts/check.sh --ui` 可以使用独立的临时配置预览界面。

## 许可证与第三方致谢

Puncta 采用 MIT 许可，并在 [LICENSE](LICENSE) 中保留了上游版权和许可声明。

- 感谢 Liaowenbin 开发 [QuickRightMenu](https://github.com/weaiw/QuickRightMenu)。Puncta 基于该项目的上游提交 `c592416`。
- 感谢 [LINUX DO](https://linux.do) 社区提供的推广和交流平台。
