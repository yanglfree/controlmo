# Contributing to ControlMo

感谢你对 ControlMo 的关注！欢迎任何形式的贡献。

## 如何贡献

### 报告 Bug

1. 在 [Issues](https://github.com/yanglfree/controlmo/issues) 中搜索是否已存在相同问题
2. 创建新 Issue，包含：
   - macOS 版本
   - Mac 型号（Intel / Apple Silicon）
   - 外接显示器型号和连接方式（HDMI / USB-C / DP）
   - 复现步骤
   - `log stream --predicate 'subsystem == "com.controlmo.app"'` 的输出
   - `scripts/ddc-probe.c` 的探测结果（涉及 DDC 时）

### 提交代码

1. Fork 本仓库
2. 创建特性分支：`git checkout -b feature/your-feature`
3. 提交更改：`git commit -m 'Add some feature'`
4. 推送分支：`git push origin feature/your-feature`
5. 创建 Pull Request

### 开发指南

```bash
# 克隆项目
git clone https://github.com/yanglfree/controlmo.git
cd controlmo

# 编译并启动 app bundle
bash scripts/run.sh

# 单元测试（不接触硬件）
swift test

# 真机 DDC 读写测试（需要外接显示器）
CONTROLMO_DDC_TEST=1 swift test --filter DDCIntegrationTests

# 只构建 release bundle
bash scripts/build-app.sh
```

### 代码规范

- 使用 Swift 标准代码风格
- 添加必要的注释（尤其是 IOKit 私有 API 调用）
- 新功能请附带基本的功能说明

## 特别欢迎的贡献

- 🖥️ 测试更多显示器的 DDC/CI 兼容性
- 🌍 多语言支持（英语、日语等）
- 🎨 自定义菜单栏图标
- ⌨️ 自定义快捷键支持
- 📦 Homebrew Cask 发布
