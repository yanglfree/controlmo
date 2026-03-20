# ControlMo 🖥️

<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="ControlMo Icon">
</p>

<p align="center">
  <strong>macOS 外接显示器一键关屏工具</strong><br>
  为 Apple Silicon Mac 合盖模式打造
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS_13%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/chip-Apple_Silicon-orange" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License">
  <img src="https://img.shields.io/badge/swift-5.9-F05138" alt="Swift 5.9">
</p>

---

MacBook 合盖使用外接显示器时，频繁按显示器物理按键关屏很麻烦。ControlMo 驻留在菜单栏，一键关屏/开屏，支持全局快捷键。

## ✨ 功能

| 功能 | 描述 |
|------|------|
| 🖥️ 菜单栏控制 | 点击图标即可关屏/开屏 |
| ⌨️ 全局快捷键 | `⌃⌥D` (Control+Option+D) 随时切换 |
| ⚡ 快速模式 | 黑屏覆盖，瞬间开关，零延迟 |
| 🌙 深度模式 | 显示器真正休眠 (DPMS)，唤醒需 3~5 秒 |
| 🔒 合盖安全 | 自动阻止 Mac 进入睡眠 |
| 🖱️ 快速恢复 | 点击鼠标 / 按任意键 / 快捷键退出黑屏 |

## 安装

### 下载 DMG

从 [Releases](https://github.com/yourusername/controlmo/releases) 下载最新版本的 DMG 文件，打开后拖动 ControlMo 到 Applications 文件夹。

### 从源码编译

```bash
git clone https://github.com/yanglfree/controlmo.git
cd controlmo
swift build -c release
swift run ControlMo
```

### 打包 DMG

```bash
bash scripts/build-dmg.sh
# 输出: dist/ControlMo-v1.0.0.dmg
```

## 使用方式

1. 启动 ControlMo，菜单栏出现显示器图标
2. 点击图标 → 选择 **关闭显示器** 或按 `⌃⌥D`
3. 屏幕变黑 → 点击鼠标 / 按任意键 / 再按 `⌃⌥D` 恢复
4. 底部可切换 ⚡快速 / 🌙深度 模式

## 系统要求

- macOS 13.0 (Ventura) 或更高版本
- Apple Silicon Mac (M1/M2/M3/M4)

---

## 技术方案

### 背景：为什么不用 DDC/CI？

最初的方案是通过 **DDC/CI 协议** (Display Data Channel) 直接控制显示器亮度/电源。DDC/CI 是显示器与电脑之间的标准通信协议，在 Apple Silicon 上通过 `IOAVService` 私有 API 实现 I2C 通信。

**测试结果：DDC 不可用。** I2C 写入成功（transport 层正常），但显示器返回全零数据——部分显示器通过 HDMI 连接时不支持 DDC/CI。这是硬件/接口限制。

### 方案演进

| 版本 | 方案 | 结果 |
|------|------|------|
| v0.1 | DDC VCP 0x10 亮度控制 | ❌ 显示器不响应 DDC |
| v0.2 | IODisplayWrangler `IORequestIdle` | ❌ macOS 26 上无效 |
| v0.3 | `pmset displaysleepnow` + IOPMAssertion | ✅ 可用，但唤醒慢 (3~5s) |
| **v1.0** | **黑屏覆盖 + pmset 双模式** | ✅ 完美 |

### 最终实现

#### ⚡ 快速模式 — 黑屏覆盖

```swift
// 创建全屏黑色 NSWindow 覆盖外接显示器
let window = NSWindow(styleMask: .borderless, ...)
window.backgroundColor = .black
window.level = .maximumWindow
// 点击鼠标 / 按任意键 → 自动关闭窗口
```

#### 🌙 深度模式 — 系统级 DPMS 休眠

```bash
# 1. IOPMAssertion 阻止系统睡眠（合盖模式必须）
# 2. pmset displaysleepnow 触发显示器休眠
# 3. 唤醒: IOPMAssertionDeclareUserActivity + 鼠标模拟
```

### macOS 26 注意事项

`kCFAllocatorDefault` 在 macOS 26 的 Swift 中是隐式解包可选值（`CFAllocator!`），运行时为 `nil`。通过 `@_silgen_name` 声明的函数需要将参数声明为 `CFAllocator?` 并传入 `nil`。

---

## 项目结构

```
controlmo/
├── Package.swift                       # Swift Package 配置
├── LICENSE                             # MIT 许可证
├── CONTRIBUTING.md                     # 贡献指南
├── CHANGELOG.md                        # 更新日志
├── Resources/
│   ├── AppIcon.png                     # 应用图标 (1024x1024)
│   └── Info.plist                      # 应用信息
├── scripts/
│   └── build-dmg.sh                    # DMG 打包脚本
├── Sources/ControlMo/
│   ├── App/
│   │   ├── ControlMoApp.swift          # SwiftUI MenuBarExtra 主应用
│   │   └── BlackOverlayController.swift # 全屏黑色覆盖窗口
│   ├── DDC/
│   │   ├── DDCService.swift            # DisplaySleepController + DDC
│   │   └── DisplayManager.swift        # 显示器发现 + 双模式控制
│   └── Utils/
│       └── KeyboardShortcut.swift      # Carbon 全局热键 ⌃⌥D
└── dist/                               # 构建输出 (.gitignore)
    ├── ControlMo.app
    └── ControlMo-v1.0.0.dmg
```

## 相关项目

- [MonitorControl](https://github.com/MonitorControl/MonitorControl) — 功能更全面的显示器控制工具
- [m1ddc](https://github.com/waydabber/m1ddc) — Apple Silicon DDC/CI 命令行工具

## 许可证

[MIT License](LICENSE)
