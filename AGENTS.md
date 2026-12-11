# AGENTS.md

面向在本仓库工作的 AI 代理与开发者。改动前先读本文件；涉及具体模块时再读对应源码。

## 项目速览

- 仓库根目录就是 Flutter 应用本体，入口在 `lib/main.dart`。
- 支持哔哩哔哩、斗鱼、虎牙、抖音；平台实现在 `packages/simple_live_core`，`lib/app/sites.dart` 是注册表。
- Android `applicationId` / `namespace` 与 Linux `APPLICATION_ID` 为 `com.sora.simple_live`；iOS / macOS bundle id 为 `com.sora.simpleLive`（Apple bundle id 不允许下划线）。
- 持久化 id 为 `${siteId}_${roomId}`，站点 id 已写进 Hive 数据，不要随意修改。

## 代码结构

| 目录 | 职责 |
| --- | --- |
| `lib/app/` | 应用入口、站点注册、主题、全局工具 |
| `lib/models/db/` | Hive 数据模型与手写 `.g.dart` 适配器 |
| `lib/modules/` | 页面：`follow` / `hot` / `category` / `search` / `live_room` / `mine` |
| `lib/services/` | 持久化、账号、备份、链接解析、局域网同步 |
| `lib/view_models/` | 共享视图模型（如 `RoomListViewModel`） |
| `lib/widgets/` | 磨砂栏、底部面板、提示、卡片等通用组件 |
| `packages/simple_live_core/` | 各平台协议、播放地址与弹幕实现 |
| `packages/dart_quickjs/` | 抖音签名所需的 QuickJS 绑定 |
| `integration_test/` | 设备级集成测试 |
| `test/` | 单元与 widget 测试 |
| `tool/` | 本地真实流冒烟入口 |

## 页面与 UI 约定

- 页面放在 `lib/modules/<feature>/`，配 `*_view_model.dart`（`ChangeNotifier` + `Provider`）。
- 列表页继承 `lib/view_models/room_list_view_model.dart`，只实现 `fetch(page)` 即可获得刷新、分页和错误态；刷新失败要保留旧列表与分页状态。
- 所有底部面板用 `showAppBottomPanel`（`lib/widgets/panel/app_bottom_panel.dart`），不要直接 `showModalBottomSheet`；保持“只有面板有拖拽条”的约定；内容自身带滚动容器时传 `scrollable: false`。
- 轻提示统一用 `AppToast.show`（`lib/widgets/toast/app_toast.dart`），不要用 SnackBar；会压在视频画面上的提示传 `overMedia: true`（底栏刷新、弹幕开关、全屏时的定时关闭提示），面板、对话框和普通页面的提示用默认样式。
- 页面主体统一用 `AppSafeBody` 处理左右安全区，顶部交给 `AppBar`，底部交给 `Scaffold`；不要在页面根部再套完整 `SafeArea`。
- 除直播间外，所有页面 AppBar 统一由 `FrostedAppBar` 包裹。关注页列表非空时是例外：使用透明 AppBar + 自定义 `FrostedBar`，与标签筛选栏共用同一块背景；关注页列表用顶部内边距延伸到 AppBar / 筛选栏下方，中间不画分隔线。
- 设置子页面使用 `FrostedListView`，把 `MediaQuery` 顶部内边距计入列表，让内容滚到 AppBar 下方并触发真实模糊；没有内容从栏下滚过的页面只保留渐变磨砂底色，不启用无意义的 `BackdropFilter`。
- 分区吸顶标题保持 `scaffoldBackgroundColor` 样式，不额外加磨砂背景。
- 底部 `NavigationBar` 全局使用磨砂条，配合 `Scaffold.extendBody` 让内容从栏下滚过；底栏 `alwaysHide` 文字，高度 64。主 Tab 和分区列表要把 `MediaQuery.padding.bottom` 计入底部 padding。
- 主题设置页的“磨砂效果”开关（`ThemeSettingsStore.frostedBarsKey`，默认开启）控制 AppBar / 底栏效果，关闭后回退实色背景。
- “设置”页顶部直接切换深色模式；“主题设置”页负责主题色、底部导航顺序和平台顺序，不再有独立的“主页设置”入口。
- 播放器中心加载圈用 `colorScheme.primary`，极暗主题色会自动提亮到 HSL 0.6；底部控制栏左侧保持原尺寸，右侧文字按钮字号 14、高 30，水平 padding 手机 8 / 桌面 3，保证左右间距对称。底栏图标按钮统一由 `_controlButtonSize`（当前 32）固定占位，`VisualDensity.standard` + `style.tapTargetSize: shrinkWrap`：Android 主题默认是 `padded`（可点区域补到 48dp），桌面是 `shrinkWrap`，不钉死会让同一组图标的可见间距差出一倍。
- 关注卡片与热门 / 分区卡同构：主标题直播间标题，副标题主播名，封面左下角平台角标，右上角直播状态；观看次数不在卡片上显示，长按卡片打开通用操作抽屉。
- 键盘 / 遥控器焦点框统一由 `lib/widgets/app_focus_indicator.dart` 的 `AppFocusIndicator` 在 `MaterialApp.builder` 顶层绘制，页面内不要再单独实现焦点框；焦点框只在键盘 / 遥控器操作时显示，鼠标和触摸不显示。
- 首页底部导航和横屏侧栏通过分组 `FocusNode` 支持菜单键（`contextMenu`）和多任务键（`appSwitch`）直接聚焦当前标签；Tab 遍历保持 Flutter 默认阅读顺序，不覆盖 Tab 快捷键。
- `AppFocusIndicator` 在焦点移动后的下一帧再滚动，避免懒加载列表项尚未布局时 `ensureVisible` 失效；滚动会读取列表自身 padding，让焦点项避开 AppBar / 底栏。
- `IndexedPage` 给主 Tab 页面的 `MediaQuery.padding.bottom` 额外加上了底栏高度（64），页面和 `RoomGrid` 不要重复叠加底栏高度，否则底部会多出一大块空白。
- 全局键盘层 `lib/app/app_shortcuts.dart` 统一处理 Tab / Shift+Tab（输入框内也能移出焦点）和 Escape（返回上一页）；全局导航 key 在 `lib/app/navigation.dart`。
- `lib/app/app_route_focus_observer.dart` 只在最近一次输入来自键盘 / 遥控器时，于 `PageRoute` 入栈动画完成后聚焦新页面第一个可聚焦项（通常是返回按钮）；鼠标或触摸入栈不抢焦点，页面自己有 autofocus 输入框时也不抢。
- 链接解析页输入框聚焦时，Enter / OK / ↓ 聚焦“进入直播间”，↑ 聚焦 AppBar 返回按钮；不要恢复输入框内上下键移动光标的行为。

## 关注与标签

- 关注页筛选栏固定顺序为“全部、直播中、轮播、未开播、自定义标签”，默认单行横向滚动，可展开换行。
- 右上角菜单和关注设置页都可切换是否显示轮播（`FollowShowReplay`）；关闭后隐藏轮播筛选项、关注页轮播卡片以及切台面板关注列表里的轮播主播。
- 标签管理面板支持新建、重命名和删除；标签关系以 `FollowUserTag.userId` 为准，`FollowUser.tag` 仅保存第一个标签用于原版兼容，无标签时为空字符串。
- 关注卡片支持多选自定义标签；`FollowUser.roomTitle` 是 Hive 字段 10，状态刷新时从房间详情更新。
- 关注状态刷新按 CPU 核数计算并发数（4～20），按平台交错排队；为缺少资料的记录补拉房间详情，同步昵称、封面、头像和直播标题。主播头像通过 `AvatarCacheService` 写入应用缓存目录的 `avatars`。
- 关注设置页可调整刷新并发数和排序方式（观看次数 / 关注时间 / 开播时间）；默认按观看次数，直播中 / 轮播 / 未开播仍优先分组。

## 直播间

### 分层

- `LiveRoomViewModel` 负责详情、聊天、弹幕生命周期与应用生命周期监听；`LivePlaybackController` 负责清晰度、线路、URL 续期和 `media_kit`。
- 测试通过 `LiveRoomPage(repository:, playback:)` 注入假实现；`tool/smoke_page.dart`、`tool/smoke_playback.dart` 是本地真实流冒烟入口。
- 直播间“切换”Tab 与长按播放器打开的切台面板共用 `LiveRoomSwitchPanel`，包含“关注列表”和“播放历史”；长按面板选择后关闭，内嵌 Tab 选择后只切换房间、不退出直播间。
- 直播间横屏右侧栏默认宽 300，可拖动中间分隔条调整，宽度保存到 `settingsBox` 的 `LiveRoomSidePanelWidth`。

### 显示模式术语

- **内嵌播放区（inline player）**：直播间页面里常规的视频区域，区别于窗口全屏和系统全屏，不是 PiP / 悬浮小窗。
- **窗口全屏（window fullscreen）**：桌面端独有，视频占满整个应用窗口，不改变系统窗口状态。
- **系统全屏（system fullscreen）**：视频占满整个屏幕；桌面端使用 `window_manager`，移动端使用沉浸式系统 UI。
- 文档、注释和提交信息中不要用“小窗”指代内嵌播放区；需要描述 PiP / 悬浮窗时写“悬浮窗”或“PiP”。

### 全屏与屏幕

- 双击播放器切换全屏：手机进入 / 退出系统全屏，桌面进入 / 退出窗口全屏。
- 窗口全屏与系统全屏的顶栏都提供返回按钮（`Icons.arrow_back`，tooltip“退出全屏”），分别退出窗口全屏和系统全屏；窗口全屏的按钮用 `exit_window_fullscreen` key，回调是 `LiveVideoArea.onExitWindowFullscreen`。
- 系统全屏按直播画面横竖使用 Android `SENSOR_LANDSCAPE` 或 `SENSOR_PORTRAIT`，通过 `simple_live/display` 方法通道设置，退出恢复 `FULL_USER`。
- 全屏播放保持屏幕常亮：`LiveScreenAwakePlatform` + `wakelock_plus`，只在窗口 / 系统全屏且播放或缓冲时 enable；暂停、退出全屏、切后台、页面销毁时 disable。不要同时使用 `Video(wakelock: true)`。
- iOS 方向跟随待办：当前 iOS 仍走 `SystemChrome` 的横 / 竖方向集合，关闭自动旋转时不能像 Android 一样强制跟随；`auto_orientation_v2` 的 iOS 实现只锁 `.landscapeRight` / `.portrait`，且 2.3.7 没有 SPM 的 `Package.swift`。后续需在 iOS 原生层接 `simple_live/display` 通道，使用 `.landscape` / `.portrait` mask，并在 `Info.plist` 补 `UIInterfaceOrientationPortraitUpsideDown`。

### 画面与弹幕

- 直播间内嵌页面没有 AppBar；状态栏区域用 `colorScheme.surface` 的纯色背景补齐到 `padding.top`，与 `LiveRoomHeader` 一致。Android 在 `MainActivity` 关闭状态栏对比度遮罩，避免透明状态栏上出现系统浅色 scrim。
- 全屏时黑色背景和弹幕保持 full-bleed；视频画面与顶部 / 底部控制栏避开系统安全区和挖孔。视频画面按左右、上下两侧的较大值对称收缩，保证画面落在屏幕正中，不会因为单侧挖孔或底部导航条而偏移。Android 通过 `NormalTheme` 的 `windowLayoutInDisplayCutoutMode=shortEdges` 允许画面绘制到挖孔区，弹幕按原有边距显示、不额外避让挖孔。
- `canvas_danmaku` 只在 `paused` 暂停、不会在 `resumed` 恢复；`LiveRoomViewModel` 监听应用生命周期并在 `resumed` 调 `resume()`。
- `_stopDanmaku()` 只清空弹幕、停止旧连接，不置空 `DanmakuController`；`_DanmakuOverlay` 卸载时通过 `detachDanmakuController` 解除引用，避免对已销毁的 controller 调用 `updateOption`。
- 弹幕设置包括字号、透明度、速度、显示区域、字体粗细、上下边距和关键词屏蔽（支持 `/正则/`）。总开关就是“弹幕设置”里的“默认开关”；弹幕图标开关只在横屏或全屏的底栏显示，位于直播时长右侧，图标用 `Icons.subtitles_outlined` / `Icons.subtitles_off_outlined`（字号 24），切换后用 `AppToast.show` 轻提示“弹幕已开启 / 弹幕已关闭”（`overMedia: true`），“默认开关”不额外提示。直播时长用等宽数字（`FontFeature.tabularFigures`）并预留最小宽度，数字变化时右侧图标不会跟着移动；内嵌播放区的小窗按钮用 `Icons.picture_in_picture_alt_outlined`，和全屏按钮视觉重量一致。
- 斗鱼播放地址带 `expire`，`LivePlaybackController` 会在过期前自动重新拉取；失败时先重试、再换线、最后重新拉房间详情。

### 聊天区

- 聊天列表默认跟在新消息底部；用户上滑看历史后不再自动滚动，右下角出现“回到最新”胶囊按钮（`chat_back_to_latest`），点击后才回到底部并恢复跟随。
- 跟随状态由任何用户滚动更新（拖动、鼠标滚轮、触摸板和惯性滚动都算），不能只看 `dragDetails` 或正向 `scrollDelta`；“回到最新”的动画期间用 `_returningToLatest` 屏蔽，避免动画第一帧又把跟随关掉。
- 看历史时 `LiveRoomViewModel.setChatPinned(false)` 把聊天上限放宽到 2000 条，达到上限后一次裁掉 500 条；回到列表底部后再一次性裁回 200 条，避免每条新消息都把阅读位置顶走。

### 定时关闭

- 倒计时到点后 `LiveRoomAutoExitDialog` 提供“退出 / 关闭一次 / 延迟”，30 秒无操作默认按“退出”处理；倒计时同时参考墙钟，应用挂起恢复后会立即超时。
- “退出”先暂停播放、关闭屏幕常亮并 flush Hive，再走平台关闭：桌面 `window_manager`、Android `SystemNavigator.pop`、iOS 保留 `exit(0)`；不要直接 `exit(0)`。
- “关闭一次”只停止当前直播间的倒计时，全局定时关闭仍对之后进入的直播间生效；测试通过 `LiveRoomPage(exitApp:)` 注入退出回调。

### 后台播放

- `LiveRoomSettingsStore.backgroundPlayback`（键 `LiveRoomBackgroundPlayback`）默认开启；关闭后由 media_kit 在进入后台时暂停，开启时由 `BackgroundPlaybackController` 启动 Android `PlaybackService`。
- `PlaybackService` 使用 `mediaPlayback` 前台服务 + `MediaSession` + `playing/paused` 常驻通知 + partial wake lock；暂停时保留服务，退出直播间、任务被划掉或自动关播到期时停止。
- 通知权限（Android 13+）不可用时不要启动前台服务，提示用户去系统设置授权；测试通过 `LiveRoomPage(backgroundPlaybackPlatform:)` 注入 fake。
- 不在 `PlaybackService` 里持有播放器；播放仍在 Flutter 侧 media_kit。划掉最近任务后不保证继续播放。

### 小窗播放

- `LiveRoomSettingsStore.pipOnBackground`（键 `LiveRoomPipOnBackground`，默认关）控制切到后台自动进入小窗；`pipShowDanmaku`（键 `LiveRoomPipShowDanmaku`，默认开）控制小窗内的弹幕。
- 形态按平台区分：Android 使用系统 PiP（`supportsPictureInPicture` + `MainActivity` 的 `simple_live/mini_window` 通道）；桌面使用 `window_manager` 缩小为置顶迷你窗口；iOS 暂不支持，设置项隐藏。桌面按需求只保留手动入口。
- 设置入口有两处：我的 → 直播间设置，以及直播间“设置”Tab 的“小窗播放”分组；播放器控制栏另有手动小窗按钮，竖屏、横屏、全屏都显示。
- 自动进入条件：设置开启、已有视频、非未开播 / 无错误，并且当前不在小窗中；内嵌、窗口全屏、系统全屏都允许进入。Android 12+ 用 `setAutoEnterEnabled` 负责直接回桌面的平滑过渡，`onUserLeaveHint` / `onStop` 再兜底“先进多任务再回桌面”的路径（Activity 已停止时系统会拒绝，失败就按普通后台处理）。`pipJustExited` 防止关闭小窗后又立刻被拉起，息屏时不进入。
- 直播间 `dispose()` 必须先 `setAutoEnter(enabled: false)` 再释放平台实现：自动进入是 Activity 级状态，不在离开直播间时关闭，之后在首页或其它页面切后台也会被拉进画中画（窗口里显示的是普通页面）。
- 从画中画展开回应用时保持离开前的布局：系统全屏仍在全屏，内嵌仍在内嵌；`_displayMode` 不在小窗期间改变，展开后按当前布局重新落一次方向与沉浸式全屏，小窗期间不持有屏幕常亮。桌面端维持“小窗结束回到内嵌页面”的既有约定。
- Android `PictureInPictureParams` 使用直播流的 16:9 / 9:16 和视频区域 `sourceRectHint`，不添加自定义播放 / 暂停 action；小窗的关闭按钮由系统画中画提供，不能隐藏。
- 关闭小窗（系统 X）视为停止：暂停播放并停止 `PlaybackService`；展开小窗回应用则继续播放。判定靠画中画退出后的生命周期事件：画中画内部是 `inactive`，展开会回到 `resumed`，关闭会走到 `hidden` / `paused`；不要用固定延时猜，平台通道事件可能比生命周期晚到，此时 `lifecycleState` 已是 `resumed`，按展开处理。小窗期间锁屏不算关闭，仍按“后台继续播放”工作。
- 进入小窗后页面只渲染 `LiveMiniView`（视频 + 可选弹幕），弹幕字号与上下边距按窗口宽度缩放；`LiveVideoArea` 的 `pauseUponEnteringBackgroundMode` 同时参考 `miniWindowArmed`，避免进小窗时被 media_kit 暂停。
- 桌面迷你窗隐藏标题栏并置顶，拖动窗口用 `windowManager.startDragging`；鼠标进入窗口后才显示工具条，按钮为“播放/暂停、重新加载、放大、关闭”，按钮间距 10。“放大”恢复原窗口大小并把页面带回前台；“重新加载”调用 `LiveRoomViewModel.refresh()`。
- 桌面“关闭”只最小化窗口并保持小窗布局，等 `WindowListener.onWindowRestore` 触发后再恢复原尺寸、标题栏和置顶状态，最后通知页面切回内嵌布局。不要最小化后立刻 `setSize`：Windows 不会更新最小化窗口的恢复位置，任务栏恢复后会回到小窗尺寸导致页面错乱。
- 桌面端从窗口 / 系统全屏点小窗时，先退出全屏布局（系统全屏还要 `windowManager.setFullScreen(false)`）再缩小窗口，避免在全屏窗口上改尺寸和标题栏导致还原后样式错乱；退出小窗后统一回到直播间内嵌页面，不回到全屏。`DesktopMiniWindowPlatform.enter()` 也会兜底退出残留的系统全屏。
- 测试通过 `LiveRoomPage(miniWindowPlatform:)` 注入 `FakeLiveMiniWindowPlatform`。

## 数据与持久化

### Hive

- `DBService.instance.init()` 打开 4 个 box：`FollowUser`、`FollowUserTag`、`History`、`LocalStorage`。
- `lib/models/db/*.g.dart` 是提交在仓库里的 Hive 适配器，项目没有 build_runner / hive_ce_generator；改 `@HiveField` 后必须手改对应 `.g.dart`，否则读写会错位。
- `FollowUser` 字段：`id`、`roomId`、`siteId`、`userName`、`face`、`addTime`、`tag`（字段 6，默认“全部”）、`watchCount`（7）、`cover`（8）、`online`（9）、`roomTitle`（10）；`liveStatus` 和 `liveStartTime` 仅运行时使用，不写入 Hive。
- 平台把一次性房间号换成稳定房间号时，关注和历史会迁移；新旧 id 同时存在时保留新记录并合并关注时间、观看次数和标签，历史只删除旧记录。

### 初始化顺序

`lib/main.dart`：`WidgetsFlutterBinding.ensureInitialized` → `MediaKit.ensureInitialized` → 桌面 `windowManager.ensureInitialized` → `Hive.initFlutter` → `DBService.instance.init` → `DanmakuSettingsStore` → `HomeSettingsStore` → `ThemeSettingsStore` → `AutoExitSettingsStore` → `LiveRoomSettingsStore` → `BilibiliAccountService` → `DouyinAccountService` → `FollowService.instance.load`。

新增全局 store / box 必须同步 `test/test_helpers.dart`；新增 `ChangeNotifier` 服务还要注册进 `main.dart` 的 `MultiProvider` 和 `testApp`。

### 设置键

| Store | 键 |
| --- | --- |
| `ThemeSettingsStore` | `AppThemeColor`、`AppThemeMode`、`FrostedBars` |
| `HomeSettingsStore` | `HomeTabOrder`、`PlatformOrder` |
| `FollowService` | `FollowSortMode`、`FollowStatusConcurrency`、`FollowShowReplay` |
| `LiveRoomSettingsStore` | `LiveRoomHardwareDecode`、`LiveRoomCompatibilityMode`、`LiveRoomBackgroundPlayback`、`LiveRoomPipOnBackground`、`LiveRoomPipShowDanmaku`、`LiveRoomForceHttps`、`LiveRoomScaleMode`、`LiveRoomAutoFullScreen`、`LiveRoomQualityLevel`、`LiveRoomQualityLevelCellular`、`LiveRoomChatTextSize`、`LiveRoomChatTextGap`、`LiveRoomChatBubbleStyle`、`LiveRoomShieldKeywords` |
| `DanmakuSettingsStore` | `DanmuEnable`、`DanmuArea`、`DanmuOpacity`、`DanmuSize`、`DanmuFontWeight`、`DanmuSpeed`、`DanmuTopMargin`、`DanmuBottomMargin` |
| `AutoExitSettingsStore` | `AutoExitEnable`、`AutoExitDuration`、`RoomAutoExitDuration`（1～1439 分钟） |
| 其他 | `LiveRoomSidePanelWidth`、`BilibiliCookie`、`DouyinCookie` |

### 导入导出与局域网同步

- 数据管理导出原版格式的关注列表数组，也可选择附带配置、关注标签和账号 Cookie；完整备份带 `format: simple_live_backup` 和 `version`，导入时会校验格式、版本和字段类型。
- 配置白名单在 `AppConfigPackage`；配置和 Cookie 分别放在完整备份的 `config` 与 `account` 字段。
- 导入通过 `showImportModePanel` 底部面板选择合并或覆盖：完整备份保留多标签关系，原版数组只能写入第一个标签，无标签统一写“全部”；备份中没有关注或标签时，覆盖模式不会清空本机数据。
- 同名标签按标签名合并（`DBService.mergeFollowTag`），不同设备创建的同名标签不会重复；id 冲突时给远端标签重新分配 id。
- 局域网同步沿用原版 UDP `23235`、HTTP `23234` 和 `/sync/follow|tag|history|config`、`/sync/account/bilibili` 接口；同步配置和账号时，发送方需输入接收方页面显示的 4 位配对码。同步服务仅在局域网同步页面打开期间运行，退出页面即停止，双方需保持页面打开。
- 设备名在 Android / iOS 上用 `device_info_plus` 取机型 / 设备名（`Platform.localHostname` 在 Android 上固定返回 `localhost`），桌面端仍用系统主机名；服务启动时解析一次并缓存。
- 接收端写入成功后通过 `LanSyncService.receipts` 在同步页用 `AppToast.show` 提示收到的内容；一次同步会连续请求多个接口，服务里做 600ms 防抖合并成一条，避免多条轻提示互相顶掉，`stop()` 时要取消防抖并清空缓冲。
- 账号 Cookie 存在 `settingsBox` 的 `BilibiliCookie`、`DouyinCookie`，登录后注入对应站点。

## 构建与依赖
- 本项目明确申明Web 平台不可用。
- Flutter 版本由 `.fvmrc` 固定为 3.44.9，统一用 fvm：`fvm flutter pub get`、`fvm flutter run -d windows`、`fvm flutter analyze`、`fvm flutter test`。
- 单个测试文件：`fvm flutter test test/live_room_test.dart`；单个用例：`fvm flutter test test/live_room_test.dart --plain-name "follow tab switches the current room"`。
- 根目录 `fvm flutter analyze` 当前无问题；它按 `analysis_options.yaml` 排除了 `packages/**`，因此不会检查 core。改 core 后要单独跑 `fvm dart analyze packages/simple_live_core`，当前约有 23 条既有 info，属于基线而非新问题；core 没有测试目录。
- 根 `pubspec.yaml` 用 `dependency_overrides` 把 `dart_quickjs` 指向 `packages/dart_quickjs`，因为 core 的 `pubspec.yaml` 仍声明 GitHub 源。不要删这个 override，也不要在 core 目录单独 `pub get`（会访问 GitHub）。
- `pubspec.lock` 记录的是 `pub.flutter-io.cn` 镜像地址，属预期；发布工作流只在 CI 内替换成 pub.dev，不要手工批量改。
- 首次构建会通过 Dart hooks 编译 `packages/dart_quickjs/third_party/quickjs-ng` 的 C 源码（需要 C 工具链），耗时明显。该包依赖 `dart:ffi`。
- Windows / Android 的 `media_kit` 首次构建会拉取 libmpv：Windows 是 `build/windows/x64` 下的 mpv / ANGLE 压缩包，Android 是 `build/media_kit_libs_android_video/v1.1.7` 下的 jar。离线环境可从旧构建目录预置。
- `flutter_inappwebview` 的 Windows 构建需要 `nuget.exe`；`windows/CMakeLists.txt` 会优先使用 PATH 中的 nuget，缺失时自动下载到构建目录。
- Windows 安装包由 `windows/packaging/exe/setup.iss` 生成，`[Files]` 直接引用 `build/windows/x64/runner/Release`，安装后的可执行文件名是 `dart_simple_live.exe`（`BINARY_NAME`）。改 `BINARY_NAME` 或窗口标题时要同步改 `setup.iss` 和 `main.cpp` 的 `window.Create(L"...")`。
- 应用图标与上游项目保持一致：Android 用 `mipmap-anydpi-v26` 自适应图标 + 各密度 `ic_launcher*.webp`（不要再放同名 PNG，会因同名资源冲突导致打包失败），iOS / macOS 用整套 `AppIcon.appiconset`，Windows 为 `windows/runner/resources/app_icon.ico`，Linux 为 `linux/runner/resources/app_icon.png`。
- Linux 的 `app_icon.png` 由 `linux/CMakeLists.txt` 安装到 bundle 的 `data/icons/`，`my_application.cc` 的 `set_window_icon` 通过 `/proc/self/exe` 定位后设为窗口图标，因此重命名 / 移动 bundle 目录不影响。Wayland 没有窗口图标，GNOME 只会用已安装 `.desktop` 里的 `Icon=`，所以纯 tar.gz 解压运行在 Wayland 下看不到图标。
- `connectivity_plus` 的 Windows 源码含 UTF-8 字符，中文代码页下 MSVC 会报 C4819 并因 `/WX` 失败；`windows/CMakeLists.txt` 只为该插件加 `/utf-8`，不要删。
- `android/gradle.properties` 关闭了 `kotlin.incremental`，因为 Kotlin 增量缓存在 D 盘工程与 C 盘 pub cache 之间无法计算相对路径；不要随意打开。
- `flutter_inappwebview_android` 1.1.3 仍引用 `proguard-android.txt`，AGP 9 通过 `android.r8.proguardAndroidTxt.disallowed=false` 临时放行；插件升级后应移除该开关。
- Android release 签名读取 `android/key.properties`（模板见 `android/key.properties.example`，`storeFile` 相对 `android/app` 解析）；文件缺失时回退 debug 签名，`flutter run --release` 不受影响。密钥库和 `key.properties` 都被 `android/.gitignore` 忽略，不要提交。
- `window_manager` 只在桌面端使用，系统全屏 / 窗口恢复统一走 `LiveDisplayPlatform`；移动端使用 `SystemChrome` 的沉浸式模式。

## 测试

- 统一用 `test/test_helpers.dart`：`initTestHive()` 建临时 Hive 目录，`clearTestData()` 重置共享单例。
- widget 测试内的真实 Hive 写操作要放进 `tester.runAsync`，否则 fake async 下会挂起。
- 挂载页面时关掉副作用：`LiveRoomPage(..., trackVisit: false)`、`FollowPage(autoRefresh: false)`。热门 / 分区会发起真实网络请求，测试中用假 ViewModel（见 `test/widget_test.dart`）。
- 设备级集成测试在 `integration_test/`：`fvm flutter test integration_test/settings_flow_test.dart -d windows` 或 `-d emulator-5554`。它使用临时 Hive，不污染应用数据；Windows 分支会进入真实窗口全屏，Android 分支校验沉浸式系统 UI 的 viewPadding 变化。
- Linux 无头环境可用 `xvfb-run -a flutter test integration_test/settings_flow_test.dart -d linux`，需要 `libasound2-dev`、`libmpv-dev`、`mpv` 和 `xvfb`。Linux 分支会跳过真实 `VideoController` / `DanmakuScreen` 断言，视频组件属性由 Windows / Android 覆盖。
- `integration_test/live_stream_smoke_test.dart` 会真实拉取哔哩哔哩房间 6，依赖网络和直播状态，不要放进无网 CI。
- `integration_test/notch_test.dart` 在开启显示挖孔的模拟器 / 设备上校验直播间全屏控件是否避开安全区；没有挖孔的设备也能通过，但只有开启挖孔才能覆盖侧边 inset。
- `integration_test/live_room_orientation_test.dart` 在 Android 上验证双击进入 / 退出全屏，以及横屏流全屏旋转到横屏、竖屏流保持竖屏；依赖设备方向传感器。
- 设备级测试同一时间只跑一个设备；两个设备并发构建 / 安装会互相抢占，出现加载失败。

## CI 与发布

- `.github/workflows/release.yml` 由 `v*` tag 或手动触发，先解析 `pubspec.yaml` 版本，再跑 `flutter analyze`、`flutter test`、core analyze，最后构建 Android / iOS / macOS / Linux / Windows 产物并发布 GitHub Release。
- 发布 tag 必须等于 `pubspec.yaml` 的 `version` 去掉 `+build` 部分；tag 与版本不一致时 prepare job 会失败。
- 产物命名统一为 `SimpleLive-<版本>-<平台>[-架构].<扩展名>`：Android 按 ABI 拆分 3 个 APK，iOS 为未签名 IPA，macOS 为 DMG + ZIP，Linux 为 tar.gz，Windows 为便携 ZIP + `-windows-x64-setup.exe` 安装包。
- macOS 打包会从 Release 目录自动查找 `.app`，不依赖固定应用名；改 `PRODUCT_NAME` 不需要同步改工作流。
- Android 签名通过仓库 Secrets 注入：`KEYSTORE_BASE64`、`STORE_PASSWORD`、`KEY_PASSWORD`、`KEY_ALIAS`。
- Release 说明由 `git log` 在上一 tag 与当前 tag 之间自动生成。
- 发布前检查：版本号与 tag 一致、`fvm flutter analyze` 无问题、`fvm flutter test` 全绿、core analyze 无新增问题，必要时补跑设备级集成测试。
