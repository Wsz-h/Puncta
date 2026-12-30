# Puncta feature inventory

## Version

Puncta `0.1.0` is based on the QuickRightMenu `1.6.0` development source at upstream commit `c592416`. See [GitHub Releases](https://github.com/Wsz-h/Puncta/releases) for published builds.

## Available features

- Filter Finder menu actions by selection and file type, pin actions, and change ordering
- Save clipboard text as TXT or Markdown and clipboard images as PNG
- Open files and folders in VS Code, Cursor, a preferred app, a selected app, Terminal, iTerm2, or Warp
- Batch rename with prefix, suffix, find and replace, date, or numbering, with preview and conflict checks
- Resize images, compress to a target size, remove metadata, add text watermarks, and save processing presets
- Import file and folder templates, including Office documents, and create a project folder template
- Copy directory trees and export Markdown or CSV file inventories
- Combine images into PDFs, merge PDFs, and recognize Chinese or English text locally with Apple Vision
- Process batches in the background, cancel pending items, and inspect per-item results
- Undo the latest successful move or rename batch in the current app session, with retry records for conflicts
- Run native regression checks with `./scripts/check.sh`

## Behavior and limits

- The settings window includes menu, file template, open-with, image processing preset, and permission pages. Existing settings are preserved when defaults are merged. Reset Menu changes menu preferences only.
- Pinned actions appear at the top. Other actions remain grouped, and ordering affects actions within their groups. Mixed selections hide tools that cannot handle every selected item.
- Image, PDF, text exports, and template creation keep originals and choose an unused output name. Resize and metadata-removal shortcuts save PNG files. Target-size compression saves JPEG. Animated or multipage images use their first frame.
- A target of 1 MB means 1,000,000 bytes. JPEG compression may lower quality and dimensions to reach the target. If it cannot be met, the operation reports failure and does not save an oversized result. JPEG uses a white background for transparent pixels.
- Image processing presets always produce a new image, in the chosen directory or an `已处理` folder beside each original. Watermarks are placed at the bottom. WebP writing depends on the macOS ImageIO encoder.
- Imported templates are copied into managed storage. Removing a template sends its managed copy to Trash while leaving the source unchanged. The built-in project template creates `文档`, `素材`, `输出`, and `README.md`.
- PDFs are merged in natural filename order. Encrypted, empty, or unreadable PDFs fail without altering inputs. OCR runs locally through Apple Vision.
- Inventories include hidden entries and do not traverse symbolic links or package contents. CSV fields are quoted, and formula-like leading text is escaped for spreadsheet safety.
- Cancellation stops later items. An in-progress copy or OCR request finishes first. Successful earlier items remain. PDF creation and inventory export are single output jobs.
- Undo covers the most recent successful move or rename batch in the current app session. It refuses changed or replaced files and occupied original paths. It is not a persistent undo history.
- External `puncta://` requests require confirmation. Normal Finder command-file actions do not.

## Later candidates

- AI-assisted naming and content summaries after concrete use cases are defined
- Operation history persisted across app restarts
- Text case and line-ending conversion
- Login item status detection and repair
