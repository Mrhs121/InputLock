<p align="center">
  <img src="Assets/AppIcon-1024.png" width="128" height="128" alt="InputLock Icon" />
</p>

<h1 align="center">InputLock（输入法锁定）</h1>

<p align="center">
  轻量级 macOS 菜单栏工具，用来固定你的默认输入法，防止系统或应用意外切换输入法。
</p>

## 界面预览

<p align="center">
  <img src="Assets/screenshot.jpg" width="360" alt="InputLock 界面截图" />
</p>

## 功能特性

- **菜单栏常驻**：使用 SwiftUI + AppKit 构建，以 `LSUIElement` 模式运行，不占用 Dock 空间。
- **默认输入法锁定**：监听系统输入法变更（`kTISNotifySelectedKeyboardInputSourceChanged`），在开启锁定时自动切回你选择的默认输入法。
- **多场景自动恢复**：在切换前台应用或系统从睡眠唤醒时自动检查并恢复默认输入法。
- **密码框安全避让**：检测到安全键盘输入（`IsSecureEventInputEnabled`）时自动跳过强制切换，避免干扰密码输入。
- **一键切换与刷新**：支持随时刷新可用输入法列表、一键切换回默认输入法。
- **搜狗增强（可选）**：点击「搜狗」条目右侧的齿轮按钮，可开启「轻按 Shift 切换大小写」（采用软件大写，不触发 `Caps Lock` 硬件状态，因此不会误触搜狗的 `Caps Lock` 中英文切换；支持菜单栏 `⇪` 图标与悬浮提示，`Shift + 字母` 反向输出，不影响密码框输入）。
- **开机自启**：基于 `ServiceManagement`（`SMAppService.mainApp`）支持登录时自动启动。
- **零外部依赖**：仅依赖 macOS 原生框架（AppKit / SwiftUI / Carbon / ServiceManagement / ApplicationServices）。

## 系统要求

- macOS 13.0 或更高版本
- Apple Silicon（`arm64`；如需 Intel 架构可修改 `build.sh` 中的 `-target` 参数）
- Xcode Command Line Tools（包含 `swiftc`、`sips`、`iconutil`）

## 安装

### 方式一：下载 Release 安装包（推荐）

前往 [Releases](https://github.com/Mrhs121/InputLock/releases) 下载最新的 `InputLock-v*-arm64.dmg`，打开后将 `InputLock.app` 拖入「应用程序」目录即可。

> 由于应用使用本地 ad-hoc 签名（未经 Apple 公证），首次打开若被系统拦截，可在终端执行：
>
> ```bash
> xattr -cr /Applications/InputLock.app
> ```
>
> 或者在「系统设置 → 隐私与安全性」中点击「仍要打开」。

### 方式二：从源码构建

```bash
git clone git@github.com:Mrhs121/InputLock.git
cd InputLock
./build.sh
```

构建完成后会在当前目录生成 `InputLock.app`。安装到「应用程序」目录：

```bash
rm -rf /Applications/InputLock.app
ditto InputLock.app /Applications/InputLock.app
open /Applications/InputLock.app
```

> 提示：如果覆盖安装后 Finder 仍显示旧图标，可执行以下命令刷新 LaunchServices 缓存：
>
> ```bash
> /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/InputLock.app
> touch /Applications/InputLock.app
> ```

## 自动发布

仓库已配置 GitHub Actions（[`.github/workflows/release.yml`](.github/workflows/release.yml)），推送以 `v` 开头的标签即可自动在 `macos-15` Runner 上编译、打包 `.dmg` 与 `SHA-256` 校验文件并发布到 GitHub Releases：

```bash
git tag v1.0.0
git push origin v1.0.0
```

也支持在 GitHub Actions 页面手动触发 `workflow_dispatch` 获取构建产物。

## 目录结构

```text
InputLock/
├── .github/workflows/
│   └── release.yml              # GitHub Actions 自动构建与发布 DMG
├── Sources/
│   ├── main.swift                   # 应用入口（accessory 模式）
│   ├── AppDelegate.swift            # 菜单栏图标与 Popover 管理
│   ├── InputSourceManager.swift     # 输入法枚举、监听、自动恢复与开机自启
│   ├── ShiftCapsLockManager.swift   # 可选：搜狗下轻按 Shift 切换软件大写（CGEventTap + 悬浮提示）
│   └── PopoverView.swift            # SwiftUI 菜单栏弹窗界面
├── Assets/
│   ├── AppIcon-1024.png         # 应用图标源图
│   ├── AppIcon.icns             # macOS 打包图标
│   └── screenshot.jpg           # 应用界面截图
├── Info.plist                   # App Bundle 配置
├── build.sh                     # 编译、生成图标、打包与本地签名脚本
└── generate_icon.swift          # 程序化生成 AppIcon-1024.png 的脚本
```

## 许可证

本项目采用 [MIT License](LICENSE) 开源。
