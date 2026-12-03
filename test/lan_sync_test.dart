import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/services/data_package_service.dart';
import 'package:simple_live_app/services/lan_sync_service.dart';

void main() {
  test('config synchronization requires a pairing code', () async {
    const device = LanSyncDevice(
      id: "test-device",
      name: "测试设备",
      address: "127.0.0.1",
      port: 1,
      type: "windows",
    );
    const package = AppDataPackage(config: {"theme": 1});

    await expectLater(
      LanSyncService.instance.sendData(device, package, overlay: false),
      throwsA(isA<Exception>()),
    );
  });
}
