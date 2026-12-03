import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/modules/mine/account/account_page.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_qr_login_page.dart';
import 'package:simple_live_app/modules/mine/account/bilibili/bilibili_qr_login_view_model.dart';
import 'package:simple_live_app/services/bilibili_account_api.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/services/db_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';
import 'package:simple_live_core/simple_live_core.dart';

import 'test_helpers.dart';

class FakeBilibiliAccountApi implements BilibiliAccountApi {
  BilibiliQrCode qrCode = const BilibiliQrCode(
    url: "https://example.com/qr",
    key: "qr-key",
  );
  BilibiliQrPollResult pollResult = const BilibiliQrPollResult(
    status: BilibiliQrPollStatus.unscanned,
  );
  BilibiliAccountInfo userInfo = const BilibiliAccountInfo(
    uid: 42,
    name: "测试用户",
  );
  BilibiliAccountException? userInfoError;

  int createCalls = 0;
  int pollCalls = 0;
  int userInfoCalls = 0;

  @override
  Future<BilibiliQrCode> createQrCode() async {
    createCalls += 1;
    return qrCode;
  }

  @override
  Future<BilibiliQrPollResult> pollQrCode(String key) async {
    pollCalls += 1;
    return pollResult;
  }

  @override
  Future<BilibiliAccountInfo> fetchUserInfo(String cookie) async {
    userInfoCalls += 1;
    final error = userInfoError;
    if (error != null) {
      throw error;
    }
    return userInfo;
  }
}

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  setUp(() async {
    await clearTestData();
  });

  tearDownAll(() async {
    await closeTestHive();
  });

  test("bilibili account persists cookie and binds to site", () async {
    final service = BilibiliAccountService.instance;
    await service.init(DBService.instance.settingsBox, refresh: false);
    await service.setCookie("SESSDATA=abc; bili_jct=xyz");
    await service.applyUserInfo(
      const BilibiliAccountInfo(uid: 123, name: "测试用户"),
    );

    final site = Sites.allSites[Constant.kBiliBili]!.liveSite as BiliBiliSite;
    expect(service.logined, isTrue);
    expect(site.cookie, contains("SESSDATA=abc"));
    expect(site.userId, 123);

    await service.init(DBService.instance.settingsBox, refresh: false);
    expect(service.userName, "测试用户");
    expect(service.uid, 123);
    expect(service.cookie, contains("SESSDATA=abc"));

    await service.logout(clearWebCookies: false);
    expect(service.logined, isFalse);
    expect(site.cookie, isEmpty);
    expect(site.userId, 0);
  });

  test("bilibili account clears login when cookie expires", () async {
    final service = BilibiliAccountService.instance;
    final api = FakeBilibiliAccountApi()
      ..userInfoError = const BilibiliAccountException(
        "登录已失效",
        code: -101,
        authFailed: true,
      );
    await service.init(DBService.instance.settingsBox, refresh: false);
    await service.setCookie("SESSDATA=expired");

    await service.refreshUserInfo(api: api);

    expect(service.logined, isFalse);
    expect(service.lastError, "登录已失效");
    expect(service.cookie, isEmpty);
  });

  test("bilibili login tip setting persists", () async {
    final service = BilibiliAccountService.instance;
    await service.init(DBService.instance.settingsBox, refresh: false);
    expect(service.loginTipEnabled, isTrue);

    await service.setLoginTipEnabled(false);
    await service.init(DBService.instance.settingsBox, refresh: false);
    expect(service.loginTipEnabled, isFalse);
  });

  test("douyin account persists cookie and binds to site", () async {
    final service = DouyinAccountService.instance;
    await service.init(DBService.instance.settingsBox);
    await service.setCookie("ttwid=test");

    final site = Sites.allSites[Constant.kDouyin]!.liveSite as DouyinSite;
    expect(service.hasCookie, isTrue);
    expect(site.cookie, "ttwid=test");

    await service.init(DBService.instance.settingsBox);
    expect(service.cookie, "ttwid=test");

    await service.clearCookie();
    expect(service.hasCookie, isFalse);
    expect(site.cookie, isEmpty);
  });

  test(
    "lan sync package only includes bilibili account when selected",
    () async {
      final service = BilibiliAccountService.instance;
      await service.init(DBService.instance.settingsBox, refresh: false);
      await service.setCookie("SESSDATA=abc");

      final selected = AppDataPackage.fromLocal(
        selection: const DataSelection(
          follows: false,
          tags: false,
          histories: false,
          bilibiliAccount: true,
        ),
      );
      expect(selected.bilibiliCookie, "SESSDATA=abc");

      final defaultPackage = AppDataPackage.fromLocal();
      expect(defaultPackage.bilibiliCookie, isEmpty);
    },
  );

  test("qr login view model handles scanned, expired and success", () async {
    final service = BilibiliAccountService.instance;
    await service.init(DBService.instance.settingsBox, refresh: false);
    final api = FakeBilibiliAccountApi();
    final viewModel = BilibiliQrLoginViewModel(
      api: api,
      accountService: service,
      autoPoll: false,
    );

    await viewModel.load();
    expect(viewModel.status, BilibiliQrLoginStatus.unscanned);
    expect(viewModel.qrUrl, "https://example.com/qr");

    api.pollResult = const BilibiliQrPollResult(
      status: BilibiliQrPollStatus.scanned,
    );
    await viewModel.poll();
    expect(viewModel.status, BilibiliQrLoginStatus.scanned);

    api.pollResult = const BilibiliQrPollResult(
      status: BilibiliQrPollStatus.expired,
    );
    await viewModel.poll();
    expect(viewModel.status, BilibiliQrLoginStatus.expired);

    api.pollResult = const BilibiliQrPollResult(
      status: BilibiliQrPollStatus.success,
      cookie: "SESSDATA=qr-cookie",
    );
    await viewModel.poll();
    expect(viewModel.status, BilibiliQrLoginStatus.success);
    expect(service.cookie, "SESSDATA=qr-cookie");
    expect(api.userInfoCalls, 1);

    viewModel.dispose();
  });

  test("qr login cookie url decodes percent-encoded values", () {
    final api = BilibiliHttpAccountApi();
    final cookie = api.cookieFromUrl(
      "https://passport.biligame.com/crossDomain"
      "?SESSDATA=abc%2Cdef&bili_jct=token&other=ignored",
    );
    expect(cookie, "SESSDATA=abc,def; bili_jct=token");
  });

  testWidgets("qr login page renders a qr code", (tester) async {
    final service = BilibiliAccountService.instance;
    await service.init(DBService.instance.settingsBox, refresh: false);
    final api = FakeBilibiliAccountApi();

    await tester.pumpWidget(
      testApp(
        BilibiliQrLoginPage(api: api, accountService: service, autoPoll: false),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text("请使用哔哩哔哩手机客户端扫描二维码登录"), findsOneWidget);
  });

  testWidgets("account page shows platforms and douyin config", (tester) async {
    await tester.pumpWidget(testApp(const AccountPage(autoRefresh: false)));
    await tester.pump();

    expect(find.text("哔哩哔哩"), findsOneWidget);
    expect(find.text("斗鱼直播"), findsOneWidget);
    expect(find.text("虎牙直播"), findsOneWidget);
    expect(find.text("抖音直播"), findsOneWidget);
    expect(find.text("未登录"), findsOneWidget);
    expect(find.text("无需登录"), findsNWidgets(2));
    expect(find.text("使用默认 ttwid"), findsOneWidget);
    expect(find.byType(CircleAvatar), findsNothing);

    await tester.tap(find.text("抖音直播"));
    await tester.pumpAndSettle();
    expect(find.text("配置抖音 ttwid"), findsOneWidget);

    await tester.tap(find.text("取消"));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets("account page refreshes a logged in account after build", (
    tester,
  ) async {
    final api = FakeBilibiliAccountApi();
    // 不绑定 Hive box，避免 post-frame 刷新在 fake async 中触发真实写入。
    final service = BilibiliAccountService(api: api)
      ..cookie = "SESSDATA=abc"
      ..logined = true
      ..userName = "已登录用户";

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: service),
          ChangeNotifierProvider.value(value: DouyinAccountService.instance),
        ],
        child: const MaterialApp(home: AccountPage()),
      ),
    );
    expect(tester.takeException(), isNull);

    await tester.pump();
    expect(api.userInfoCalls, 1);
    expect(find.text("测试用户"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("account page shows bilibili login methods", (tester) async {
    await tester.pumpWidget(testApp(const AccountPage(autoRefresh: false)));
    await tester.pump();

    await tester.tap(find.text("哔哩哔哩"));
    await tester.pumpAndSettle();

    expect(find.text("扫码登录"), findsOneWidget);
    expect(find.text("Cookie 登录"), findsOneWidget);
    expect(find.text("Web 登录"), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
