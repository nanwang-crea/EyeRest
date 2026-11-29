# EyeRest 架构与验证

## 依赖和生命周期

- `EyeCore/Core.swift`：仅 Foundation；设置归一化和纯计时状态机。保持原有行为、字段、范围及 Codable 格式，不进行隐式迁移。
- `AppModel.swift` → EyeCore：ObservableObject，持有已保存设置及状态机，处理用户命令、睡眠/唤醒事件与阶段回调。构造不创建 Timer、不订阅系统通知。`now` 默认 systemUptime；`terminate` 必须由调用方注入，生产入口调用 NSApp.terminate，测试仅计数。UserDefaults 可注入独立 suite；仍使用 `eye.settings.v1`，不增加存储协议或服务层。
- `RuntimeDriver.swift` → AppModel：薄 AppKit 事件适配器，0.25 秒 Timer 和 NSWorkspace 睡眠/唤醒通知。`start` 幂等；`stop` 使 Timer 失效、移除 observer，并使已排队回调过期；deinit 兜底清理。弱引用 model；只负责事件传递，不定义计时规则。
- `EyeRestApp.swift`：SwiftUI @main 和应用内菜单命令；OVERLAY_SMOKE / APP_MODEL_SMOKE 编译条件排除正式入口。
- `AppDelegate.swift`：组合生产依赖，管理菜单栏、设置窗口、遮罩和屏幕通知。启动配置展示后 start driver；applicationWillTerminate 中 stop 并清理屏幕监听和遮罩。不实现否决系统终止的 delegate 回调。
- `DashboardView.swift`：设置页面及私有控件，保留 SettingsDraft 和 StateObject 草稿；未保存编辑不修改 model。`MenuView.swift` / `RestView.swift` 为独立页面，共用 `EyeStyle.swift`。
- `OverlayController.swift`：只负责多屏呈现。屏幕 frame 主导窗口和内容尺寸，NSHostingView.sizingOptions = []；不得改回由 SwiftUI 理想尺寸决定窗口大小。

## 性能路径修复与证据

- 原 `@Published engine` 的值类型每次 mutating tick 都触发模型广播，包括暂停时内部立即返回的调用；Dashboard、MenuView、RestView 的整页订阅因此失效。现在 engine 为普通只读对外状态，以副本执行更新，仅阶段变化在提交前发送模型通知。设置/notice 仍正常发布；操作后的 phaseChanged 同步调用保持原行为（包括无效果 skip/pause）。
- 同文件中的 `CountdownState` 仅在 `ceil(remaining)` 变化时发布；三处页面使用 `CountdownText` 叶子订阅，不向 AppModel 转发。引擎仍按 systemUptime 精确 deadline 推进，RuntimeDriver 仍每 0.25 秒检测；显示取整不参与阶段判定。
- SettingsDraft 的 StateObject 移到独立 SettingsEditor，输入只影响编辑器；保留 onAppear 加载、保存后归一化回填、恢复默认仅改草稿及显式 applyNow。表单不订阅倒计时，仍订阅低频设置、notice 和阶段变化以更新禁用状态。
- 其他路径：MenuView 同样存在整页 tick 广播，已改为倒计时叶子；入口无每 tick 订阅。AppDelegate 仅在 phaseChanged/屏幕事件同步遮罩、复用 dashboard；OverlayController 已防重复创建，仅 rebuild 时重建，继续保留 sizingOptions=[]，没有依据改动。RuntimeDriver start/stop 的幂等与 generation 防过期投递保持不变。未为隐藏窗口增加额外生命周期架构，隐藏倒计时订阅仍可能收到秒变化。
- 新增确定性证据：40 次 0.25 秒 tick → 模型 0 次、倒计时 10 次发布；暂停 40 次 tick 及暂停睡眠唤醒均无额外发布；工作睡眠 tick 无发布。覆盖 60.75 秒工作/5.5 秒休息、截止前剩余 0.25 秒仍在工作、到期一次阶段发布、保存不重启、显式重启及回调前投影同步。
- 发布次数是 Combine 通知计数，不是 SwiftUI body 执行次数、CPU/能耗或帧率测量；没有验证 GUI 已流畅。未改变 EyeCore、设置字段/JSON 键、窗口策略或系统睡眠策略。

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
sh scripts/check-runtime.sh
sh scripts/check-integration.sh  # 需要活动桌面，会短暂显示真实遮罩
sh scripts/package.sh
```

本次上述命令整组退出码 0。AppModel 27 项 smoke 使用假时钟、假退出、UUID defaults suite 并清理，不链接 RuntimeDriver，不启动真实 Timer；覆盖持久化往返/损坏回退、保存时长延后、立即应用、严格/宽松操作、睡眠唤醒、暂停保留和自动阶段回调。EyeCore 16 项通过。真实 Overlay smoke 在两个屏幕（1710×1112、1920×1080，第二屏原点 1710,-18）验证每屏可见窗口、窗口及内容尺寸、rebuild 和 skip 清理，失败数 0。release 打包及 codesign --verify --strict 成功；CLT 链接器仍报告缺少 Developer/usr/lib 和 Developer/Library/Frameworks 搜索路径警告，但构建成功。

### 生命周期补充验证

后续新增 Runtime smoke 14 项、AppDelegate 集成 smoke 19 项（当前双屏），最终重跑均退出 0；AppModel 27 项也重跑通过。正式入口使用 swiftc 编译全部 EyeRest 源文件成功，但未启动完整 SwiftUI 入口验收。本轮命令在默认沙箱成功，未重新打包 dist 应用；上一段构建与签名结果属于此前性能优化验证。

- Runtime：真实 0.25 秒 RunLoop Timer，重复 start/stop、stop/start、observer 数量/移除、睡眠唤醒与暂停保留。真实 timer.fire() 后同 turn stop 或 stop/start，以时钟读取数验证旧排队 Task 失效；新 timer 临时延后以隔离干扰，随后恢复并确认工作。
- 集成：NSApplication.run 触发正式 AppDelegate launch，真实 runtime → model → phaseChanged → sync → OverlayController；覆盖自动进入/完成休息、skip 同步隐藏、屏幕通知重建及双屏窗口/内容尺寸、dashboard 关闭重开复用、休息期间拒绝打开设置、终止清理。
- 先复现后修复：休息时同 turn 发送屏幕通知并执行终止清理，旧 Task 原先会重新显示遮罩（集成测试退出 1）；AppDelegate 增加 lifecycleGeneration，在终止时使排队屏幕任务失效后，19 项全部通过。默认构造保持原有系统通知中心、模型与退出行为；仅增加依赖注入便于隔离。
- 两组 smoke 使用 UUID defaults suite 并清理，独立通知中心模拟 sleep/wake 和 screen 事件，不修改实际用户偏好、不终止旧应用。模型时钟可控，不等待完整工作周期。部分正向检查用 3 秒条件轮询，负向检查仍使用 650/750ms 观察窗口，不能视为任意调度压力下的证明。

验证限制：完整 XCTest 在当前 CLT 环境不可用，本次未重跑；smoke 不替代 XCTest。集成脚本排除 EyeRestApp.swift 的 SwiftUI @main，不覆盖 Settings/commands 与真实菜单输入；终止测试直接调用正式生命周期处理函数，不等于真实系统退出验收。程序化窗口检查不等于人工视觉验收，不覆盖未保存草稿在阶段变化/窗口重开时的行为、滑杆/中文输入/滚动流畅度、小屏高缩放底部可达性、真实睡眠和电源事件、热插拔、Spaces、Stage Manager、系统注销/重启/关机。最低 macOS 13、Intel、Developer ID/公证与 quarantine 分发未验证。
