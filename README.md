# ControlMo 🖥️

<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="ControlMo Icon">
</p>

<p align="center">
  <strong>macOS 外接显示器控制工具</strong><br>
  一键关屏 · DDC 硬件亮度 / 音量 / 输入源 · 为合盖模式打造
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS_13%2B-blue" alt="macOS 13+">
  <img src="https://img.shields.io/badge/chip-Apple_Silicon-orange" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License">
  <img src="https://img.shields.io/badge/swift-5.9-F05138" alt="Swift 5.9">
  <a href="https://github.com/yanglfree/controlmo/actions/workflows/ci.yml"><img src="https://github.com/yanglfree/controlmo/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

---

MacBook 合盖使用外接显示器时，频繁按显示器物理按键关屏很麻烦。ControlMo 驻留在菜单栏，一键关屏/开屏，并通过 DDC/CI 直接控制显示器的亮度、音量、输入源和电源。

## ✨ 功能

| 功能 | 描述 |
|------|------|
| 🖥️ 三种关屏模式 | ⚡ 快速黑屏 / 🌙 系统级休眠 / 🔌 DDC 真关屏（实验性） |
| ⌨️ 全局快捷键 | `⌃⌥D` 随时切换 |
| 🔆 DDC 亮度 | 硬件级调节外接屏背光，带节流写入 |
| 🔊 DDC 音量 | 显示器音箱音量 |
| 🔀 输入源切换 | DisplayPort / HDMI / USB-C 一键切换 |
| ⚡ 单屏电源 | DDC 关闭指定显示器，不影响内建屏与 USB-C 供电（实验性） |
| 🌗 多显示器 | 每台外接屏独立控制，按 UUID 记忆 |
| 🔒 合盖安全 | 关屏时自动阻止 Mac 进入睡眠 |
| 🖱️ 免权限恢复 | 点击鼠标 / 按任意键恢复，**不需要辅助功能权限** |
| 🔌 热插拔 | 插拔显示器、改分辨率后自动重建状态 |
| 🚀 开机启动 | 基于 `SMAppService`，需要时引导到系统设置批准 |
| 📝 可诊断 | 统一 `os.Logger` 日志，`log stream` 可实时查看 |

## 安装

### 下载 DMG

从 [Releases](https://github.com/yanglfree/controlmo/releases) 下载最新 DMG，拖入「应用程序」。

> 未签名的构建会被 Gatekeeper 拒绝。如果下载的是本地构建，请右键 →「打开」，或在
> 「系统设置 → 隐私与安全性」里选择「仍要打开」。

### 从源码运行

```bash
git clone https://github.com/yanglfree/controlmo.git
cd controlmo
bash scripts/run.sh
```

`run.sh` 会编译 release 版本、组装 `dist/ControlMo.app` 并启动。**不要直接运行
`.build/release/ControlMo`**：没有 bundle 就没有 `LSUIElement`，会多出 Dock 图标，
`SMAppService` 开机启动也会失败。

### 构建、签名与公证

```bash
# 仅构建 app bundle（未签名）
bash scripts/build-app.sh

# 使用 Developer ID 签名
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
    bash scripts/build-app.sh

# 构建 DMG + 签名 + 公证 + Gatekeeper 校验
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="controlmo" \
    bash scripts/build-dmg.sh
```

`NOTARY_PROFILE` 由一次性的
`xcrun notarytool store-credentials controlmo` 创建；CI 里改用
`NOTARY_KEY` / `NOTARY_KEY_ID` / `NOTARY_ISSUER`（App Store Connect API Key）。

### 发布正式版本

更新 `VERSION` 与 `CHANGELOG.md`，然后打 tag 推送即可：

```bash
git tag -a v1.2.1 -m "ControlMo v1.2.1"
git push origin v1.2.1
```

[Release workflow](.github/workflows/release.yml) 会自动测试、签名、公证、staple，
并把 DMG 与 `checksums.txt` 上传到 GitHub Release。所需的证书与 notarytool
凭据配置、重跑方式和本地手动发布步骤见 [docs/RELEASING.md](docs/RELEASING.md)。

## 使用方式

1. 启动 ControlMo，菜单栏出现显示器图标。
2. 展开菜单：每台外接屏会显示它支持的 DDC 控件（亮度、音量、输入源、电源）。
3. 点击「关闭显示器」或按 `⌃⌥D`；再点一次或按 `⌃⌥D` 恢复。
4. 在「设置」里切换关屏模式、开关 DDC、启用开机启动。

### 三种模式

| 模式 | 原理 | 适用 |
|------|------|------|
| ⚡ 快速 | 外接屏上覆盖全屏黑色窗口 | 瞬间开关；背光仍亮、仍耗电 |
| 🌙 深度 | `pmset displaysleepnow` + 防睡眠断言 | 真正休眠；会同时关闭内建屏，唤醒约 3~5 秒 |
| 🔌 真关屏 | DDC VCP `0xD6` 逐屏下发 | 只关外接屏，保留内建屏、USB-C 供电与 USB Hub；需显示器支持 DDC 唤醒 |

> 「真关屏」默认关闭，需要在设置里显式启用。部分显示器关屏后会切断 DDC 链路，
> 此时软件无法唤醒，只能按显示器实体按键。

## DDC 能力检测

ControlMo 自带一个只读探针，用来判断某台机器/某台显示器到底能不能用 DDC：

```bash
clang -O2 -o /tmp/ddc-probe scripts/ddc-probe.c \
    -framework IOKit -framework CoreFoundation
/tmp/ddc-probe        # 列出亮度、对比度、音量、输入源、电源等 VCP
/tmp/ddc-probe -v     # 打印原始回复，便于排查
```

典型输出：

```
== 外接显示器 #1 ==
  VCP 0x10 亮度 luminance       当前    90 / 最大   100
  VCP 0x12 对比度 contrast      当前    75 / 最大   100
  VCP 0x60 输入源 input         当前    16 / 最大    22
  VCP 0xD6 电源模式 power       当前     1 / 最大   255
```

## 系统要求

- macOS 13.0 (Ventura) 或更高版本
- Apple Silicon Mac（M1 及以上）

DDC 依赖 Apple Silicon 的 `IOAVService` 私有符号；Intel Mac 上会自动退化为
「快速 / 深度」两种模式。

### DDC 连接限制

- **USB-C / DisplayPort Alt Mode 正常**。
- 以下机型的内置 HDMI 口不支持 DDC（MonitorControl 记录）：M1 全系 MacBook Pro /
  Mac mini / Mac Studio，以及入门 M2 Mac mini。请改用 USB-C 或 DP。
- DisplayLink 扩展坞不转发 DDC。
- 个别显示器（如部分 EIZO）使用私有协议，只能软件调光。

## 技术方案

### 分层

```
ControlMoCore                 纯逻辑，可单测
├── Display/                  显示器发现、稳定 ID、身份
├── DDC/                      报文构造、IOAVService 传输、VCP 能力探测
├── Power/                    pmset + IOPMAssertion
└── State/                    显示状态机、用户输入检测
ControlMo (App)               SwiftUI / AppKit 外壳
├── App/                      协调器、覆盖层、快捷键、开机启动、设置
└── Views/                    菜单界面
```

### 单一状态机

早期版本把「是否关屏」记在三个地方（`DisplayManager`、`DisplaySleepController`、
`BlackOverlayController`），靠回调手工同步，产生了两个真实竞态：延迟 2 秒写状态
导致 UI 与硬件不一致、grace period 内重睡会在用户唤醒后再次熄屏。

现在所有「开 / 关 / 过渡」都由 `DisplayStateMachine` 这个纯值类型决定：输入事件，
输出效果（显示覆盖层、休眠、唤醒、重睡等），协调器只负责执行。状态迁移有单元测试
覆盖，`screensDidWake` 会结合 `CGEventSource` 判断是否真的是用户输入，只有非用户
的惊扰才会触发有上限的重睡。

### 黑屏为什么不需要权限

覆盖层窗口会调用 `makeKeyAndOrderFront` 成为 key window，普通按键作为本地
`NSEvent` 直接送达，因此退出黑屏**不需要**「辅助功能」或「输入监控」授权。
窗口失焦时还有全局鼠标事件兜底（鼠标监听不需要 TCC），屏幕上另有淡出提示。
旧实现依赖全局 `CGEvent` tap，权限被拒时键盘无法退出，用户会以为电脑死机。

### DDC 实现要点

- 通道：`DCPAVServiceProxy` 中 `Location == "External"` 的节点 → `IOAVServiceCreateWithService`。
- I²C：7-bit 地址 `0x37`，数据地址 `0x51`。
- 读：`0x82 0x01 <vcp> <checksum>`，等 50 ms 再读 11 字节；校验 seed `0x50`，
  第 3 字节应为 `0x02`；`max = reply[6..7]`，`cur = reply[8..9]`。
- 写：`0x84 0x03 <vcp> <hi> <lo> <checksum>`。
- 每次读失败会重试 3 轮；写入按 `VCP + 显示器` 节流 90 ms，避免拖滑杆时打爆 I²C。
- 私有符号全部用 `dlsym` 运行时解析：未来 macOS 移除某个符号时只会关闭对应功能，
  而不是在 dyld 阶段崩溃。

## 项目结构

```
controlmo/
├── Package.swift
├── VERSION                          # 版本号唯一来源
├── .github/workflows/
│   ├── ci.yml                       # build + test + bundle 校验
│   └── release.yml                  # tag → 签名 → 公证 → GitHub Release
├── docs/
│   ├── review-2026-12-01.md         # 重构前代码评审
│   └── RELEASING.md                 # 发版与 secrets 配置
├── Resources/
│   ├── AppIcon.png
│   └── Info.plist                   # bundle 模板（脚本注入版本号）
├── scripts/
│   ├── build-app.sh                 # 组装 .app，可选签名
│   ├── build-dmg.sh                 # DMG + 签名 + 公证
│   ├── changelog-notes.sh           # 从 CHANGELOG 提取 release notes
│   ├── run.sh                       # 编译并启动 bundle
│   └── ddc-probe.c                  # 只读 DDC 能力探针
├── Sources/
│   ├── ControlMoCore/
│   │   ├── DDC/                     # DDCPacket / IOAVService / DDCService / VCP
│   │   ├── Display/                 # DisplayDiscovery
│   │   ├── Models/                  # DisplayInfo / DisplayOffMode
│   │   ├── Power/                   # DisplayPowerController
│   │   ├── State/                   # DisplayStateMachine / UserInputDetector
│   │   └── Support/                 # PrivateAPI (dlsym) / ProcessRunner / Logging
│   └── ControlMo/
│       ├── App/                     # 应用入口、协调器、覆盖层、快捷键、设置
│       ├── Models/                  # DisplayControl
│       └── Views/                   # 菜单界面
└── Tests/ControlMoCoreTests/        # 报文、状态机；DDC 硬件测试默认跳过
```

## 开发

```bash
swift build                 # 编译
swift test                  # 单元测试（不接触硬件）
CONTROLMO_DDC_TEST=1 swift test --filter DDCIntegrationTests   # 真机 DDC 读写测试

# 实时日志
log stream --predicate 'subsystem == "com.controlmo.app"' --level debug
```

CI（[.github/workflows/ci.yml](.github/workflows/ci.yml)）在每次 push / PR 时运行：
`swift build`、`swift test`、组装 `.app` 并校验 bundle、编译 DDC 探针。硬件相关的
DDC 测试只在设置 `CONTROLMO_DDC_TEST=1` 时执行，因此 CI 不依赖真实显示器。

## 相关项目

- [MonitorControl](https://github.com/MonitorControl/MonitorControl) — 亮度/音量/对比度的权威实现
- [m1ddc](https://github.com/waydabber/m1ddc) — Apple Silicon DDC/CI 命令行工具
- [Lunar](https://github.com/alin23/Lunar) — BlackOut 与输入源切换
- [BetterDisplay](https://github.com/waydabber/BetterDisplay) — 能力上限参考

## 许可证

[MIT License](LICENSE)
