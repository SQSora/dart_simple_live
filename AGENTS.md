# AGENTS.md

面向在本仓库工作的 AI 代理与开发者。

本文件只写**自动化检查抓不到的东西**。原先写在这里的大量约定已经变成
`test/conventions/` 下的测试，动手前先跑：

```bash
fvm flutter test test/conventions
```

失败信息会指出文件、行号和替代写法。想改约定就改测试，不要回到这里加说明。

## 项目速览

- 仓库根目录就是 Flutter 应用本体，入口 `lib/main.dart`。
- 四个平台的协议、播放地址与弹幕实现都在 `packages/simple_live_core`，`lib/app/sites.dart` 是注册表。
- 持久化 id 为 `${siteId}_${roomId}`；站点 id 已经写进用户数据，改名等于丢数据。
- Web 平台不可用。

## 已经由机制守住的部分

| 主题 | 位置 |
| --- | --- |
| 底部面板、轻提示、安全区、磨砂 AppBar、屏幕常亮、退出应用 | `test/conventions/ui_conventions_test.dart` |
| Provider 注册、store 初始化与 reset、列表页 ViewModel | `test/conventions/app_wiring_test.dart` |
| Hive 字段序号与手写 `.g.dart` 对齐、字段字节往返 | `test/conventions/hive_contract_test.dart` |
| 设置键唯一、备份白名单完整性、box 名称 | `test/conventions/settings_keys_test.dart` |
| 可执行文件名、application id、图标、构建开关 | `test/conventions/packaging_test.dart` |
| CI 与发布同套检查、产物命名、tag 与版本一致 | `test/conventions/ci_parity_test.dart` |

新增 store、页面、Hive 字段或设置项时先看对应测试；按它的失败信息改通常就够了。

## 显示模式术语

- **内嵌播放区（inline player）**：直播间页面里的常规视频区域。
- **窗口全屏**：桌面端独有，视频占满应用窗口，不改变系统窗口状态。
- **系统全屏**：视频占满整个屏幕；桌面走 `window_manager`，移动端走沉浸式系统 UI。
- **悬浮窗 / PiP**：系统画中画或桌面迷你窗口。不要把内嵌播放区叫“小窗”。

## 产品决策与默认值

代码只体现结果，改这些之前先确认是不是产品意图：

- 后台播放默认开；切后台自动进入小窗默认关；小窗内显示弹幕默认开。
- 弹幕总开关是“弹幕设置”里的“默认开关”；底栏的弹幕图标只是当前会话的快捷开关，且只在横屏 / 全屏出现。
- 关注列表默认按观看次数排序，但仍按“直播中 / 轮播 / 未开播”分组；关掉“显示轮播”会同时隐藏筛选项、关注卡片和切台面板里的轮播主播。
- 定时关闭弹窗 30 秒无操作按“退出”处理；“关闭一次”只影响当前直播间，全局定时关闭仍然生效。
- 用户数据只增不删：导入与局域网同步合并时保留本机记录，同名标签按标签名合并。
- iOS 目前没有小窗，也不像 Android 那样按画面横竖跟随全屏方向；这是已知差距，不是漏做。

## 交互口径

- 关注页筛选栏固定顺序：全部、直播中、轮播、未开播、自定义标签；默认单行横滚，可展开换行。
- 关注页列表非空时不用 `FrostedAppBar`：改用透明 AppBar + 自定义 `FrostedBar`，与标签筛选栏共用同一块背景，中间不画分隔线。
- 卡片信息层级：主标题直播间标题、副标题主播名、左下角平台角标、右上角直播状态；不显示观看次数。
- 直播时长用等宽数字并预留最小宽度，右侧图标不跟着数字跳动。
- 底部导航栏高度 64 且不显示文字；`IndexedPage` 已计入底栏高度，页面不要再叠一次。
- 焦点框只在键盘 / 遥控器操作时显示，鼠标点击和触摸不显示；焦点移动后下一帧再滚动到可见位置。

## 构建环境

原因写在对应文件里，这里只留“别动”：

- `windows/CMakeLists.txt`：nuget 自动下载、`connectivity_plus_plugin` 的 `/utf-8`，删掉会构建失败。
- `android/gradle.properties`：`kotlin.incremental=false` 与本工程的跨盘布局有关；AGP 的 proguard 放行开关会在插件升级后被测试提醒删除。
- `pubspec.yaml`：`dependency_overrides.dart_quickjs` 指向本地包，不要删，也不要在 core 目录单独 `pub get`。
- 首次构建要编译 `packages/dart_quickjs/third_party/quickjs-ng` 的 C 源码，并下载 libmpv；离线时从旧构建目录预置。

## 提交前

```bash
fvm flutter pub get
fvm flutter analyze
fvm dart analyze packages/simple_live_core   # 改 core 时；约 23 条既有 info 属基线
fvm flutter test
```

改窗口、全屏、安全区或小窗时补跑
`fvm flutter test integration_test/settings_flow_test.dart -d <设备>`；
设备级测试同一时间只跑一个设备。
