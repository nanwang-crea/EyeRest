# 目间 EyeRest

原生 SwiftUI + AppKit 菜单栏护眼应用，最低 macOS 13。当前打包产物为 Apple Silicon arm64，本地 ad-hoc 签名，尚未 Developer ID 签名或公证，不作为正式分发版本。

## 使用

打开 `dist/EyeRest.app`。首次启动显示设置窗口，之后通过菜单栏眼睛图标操作。关闭设置窗口不会退出应用。

- 默认每工作 20 分钟休息 20 秒。
- 工作间隔 1–180 分钟，休息时长 5–1800 秒。
- 自定义休息标题、提示文案，森林/海洋/夜色三种主题。
- 可分别控制提前结束休息、休息期间直接退出应用。
- 严格模式仅限制应用内按钮和退出快捷键，不拦截系统终止、强制退出、切换应用或关机。
- 保存设置后，新时长从下一阶段生效；点击“按已保存设置重新计时”可立即重开周期。
- 设置本地保存，不联网。休息时禁止修改设置；支持立即休息及暂停提醒。
- 休息使用多屏遮罩，不触发系统睡眠。系统睡眠唤醒后重开工作周期，手动暂停状态保留。

## 构建与测试

```sh
sh scripts/package.sh
# 具备 XCTest 的完整开发环境：
swift test --disable-sandbox
# 仅 Command Line Tools 环境的补充核心检查：
mkdir -p .build
swiftc Sources/EyeCore/Core.swift scripts/CoreSmoke.swift -o .build/core-smoke
.build/core-smoke
```

打包脚本构建 release、生成 `.app` 并进行 ad-hoc 签名及严格签名验证。输出 `dist/EyeRest.app`。

本次验证：release 构建与签名验证退出码 0；16 项独立核心 smoke checks 通过，覆盖时长归一化、文本处理、存储往返、计时边界、暂停恢复、跳过权限和设置生效。XCTest 套件已提供，但当前 Command Line Tools 缺失 XCTest，未能运行；smoke checks 不替代完整套件。

## 可扩展结构

- `Sources/EyeCore/Core.swift`：无 UI 的设置模型和计时状态机，时间作为输入，便于确定性测试。
- `Sources/EyeRest/AppModel.swift`：本地持久化、计时驱动、系统睡眠通知、菜单栏及窗口协调。
- `Sources/EyeRest/Views.swift`：设置、菜单及休息页面。可添加主题、提示组件或其他休息内容。
- `Sources/EyeRest/OverlayController.swift`：多屏窗口呈现，与计时逻辑分离。
- `Tests/EyeCoreTests/CoreTests.swift`：XCTest 测试。

后续新增设置字段应提供兼容旧 JSON 的解码/迁移策略；当前新增必填字段会导致旧设置解码失败并回落默认值。新增主题需同步设置归一化允许列表与展示层。扩展提醒策略优先放在核心层，避免将规则散落在按钮事件中。

## 尚需实机验收

本次未执行 GUI 自动化，不声称以下项目已通过：

1. 设置保存后重启恢复；关闭设置窗口后菜单栏持续工作。
2. 立即休息、倒计时结束、提前结束、退出开关及 Command-Q 的组合。
3. 双屏不同缩放、显示器热插拔、独立 Spaces、其他应用全屏及 Stage Manager。
4. 工作/休息/暂停状态下睡眠唤醒；严格模式下注销、重启和关机。
5. 最低支持版本 macOS 13、Intel 架构及带 quarantine 的外部分发启动。

本应用仅辅助规律休息，不提供医疗诊断或疗效保证。
