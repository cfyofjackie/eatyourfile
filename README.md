<a id="readme-top"></a>

<div align="center">

<p>
  <strong>English</strong> &nbsp;|&nbsp; <a href="README_ZH.md">简体中文</a>
</p>

# EatYourFile

<p>
  <a href="https://github.com/cfyofjackie/eatyourfile/releases/latest">
    <img src="https://img.shields.io/github/v/release/cfyofjackie/eatyourfile?style=for-the-badge&color=F5C842&labelColor=1C1C1E" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-1C1C1E?style=for-the-badge" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-FA7343?style=for-the-badge&logo=swift&logoColor=white" alt="Swift" />
</p>

**Every temporary file, one gulp away.**

A lively macOS desktop companion that eats your screenshots, videos, and files for quick temporary storage — hover whenever you need them back.

<p>
  <a href="#download--quick-start"><strong>Download for macOS</strong></a> ·
  <a href="https://cfyofjackie.github.io/eatyourfile/"><strong>Live Autoplay Demo</strong></a> ·
  <a href="#demos">Demos</a> ·
  <a href="#build-from-source">Build from Source</a>
</p>

</div>

---

## Table of Contents

<ol>
  <li><a href="#about-the-project">About The Project</a></li>
  <li><a href="#download--quick-start">Download &amp; Quick Start</a></li>
  <li><a href="#demos">Demos</a></li>
  <li><a href="#idle-animations">Idle Animations</a></li>
  <li><a href="#settings">Settings</a></li>
  <li><a href="#privacy">Privacy</a></li>
  <li><a href="#build-from-source">Build from Source</a></li>
  <li><a href="#license--assets">License &amp; Assets</a></li>
</ol>

## About The Project

**EatYourFile** lives right on your desktop and acts as a playful temporary shelf for macOS. Instead of cluttering your Desktop or Downloads folder, just drag screenshots, videos, or files toward her — she opens wide to gulp them down and keeps them organized locally in three buckets (**Screenshots**, **Videos**, and **Files**).

Built natively with **Swift**, **AppKit**, and **SwiftUI** with zero third-party dependencies, supporting **Monochrome** and native **macOS 26 Liquid Glass** appearances.

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## Download & Quick Start

1. **[Download EatYourFile-0.1.0-macOS.dmg](https://github.com/cfyofjackie/eatyourfile/releases/download/v0.1.0/EatYourFile-0.1.0-macOS.dmg)** and drag **EatYourFile** into your `Applications` folder.
2. Launch **EatYourFile** from Applications.
3. Drag any screenshot, video, or file toward her to store it, and hover whenever you need to drag it back out or copy it.

> [!NOTE]
> This release is not yet notarized by Apple. If macOS blocks the first launch, verify it was downloaded from this repository, then go to **System Settings → Privacy & Security** and click **Open Anyway**. [Apple Support Guide](https://support.apple.com/en-us/102445)

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## Demos

> Prefer smooth borderless autoplay? Open the **[Live Autoplay Demo Page](https://cfyofjackie.github.io/eatyourfile/)**.

### 1. Drag-to-feed with distance-reactive mouth

Drag screenshots, videos, or any file toward her. Her mouth opens smoothly as your cursor gets closer, then she gulps everything down with puffy cheeks and a smile.

https://github.com/user-attachments/assets/40a6f311-2479-4325-a324-2b8f0f790a82

### 2. Hover stack & 3-bucket switching (`Screenshots/`, `Videos/`, `Files/`)

Hover over the pet to fan out recent items in **Staggered** or **Poker Fan** layout. Empty buckets stay hidden until needed, with a sliding pill switcher between active buckets.

https://github.com/user-attachments/assets/7ab17033-9830-4bb5-a1f7-30e2988cb45e

### 3. Multi-select drawer & batch drag

Click **Multi-select** to expand the drawer, check multiple items, and drag or copy them all straight into any app.

https://github.com/user-attachments/assets/b0534b92-8590-4d7f-a4c7-e21578ed7696

### 4. Right-click tuck to screen edge

When you need full focus, right-click to tuck her neatly onto the screen edge — click the glass handle anytime to summon her back.

https://github.com/user-attachments/assets/59deaae6-5c85-49a7-8698-f46aeab2d32d

### 5. Open directly in Finder

Every screenshot, video, and file is stored untouched as a plain local file under `~/Library/Application Support/EatYourScreenshot Prototype/` (`Screenshots/`, `Videos/`, `Files/`). Click **Reveal…** to browse everything in Finder.

https://github.com/user-attachments/assets/26f0e1a5-3b33-4489-b45c-5169252c1582

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## Idle Animations

Every few seconds while idle, she plays subtle 2K smiling micro-animations so your desktop always feels alive.

### Head-tilt smile

https://github.com/user-attachments/assets/80702f1e-7ff0-4f5c-a2a1-76ec9eec14ae

### Sleepy nod

https://github.com/user-attachments/assets/f25560cd-4d05-42b5-a6b5-ab6881b3f16d

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## Settings

Customize your global clipboard shortcut (for example <kbd>⌥</kbd> + <kbd>M</kbd>), hover delay (magnetic ruler wheel or native menu), idle animations, stack layout, and switch seamlessly between **Monochrome** and native **macOS 26 Liquid Glass**.

<p align="center">
  <img src="docs/assets/shot-settings-glass.png" width="440" alt="Settings window — Liquid Glass" />
</p>

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## Privacy

Nothing leaves your Mac. EatYourFile has no servers to send anything to — no analytics, no usage tracking, and no cloud uploads. Every screenshot, video, and file you feed her stays locally in `~/Library/Application Support/EatYourScreenshot Prototype/`.

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## Build from Source

<details>
<summary>Show build commands and local run instructions</summary>

<br />

On a Mac with Xcode Command Line Tools (`swiftc`) installed, run from the repository root:

```bash
mkdir -p Prototype/EatYourFile.app/Contents/MacOS

swiftc -target arm64-apple-macosx14.0 -O -warnings-as-errors \
  Prototype/main.swift Prototype/ScreenshotStack.swift \
  Prototype/ScreenshotSelection.swift Prototype/PetSettings.swift \
  Prototype/PetSettingsView.swift Prototype/PetWindowPlacement.swift \
  Prototype/IdlePlayback.swift Prototype/ScreenshotLibrary.swift \
  Prototype/ScreenshotCollection.swift Prototype/ScreenshotClipboard.swift \
  Prototype/ScreenshotImport.swift Prototype/ScreenshotThumbnail.swift \
  Prototype/PetPreferences.swift Prototype/GlobalPasteShortcut.swift \
  Prototype/StoredItem.swift \
  -o Prototype/EatYourFile.app/Contents/MacOS/EatYourFile

codesign --force --deep --sign - Prototype/EatYourFile.app
open Prototype/EatYourFile.app
```

- Built with native Swift, AppKit, and SwiftUI — zero third-party dependencies.

</details>

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>

## License & Assets

- **Source code**: licensed under the [MIT License](LICENSE).
- **Character assets**: The character design was originally inspired by a public reference sheet found online (original creator unknown). The artwork and animations bundled in this repository were regenerated and refined using ChatGPT based on that reference. If you are the original artist and have any attribution or removal request, please open an issue.

<p align="right"><a href="#readme-top">Back to top ⬆️</a></p>
