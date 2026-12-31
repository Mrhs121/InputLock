<p align="center">
  <img src="Assets/AppIcon-1024.png" width="128" height="128" alt="InputLock Icon" />
</p>

<h1 align="center">InputLock（输入法锁定）</h1>

<p align="center">
  轻量级 macOS 菜单栏工具，用来固定你的默认输入法，防止系统或应用意外切换输入法。
</p>

## 功能特性

- **菜单栏常驻**：使用 SwiftUI + AppKit 构建，以 `LSUIElement` 模式运行，不占用 Dock 空间。
- **默认输入法锁定**：监听系统输入法变更（`kTISNotifySelectedKeyboardInputSourceChanged`），在开启锁定时自动切回你选择的默认输入法。
- **多场景自动恢复**：在切换前台应用或系统从睡眠唤醒时自动检查并恢复默认输入法。
- **密码框安全避让**：检测到安全键盘输入（`IsSecureEventInputEnabled`）时自动跳过强制切换，避免干扰密码输入。
- **一键切换与刷新**：支持随时刷新可用输入法列表、一键切换回默认输入法。
- **开机自启**：基于 `ServiceManagement`（`SMAppService.mainApp`）支持登录时自动启动。
- **零外部依赖**：仅依赖 macOS 原生框架（AppKit / SwiftUI / Carbon / ServiceManagement）。

## 系统要求

- macOS 13.0 或更高版本
- Apple Silicon（`arm64`；如需 Intel 架构可修改 `build.sh` 中的 `-target` 参数）
- Xcode Command Line Tools（包含 `swiftc`、`sips`、`iconutil`）

## 构建与安装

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

## 目录结构

```text
InputLock/
├── Sources/
│   ├── main.swift               # 应用入口（accessory 模式）
│   ├── AppDelegate.swift        # 菜单栏图标与 Popover 管理
│   ├── InputSourceManager.swift # 输入法枚举、监听、自动恢复与开机自启
│   └── PopoverView.swift        # SwiftUI 菜单栏弹窗界面
├── Assets/
│   ├── AppIcon-1024.png         # 应用图标源图
│   └── AppIcon.icns             # macOS 打包图标
├── Info.plist                   # App Bundle 配置
├── build.sh                     # 编译、生成图标、打包与本地签名脚本
└── generate_icon.swift          # 程序化生成 AppIcon-1024.png 的脚本
```

## 许可证

本项目采用 [MIT License](LICENSE) 开源。
