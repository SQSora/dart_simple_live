import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:simple_live_app/app/app_input_mode.dart';
import 'package:simple_live_app/app/app_route_focus_observer.dart';
import 'package:simple_live_app/app/app_shortcuts.dart';
import 'package:simple_live_app/app/navigation.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/scroll_behavior.dart';
import 'package:simple_live_app/services/app_update_service.dart';
import 'package:simple_live_app/services/update_settings_store.dart';
import 'package:simple_live_app/widgets/update_available_dialog.dart';
import 'package:simple_live_app/modules/indexed/indexed_page.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/auto_exit_settings_store.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_app/services/follow_service.dart';
import 'package:simple_live_app/services/history_service.dart';
import 'package:simple_live_app/services/home_settings_store.dart';
import 'package:simple_live_app/services/live_room_settings_store.dart';
import 'package:simple_live_app/services/theme_settings_store.dart';
import 'package:simple_live_app/widgets/app_focus_indicator.dart';
import 'package:simple_live_core/simple_live_core.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppInputModeTracker.instance.init();
  MediaKit.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
  }
  await Hive.initFlutter();
  await DBService.instance.init();
  await DanmakuSettingsStore.instance.init(DBService.instance.settingsBox);
  await HomeSettingsStore.instance.init(DBService.instance.settingsBox);
  await ThemeSettingsStore.instance.init(DBService.instance.settingsBox);
  await AutoExitSettingsStore.instance.init(DBService.instance.settingsBox);
  await LiveRoomSettingsStore.instance.init(DBService.instance.settingsBox);
  await UpdateSettingsStore.instance.init(DBService.instance.settingsBox);
  await BilibiliAccountService.instance.init(DBService.instance.settingsBox);
  await DouyinAccountService.instance.init(DBService.instance.settingsBox);
  FollowService.instance.load();
  CoreLog.enableLog = kDebugMode;
  CoreLog.requestLogType = RequestLogType.short;
  CoreLog.onPrintLog = (level, message) => Log.logPrint(message);
  runApp(const MyApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!UpdateSettingsStore.instance.autoCheck) {
      return;
    }
    unawaited(_checkUpdatesOnStartup());
  });
}

Future<void> _checkUpdatesOnStartup() async {
  try {
    final result = await AppUpdateService.instance.checkForUpdate();
    if (!result.hasUpdate) {
      return;
    }
    final context = appNavigatorKey.currentContext;
    if (context == null || !context.mounted) {
      return;
    }
    await showUpdateAvailableDialog(context, result);
  } catch (_) {
    // 自动检查失败时保持静默，不打扰正常使用。
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: FollowService.instance),
        ChangeNotifierProvider.value(value: HistoryService.instance),
        ChangeNotifierProvider.value(value: HomeSettingsStore.instance),
        ChangeNotifierProvider.value(value: ThemeSettingsStore.instance),
        ChangeNotifierProvider.value(value: AutoExitSettingsStore.instance),
        ChangeNotifierProvider.value(value: LiveRoomSettingsStore.instance),
        ChangeNotifierProvider.value(value: UpdateSettingsStore.instance),
        ChangeNotifierProvider.value(value: BilibiliAccountService.instance),
        ChangeNotifierProvider.value(value: DouyinAccountService.instance),
      ],
      child: Consumer<ThemeSettingsStore>(
        builder: (context, themeSettings, _) {
          return MaterialApp(
            title: "Simple Live",
            navigatorKey: appNavigatorKey,
            navigatorObservers: [AppRouteFocusObserver()],
            theme: AppStyle.lightTheme(themeSettings.seedColor),
            darkTheme: AppStyle.darkTheme(themeSettings.seedColor),
            themeMode: themeSettings.themeMode,
            locale: const Locale("zh", "CN"),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale("zh", "CN")],
            scrollBehavior: const AppScrollBehavior(),
            builder: (context, child) {
              final mediaQuery = MediaQuery.of(context);
              return MediaQuery(
                data: mediaQuery.copyWith(
                  textScaler: mediaQuery.textScaler.clamp(
                    minScaleFactor: 1.0,
                    maxScaleFactor: 1.2,
                  ),
                ),
                child: AppShortcuts(child: AppFocusIndicator(child: child!)),
              );
            },
            home: const IndexedPage(),
            debugShowCheckedModeBanner: false,
          );
        },
      ),
    );
  }
}
