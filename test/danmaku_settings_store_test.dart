import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/services/danmaku_settings_store.dart';

void main() {
  late Box box;

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp("simple_live_hive_test");
    Hive.init(dir.path);
    box = await Hive.openBox("LocalStorage");
  });

  tearDownAll(() async {
    await Hive.close();
  });

  test("danmaku settings persist and reload", () async {
    final store = DanmakuSettingsStore();
    await store.init(box);

    expect(store.enabled, isTrue);
    expect(store.area, 0.8);
    expect(store.opacity, 1.0);
    expect(store.fontSize, 16);
    expect(store.fontWeight, 4);
    expect(store.duration, 10);

    store.setEnabled(false);
    store.setArea(0.5);
    store.setOpacity(0.8);
    store.setFontSize(21);
    store.setFontWeight(3);
    store.setDuration(8);
    store.setTopMargin(4);
    store.setBottomMargin(8);
    await box.flush();

    final reloaded = DanmakuSettingsStore();
    await reloaded.init(box);

    expect(reloaded.enabled, isFalse);
    expect(reloaded.area, 0.5);
    expect(reloaded.opacity, 0.8);
    expect(reloaded.fontSize, 21);
    expect(reloaded.fontWeight, 3);
    expect(reloaded.duration, 8);
    expect(reloaded.topMargin, 4);
    expect(reloaded.bottomMargin, 8);
  });
}
