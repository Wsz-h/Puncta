# Puncta

English · [简体中文](README.zh-CN.md)

**Curated actions, right where you need them.**

Puncta is a macOS Finder right-click utility for file creation, paths, file operations, image and PDF tools, text utilities, and developer shortcuts. A small menu bar app handles actions requested by a Finder Sync extension.

> Puncta is based on [QuickRightMenu](https://github.com/weaiw/QuickRightMenu) by Liaowenbin. This codebase started from upstream commit `c592416`, which contains QuickRightMenu's unreleased 1.6.0 development version. Puncta is an independent derivative project. The upstream MIT license and copyright notice are preserved in [`LICENSE`](LICENSE).

## Download and install

Download the DMG for **Apple Silicon Macs running macOS 13 or later** from [GitHub Releases](https://github.com/Wsz-h/Puncta/releases/latest).

1. Open the DMG and drag Puncta to Applications.
2. Open Puncta from Applications. The app uses an ad-hoc signature and is distributed without Apple notarization. If macOS blocks the first launch, open System Settings → Privacy & Security and choose **Open Anyway** for Puncta.
3. In Puncta’s permission guide, open the Finder extension settings and enable **Puncta Extension**. Grant file access as needed for the Finder actions you use.

## Features

- Context-aware Finder menus with configurable actions, pins, and drag-to-reorder settings
- Create common text, code, and Office files, or save clipboard text and images
- Import file and folder templates, including a project-folder template
- Copy paths, names, parent directories, file URLs, and Markdown links
- Copy or move selected items to system folders, favorites, or a chosen destination
- Add installed apps to Finder’s top-level context menu from Puncta’s menu settings
- Batch rename with preview and conflict checks, plus guarded undo for the latest move or rename batch in the current app session
- Convert, resize, compress, or watermark images and save reusable processing presets
- Combine images into a PDF, merge PDFs, and recognize Chinese or English image text locally with Apple Vision
- Copy directory trees or export Markdown and CSV inventories
- Inspect text, convert to UTF-8, and preview plain text
- Run batch operations in the background with cancellation and per-item results

See [`FEATURES.md`](FEATURES.md) for the current development feature inventory and behavior details.

## Screenshots

### Finder context menu

![Actual Finder context menu beside its expanded New File submenu](docs/screenshots/finder-context-menu.png)

### Finder menu settings

![Enable, pin, and drag to reorder Finder context menu actions](docs/screenshots/menu-settings.png)

### File templates

![Edit the default Markdown template and import file or folder templates](docs/screenshots/file-templates.png)

### Batch image processing

![Configure resizing, compression, metadata removal, and watermark presets in dark mode](docs/screenshots/image-batch.png)

## Build

Requirements are macOS 13 or later, Xcode Command Line Tools, and Python 3 with Pillow if you need to regenerate the app icon. The current build script targets Apple Silicon (`arm64`) and signs the app locally with an ad-hoc signature.

```bash
./scripts/build.sh
```

The app bundle is generated at `build/Puncta.app`.

Run `./scripts/package.sh` to build the DMG and its SHA-256 checksum in `dist/`.

## Checks

```bash
./scripts/check.sh
```

The native assertion-based check uses temporary fixtures and a separate pasteboard. It covers menu filtering and ordering, command routing, settings persistence, clipboard export, rename and undo conflicts, templates, image output and metadata, PDF page counts, Chinese and English OCR, inventories, batch results, and cancellation. It does not install or enable the Finder extension.

To inspect the settings UI with isolated temporary settings:

```bash
./scripts/check.sh --ui
```

## Install a local development build

Build the app, copy it to a stable location, and register the Finder Sync extension:

```bash
cp -R build/Puncta.app /Applications/Puncta.app
pluginkit -a "/Applications/Puncta.app/Contents/PlugIns/Puncta Extension.appex"
pluginkit -e use -i com.puncta.macos.extension
open /Applications/Puncta.app
killall Finder
```

If the Finder menu does not appear, inspect the registered Finder Sync extensions with:

```bash
pluginkit -m -p com.apple.FinderSync -v
```

On first launch, Puncta shows a permission guide. Complete the Finder extension and file-access steps shown there, then restart Finder.

## Architecture

Finder Sync extensions are sandboxed and unreliable for directly launching arbitrary workflows from menu actions. Puncta uses a command-file bridge:

1. The Finder Sync extension writes a `.cmd` file into its app container.
2. The menu bar app polls the command directory.
3. The app validates the command and performs file operations in background batches.

[`Sources/Shared/QRFeatures.h`](Sources/Shared/QRFeatures.h) defines menu actions and context rules shared by the settings UI and Finder extension. [`Sources/App/QRFileOperations.m`](Sources/App/QRFileOperations.m) contains file, image, PDF, and OCR operations. Paths in new commands use a JSON array so filenames containing newlines survive the bridge.

Puncta uses its own bundle identifiers, URL scheme, settings path, and command directory. The Software Update page checks this project’s GitHub releases and links to the latest installer.

## License and third-party acknowledgments

Puncta is distributed under the MIT License. The original QuickRightMenu copyright and license notice are retained in [`LICENSE`](LICENSE).

- Thanks to Liaowenbin for developing [QuickRightMenu](https://github.com/weaiw/QuickRightMenu), the upstream project.
- Thanks to the [LINUX DO](https://linux.do) community for providing a platform for promotion and discussion.
