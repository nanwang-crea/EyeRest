# EyeRest 架构与验证

## 依赖和生命周期

- `EyeCore/Core.swift`：仅 Foundation；设置归一化和纯计时状态机。保持原有行为、字段、范围及 Codable 格式，不进行隐式迁移。
- `AppModel.swift` → EyeCore：ObservableObject，持有已保存设置及状态机，处理用户命令、睡眠/唤醒事件与阶段回调。构造不创建 Timer、不订阅系统通知。`now` 默认 systemUptime；`terminate` 必须由调用方注入，生产入口调用 NSApp.terminate，测试仅计数。UserDefaults 可注入独立 suite；仍使用 `eye.settings.v1`，不增加存储协议或服务层。
- `RuntimeDriver.swift` → AppModel：薄 AppKit 事件适配器，0.25 秒 Timer 和 NSWorkspace 睡眠/唤醒通知。`start` 幂等；`stop` 使 Timer 失效、移除 observer，并使已排队回调过期；deinit 兜底清理。弱引用 model；只负责事件传递，不定义计时规则。
- `EyeRestApp.swift`：SwiftUI @main 和应用内菜单命令；OVERLAY_SMOKE / APP_MODEL_SMOKE 编译条件排除正式入口。
- `AppDelegate.swift`：组合生产依赖，管理菜单栏、设置窗口、遮罩和屏幕通知。启动配置展示后 start driver；applicationWillTerminate 中 stop 并清理屏幕监听和遮罩。不实现否决系统终止的 delegate 回调。
- `DashboardView.swift`：设置页面及私有控件，保留 SettingsDraft 和 StateObject 草稿；未保存编辑不修改 model。`MenuView.swift` / `RestView.swift` 为独立页面，共用 `EyeStyle.swift`。
- `OverlayController.swift`：只负责多屏呈现。屏幕 frame 主导窗口和内容尺寸，NSHostingView.sizingOptions = []；不得改回由 SwiftUI 理想尺寸决定窗口大小。

## 行为约束和扩展

保存归一化后立即持久化，但不改变当前截止时间；下一阶段取新时长，立即应用才重开工作周期。休息期间不允许保存、重启或暂停；跳过与退出各自受设置控制。严格模式不阻止系统强退或关机。睡眠期间停止推进，唤醒重开工作周期，显式暂停保留。

新增提醒规则放 EyeCore，平台事件放 RuntimeDriver，用户动作协调放 AppModel；新展示内容放 View/OverlayController。新增设置字段须先提供旧 JSON 兼容策略与测试（当前缺字段仍回落默认值）；新主题同时更新归一化允许列表与 EyeStyle。无需为现有单一 UserDefaults 实现引入仓储/协议层。

## 可重复验证

```sh
swift build --disable-sandbox
sh scripts/check-model.sh
swiftc Sources/EyeCore/Core.swift scripts/CoreSmoke.swift -o .build/core-smoke
.build/core-smoke
sh scripts/check-overlay.sh  # 需要活动桌面，会短暂显示真实遮罩
sh scripts/package.sh
```

本次上述命令整组退出码 0。AppModel 16 项 smoke 使用假时钟、假退出、UUID defaults suite 并清理，不链接 RuntimeDriver，不启动真实 Timer；覆盖持久化往返/损坏回退、保存时长延后、立即应用、严格/宽松操作、睡眠唤醒、暂停保留和自动阶段回调。EyeCore 16 项通过。真实 Overlay smoke 在两个屏幕（1710×1112、1920×1080，第二屏原点 1710,-18）验证每屏可见窗口、窗口及内容尺寸、rebuild 和 skip 清理，失败数 0。release 打包及 codesign --verify --strict 成功；CLT 链接器仍报告缺少 Developer/usr/lib 和 Developer/Library/Frameworks 搜索路径警告，但构建成功。

验证限制：完整 XCTest 在当前 CLT 环境不可用，本次未重跑；smoke 不替代 XCTest。真实遮罩测试不等于人工视觉验收，也不覆盖 UI 点击/草稿交互、真实睡眠和电源事件、driver start/stop 时序、自动倒计时驱动的遮罩、热插拔、Spaces、Stage Manager、系统注销/重启/关机。最低 macOS 13、Intel、Developer ID/公证与 quarantine 分发未验证。编译通过正式 require_unsandboxed 审批执行，没有绕过拒绝。
