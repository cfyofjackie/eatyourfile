# EatYourFile 开发交接

## 当前基线

- **仓库与分支**：`main`（首个公开版本 `v0.1.0`，已推送至 `https://github.com/cfyofjackie/eatyourfile`）
- **应用形态**：原生 Swift + AppKit + SwiftUI 桌面宠物暂存工具，零第三方依赖，支持 **Apple Silicon (`arm64`)**
- **系统要求**：**macOS 14.0+**（二进制 `minos` 与 `Info.plist` 的 `LSMinimumSystemVersion` 均为 `14.0`）；**液态玻璃（Liquid Glass）** 通过 `#available(macOS 26.0, *)` 守卫在 macOS 26+ 启用，旧系统回退为纯黑白 / 常规材质
- **本地数据目录**：`~/Library/Application Support/EatYourScreenshot Prototype/`（`Screenshots/`、`Videos/`、`Files/` 三桶平级存储；当前沿用原型 Bundle ID `local.eatyourscreenshot.prototype` 以兼容既有偏好和数据）

## 目录与模块说明

| 路径 | 职责 |
| --- | --- |
| `Prototype/main.swift` | 应用入口、桌宠窗口、投喂动画、右键菜单、贴边收起、更新气泡面板、60Hz 轮询与全局鼠标监听回退 |
| `Prototype/AppUpdater.swift` | GitHub Releases 自动检查更新、状态机、后台下载 `.zip`、`/usr/bin/ditto` 解压校验、脱离父进程脚本「重启以更新」与 `--simulate-update` 模拟模式 |
| `Prototype/ScreenshotStack.swift` | 悬停展开卡片栈、三桶滑动胶囊切换、单卡/批量拖拽 |
| `Prototype/ScreenshotSelection.swift` | 多选抽屉、`ScreenshotBatchHandle` 批量拖拽把手与缩略图选择 |
| `Prototype/PetSettings.swift` / `PetSettingsView.swift` | SwiftUI 设置窗口、磁吸刻度滚轮 / 原生下拉选择器、双外观切换 |
| `Prototype/PetPreferences.swift` / `GlobalPasteShortcut.swift` | 偏好持久化与全局剪贴板快捷键（Carbon 注册） |
| `Prototype/ScreenshotLibrary.swift` / `ScreenshotCollection.swift` | 三桶扫描、旧 UUID 截图迁移、废纸篓与撤销恢复（含符号链接与目录边界校验） |
| `Prototype/ScreenshotImport.swift` / `ScreenshotClipboard.swift` / `ScreenshotThumbnail.swift` | 拖入/FilePromise 导入、剪贴板读取、图片与视频首帧异步缩略图 |
| `Prototype/IdlePlayback.swift` / `PetWindowPlacement.swift` / `StoredItem.swift` | 12fps 待机动画权重调度、窗口位置、三桶数据模型 |
| `Prototype/EatYourFile.app/Contents/Info.plist` | 应用元信息与版本号（`0.1.2`） |
| `Prototype/EatYourFile.app/Contents/Resources/` | 角色立绘与 2K 透明精灵图帧 |
| `docs/index.html` + `docs/videos/` | GitHub Pages 自动播放演示页（7 段 H.264 MP4，合计 2.9 MB） |
| `docs/assets/` | `shot-settings-glass.png` 与 `social-preview.png`（`1280×640`） |

## 构建与签名命令

在仓库根目录执行（需安装 Xcode Command Line Tools）：

```bash
mkdir -p Prototype/EatYourFile.app/Contents/MacOS

swiftc -target arm64-apple-macosx14.0 -O -warnings-as-errors \
  Prototype/main.swift Prototype/AppUpdater.swift Prototype/ScreenshotStack.swift \
  Prototype/ScreenshotSelection.swift Prototype/PetSettings.swift \
  Prototype/PetSettingsView.swift Prototype/PetWindowPlacement.swift \
  Prototype/IdlePlayback.swift Prototype/ScreenshotLibrary.swift \
  Prototype/ScreenshotCollection.swift Prototype/ScreenshotClipboard.swift \
  Prototype/ScreenshotImport.swift Prototype/ScreenshotThumbnail.swift \
  Prototype/PetPreferences.swift Prototype/GlobalPasteShortcut.swift \
  Prototype/StoredItem.swift \
  -o Prototype/EatYourFile.app/Contents/MacOS/EatYourFile

codesign --force --deep --sign - Prototype/EatYourFile.app
codesign --verify --deep --strict Prototype/EatYourFile.app
```

## 近期已完成（v0.1.0）

- **功能完整**：距离感应拖入投喂、图片/视频/文件三桶自动分流、交错/扑克牌展开卡片栈、多选抽屉批量拖出与复制、右键贴边自适应左右收起、2K 笑脸待机微动、纯黑白与 macOS 26 液态玻璃双外观。
- **审计修复**：补齐库根/分类目录/导入/废纸篓/撤销恢复的路径边界与符号链接校验；为视频首帧预览回调增加请求代次与窗口/收起状态核对；显式停止 60Hz 定时器；全局鼠标监听注册失败时记日志并回退至轮询。
- **公开门面**：中英双语 `README.md` / `README_ZH.md`（原生 H.264 MP4 演示）、MIT `LICENSE`、角色素材说明、纯黄背景 `social-preview.png`、GitHub Pages 演示页与 `v0.1.0` 拖动安装 DMG。

## 协作与防误提交约定

- 实验录屏、未裁切原图、临时试片、本地笔记与 `.dmg` 产物统一放入被 `.gitignore` 忽略的 `References/` 或 `dist/`，不要提交进 Git。
- 每次提交前检查 `git status` 与 `git diff --cached --stat`，确保不含本机绝对路径、密钥或大体积原视频。
- 后续待办：
  1. 制作正式 App 图标（`.icns`）并决定是否更换正式 Bundle ID（更换时需做好旧偏好迁移）。
  2. 如需消除 Gatekeeper 提示，接入 Apple Developer ID 签名与公证。
  3. 仓库切换为 Public 后，在 GitHub `Settings → Pages` 开启 `main` / `/docs` 自动播放演示页。
  4. 大文件拖入/扫描移出主线程、多选抽屉冷滚动异步缩略图回填、静止/贴边时降低轮询频率。
