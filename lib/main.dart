import 'package:flutter/material.dart';

import 'app.dart';
import 'ui/widgets/optical_glass.dart';
import 'data/store.dart';
import 'services/alarm_bridge.dart';
import 'services/notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final optics = OpticalGlass.prepare();
  final notifications = LocalNotificationService();
  final store = AppStore(notifications: notifications);

  // Loading handles scheduling. Permission prompts require a user action.
  await store.load();
  await optics;
  AlarmBridge.install();

  // 只有「闹钟点击」这种真正带痕迹的入口才弹全屏；正常打开 App 不弹，见 MainActivity.onNewIntent。

  runApp(TraceApp(store: store));
}
