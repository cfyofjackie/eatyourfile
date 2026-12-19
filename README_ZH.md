<a id="readme-top"></a>

<div align="center">

<p>
  <a href="README.md">English</a> &nbsp;|&nbsp; <strong>简体中文</strong>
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

**临时文件，一口吞下。**

住在 Mac 桌面上的可爱文件暂存桌宠——把截图、视频或文件直接拖到她嘴边喂给她吃掉，悬停即可随时掏出来。

<p>
  <a href="#下载与上手"><strong>下载 macOS 版</strong></a> ·
  <a href="https://cfyofjackie.github.io/eatyourfile/"><strong>自动播放演示页</strong></a> ·
  <a href="#功能演示">功能演示</a> ·
  <a href="#从源码构建">从源码构建</a>
</p>

</div>

---

## 目录

<ol>
  <li><a href="#项目简介">项目简介</a></li>
  <li><a href="#下载与上手">下载与上手</a></li>
  <li><a href="#功能演示">功能演示</a></li>
  <li><a href="#待机动作">待机动作</a></li>
  <li><a href="#设置页面">设置页面</a></li>
  <li><a href="#隐私说明">隐私说明</a></li>
  <li><a href="#从源码构建">从源码构建</a></li>
  <li><a href="#开源协议与素材说明">开源协议与素材说明</a></li>
</ol>

## 项目简介

**EatYourFile** 是一个住在 Mac 桌面上的轻量文件暂存桌宠。不用再把临时截图、视频和文件堆满桌面或下载文件夹——随手拖到她嘴边，她就会张嘴吃掉，并自动按 **截图 / 视频 / 文件** 三桶分类保存在本机。

全程使用原生 **Swift**、**AppKit** 与 **SwiftUI** 编写，零第三方依赖，支持**纯黑白**与 **macOS 26 原生液态玻璃**双外观。

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 下载与上手

1. **[下载 EatYourFile-0.1.0-macOS.dmg](https://github.com/cfyofjackie/eatyourfile/releases/download/v0.1.0/EatYourFile-0.1.0-macOS.dmg)**，打开后将 **EatYourFile** 拖入「应用程序（Applications）」。
2. 从「应用程序」启动 **EatYourFile**。
3. 把截图、视频或任意文件拖到她嘴边即可暂存，鼠标悬停随时拖走或复制。

> [!NOTE]
> 当前版本尚未通过 Apple 公证。首次打开若被系统拦截，确认下载自本仓库后，前往「系统设置 → 隐私与安全性」点按「仍要打开」即可正常使用。[查看 Apple 官方说明](https://support.apple.com/zh-cn/102445)

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 功能演示

> 想看无边框自动循环播放的丝滑效果？打开 **[自动播放演示页](https://cfyofjackie.github.io/eatyourfile/)**。

### 1. 距离感应拖入投喂

把截图、视频或任意文件拖向桌宠，她会随着光标靠近慢慢张大嘴巴，松手后鼓着腮帮一口吃掉并微笑回落。

https://github.com/user-attachments/assets/40a6f311-2479-4325-a324-2b8f0f790a82

### 2. 悬停展开与三桶切换（`Screenshots/`、`Videos/`、`Files/`）

鼠标悬停即可展开卡片栈（支持**交错堆叠**与**扑克牌展开**）。空分类自动隐藏，存在多个分类时顶部显示滑动胶囊切换栏。

https://github.com/user-attachments/assets/7ab17033-9830-4bb5-a1f7-30e2988cb45e

### 3. 多选抽屉批量拖入

点击底栏**多选**展开抽屉，勾选多个项目即可一键批量拖出或复制到任意应用。

https://github.com/user-attachments/assets/b0534b92-8590-4d7f-a4c7-e21578ed7696

### 4. 右键收起到屏幕边缘

需要专注时右键即可收起到屏幕边缘，点一下边缘玻璃把手随时唤出。

https://github.com/user-attachments/assets/59deaae6-5c85-49a7-8698-f46aeab2d32d

### 5. 一键在访达查看

所有暂存的截图、视频与文件均以原始文件保存在本地 `~/Library/Application Support/EatYourScreenshot Prototype/`（`Screenshots/`、`Videos/`、`Files/`）下，点击**查看…**即可直接打开访达浏览管理。

https://github.com/user-attachments/assets/26f0e1a5-3b33-4489-b45c-5169252c1582

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 待机动作

空闲时每隔几秒自动播放 2K 笑脸微动与打盹动作，让桌面始终有陪伴感。

### 歪头甜笑

https://github.com/user-attachments/assets/80702f1e-7ff0-4f5c-a2a1-76ec9eec14ae

### 闭眼打盹点头

https://github.com/user-attachments/assets/f25560cd-4d05-42b5-a6b5-ab6881b3f16d

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 设置页面

支持自定义全局剪贴板快捷键（例如 <kbd>⌥</kbd> + <kbd>M</kbd>）、悬停展开延迟（磁吸刻度滚轮 / 原生下拉）、空闲待机动画开关与预览、卡片堆叠方式，并可在**纯黑白**与 **macOS 26 原生液态玻璃**之间实时切换。

<p align="center">
  <img src="docs/assets/shot-settings-glass.png" width="440" alt="设置窗口（液态玻璃）" />
</p>

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 隐私说明

所有数据都留在你的 Mac 上。EatYourFile 没有任何后端服务器——没有统计埋点、没有使用追踪、也不会上传到云端。你喂给她的每一张截图、视频和文件都只保存在本机 `~/Library/Application Support/EatYourScreenshot Prototype/` 目录中。

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 从源码构建

<details>
<summary>展开查看本地编译与运行命令</summary>

<br />

在装有 Xcode Command Line Tools（`swiftc`）的 Mac 上，于仓库根目录运行：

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

- 全程使用原生 Swift、AppKit 与 SwiftUI 编写，零第三方依赖。

</details>

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>

## 开源协议与素材说明

- **源码协议**：采用 [MIT License](LICENSE) 开源。
- **角色素材说明**：角色最初的参考三视图来源于网络公开分享（原作者信息暂未查到）；本仓库中实际使用的角色立绘与动画帧均基于该参考由 **ChatGPT 重新生成并细化升级**。如原作者有署名补充或下架需求，欢迎提交 Issue 联系处理。

<p align="right"><a href="#readme-top">回到顶部 ⬆️</a></p>
