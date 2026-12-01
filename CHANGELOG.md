# Changelog

All notable changes to ControlMo will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/).

## [1.2.0] - 2026-12-01

### Added

- 🔆 **DDC 硬件控制**：亮度、对比度、音量、输入源、单屏电源（VCP `0x10/0x12/0x62/0x60/0xD6`）
- 🖥️ **每台显示器独立控制**，按 `kCGDisplayUUID` 稳定识别
- 🔌 **DDC 真关屏模式**（实验性）：只关外接屏，保留内建屏与 USB-C 供电
- 📝 统一 `os.Logger` 日志，可用 `log stream` 实时诊断
- 🔄 显示器热插拔 / 分辨率变化自动重建覆盖层与列表
- ✅ 单元测试：DDC 报文、状态机；真机 DDC 测试默认跳过
- 🧪 `scripts/ddc-probe.c`：只读 DDC 能力探针
- 🔏 构建脚本支持 Developer ID 签名与公证
- 🚀 开机启动在「需要批准」时引导到系统设置

### Changed

- 拆分为 `ControlMoCore` 库与 `ControlMo` App，核心逻辑可单测
- **单一显示状态机**替换三处手工同步的状态，消除竞态
- 黑屏退出改为 key window + 本地键盘监听，不再依赖辅助功能权限
- 唤醒判定改为「用户输入检测」，去掉固定 grace 期的重睡循环
- 版本号统一由 `VERSION` 文件提供，UI 读取 `CFBundleShortVersionString`
- `Resources/Info.plist` 成为 bundle 模板，构建脚本只注入版本与标识

### Fixed

- 快捷键 `⌃⌥D` 与全局事件 tap 双重响应，唤醒可能被立刻关回去
- 深度模式延迟 2 秒写状态，导致 UI 与硬件状态相反
- grace period 内重睡在用户主动唤醒后再次熄屏
- `IODisplayWrangler` 失效路径却把状态置为「已关闭」
- `scripts/run.sh` 运行裸二进制（无 Dock 图标抑制、开机启动必失败）
- 分发 DMG 未签名 / 未公证，Gatekeeper 直接拒绝

### Removed

- 全局 `CGEvent` 键盘 tap（改为窗口本地监听，零 TCC 依赖）
- 未使用的 `IOAVService` 私有符号声明与 `CoreDisplay` 框架链接

## [1.0.0] - 2025-03-20

### Added
- ⚡ **快速模式**：黑屏覆盖，瞬间开关
- 🌙 **深度模式**：系统级 DPMS 休眠（`pmset displaysleepnow`）
- 🖥️ 菜单栏应用（SwiftUI `MenuBarExtra`）
- ⌨️ 全局快捷键 `⌃⌥D` (Control+Option+D)
- 🔒 合盖模式防睡眠（`IOPMAssertion`）
- 🖱️ 点击/按键/快捷键三种方式退出黑屏
- 📋 自动检测外接显示器名称
- 🔄 模式切换 UI
