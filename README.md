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
# 无真实 Timer 的 AppModel 确定性检查：
sh scripts/check-model.sh
# 活动桌面的真实多屏遮罩检查（短暂显示遮罩）：
sh scripts/check-overlay.sh
# 真实 Timer 与驱动生命周期检查：
sh scripts/check-runtime.sh
# 正式 AppDelegate 自动遮罩链路（活动桌面，短暂显示遮罩）：
sh scripts/check-integration.sh
```

打包脚本构建 release、生成 `.app` 并进行 ad-hoc 签名及严格签名验证。输出 `dist/EyeRest.app`。

本次性能优化验证：debug/release 构建、打包和严格签名验证退出码 0；16 项核心 smoke、27 项 AppModel smoke 全部通过；真实双屏遮罩创建/重建/尺寸覆盖/移除检查失败数 0。CLT 有缺失搜索路径的链接警告但构建成功。XCTest 套件已提供，但当前 Command Line Tools 缺失 XCTest，本次未重跑；smoke checks 不替代完整套件。详见 [架构与验证限制](docs/architecture.md)。

本次保留 0.25 秒阶段检测和精确单调截止时间，仅将秒数显示拆成独立订阅，并隔离设置草稿。40 次普通 tick 实测 AppModel 发布 0 次、倒计时发布 10 次；暂停 tick 无发布。此计数不代表 GUI 帧率或流畅度已验证。默认沙箱构建遇到构建服务写 manifest 的 EPERM，后经正式解除沙箱审批完成上述验证。

## 可扩展结构

- `Sources/EyeCore/Core.swift`：无 UI 的设置模型和计时状态机，时间作为输入，便于确定性测试。
- `Sources/EyeRest/AppModel.swift`：设置持久化、用户命令和阶段协调；注入时钟/退出，不启动系统事件源。
- `Sources/EyeRest/RuntimeDriver.swift`：显式 start/stop 的 Timer 与工作区通知适配器。
- `Sources/EyeRest/EyeRestApp.swift` / `AppDelegate.swift`：入口、依赖组合、菜单栏及窗口生命周期。
- `Sources/EyeRest/DashboardView.swift` / `MenuView.swift` / `RestView.swift` / `EyeStyle.swift`：设置草稿、页面和共享样式。
- `Sources/EyeRest/OverlayController.swift`：多屏窗口呈现，与计时逻辑分离。
- `Tests/EyeCoreTests/CoreTests.swift`：XCTest 测试。

后续新增设置字段应提供兼容旧 JSON 的解码/迁移策略；当前新增必填字段会导致旧设置解码失败并回落默认值。新增主题需同步设置归一化允许列表与展示层。扩展提醒策略优先放在核心层，避免将规则散落在按钮事件中。

## 尚需实机验收

补充验证：Runtime smoke 14 项、正式 AppDelegate 集成 smoke 19 项（当前双屏）全部通过，AppModel 27 项重跑通过；正式 SwiftUI 入口已编译但未启动验收。新增回归复现并修复了终止前已排队屏幕通知在清理后重新创建遮罩的竞态。测试使用独立进程、UUID 偏好 suite、可控模型时钟及真实 0.25 秒 Timer；没有修改实际偏好或退出旧应用。本轮未重新打包 dist 应用。

程序化检查不等于以下完整交互项目已通过：

1. 设置保存后重启恢复；关闭设置窗口后菜单栏持续工作。
2. 立即休息、倒计时结束、提前结束、退出开关及 Command-Q 的组合。
3. 双屏不同缩放、显示器热插拔、独立 Spaces、其他应用全屏及 Stage Manager。
4. 工作/休息/暂停状态下睡眠唤醒；严格模式下注销、重启和关机。
5. 最低支持版本 macOS 13、Intel 架构及带 quarantine 的外部分发启动。
6. 未保存草稿在暂停/恢复、休息结束及关闭重开窗口后的行为；滑杆、中文输入、滚动流畅度，以及 820×560 / 小屏高缩放下底部可达性。

本应用仅辅助规律休息，不提供医疗诊断或疗效保证。
