import 'dart:io';

import 'package:flutter/services.dart';

/// 普通提醒的原生投递通道。
///
/// 为什么不用 `flutter_local_notifications` 定时投递：
/// 它靠「系统广播叫醒 App 进程 → 进程里再投递通知」这条链路，国产 ROM（MIUI / HyperOS）
/// 默认限制后台广播与后台启动，App 不在前台时链路会被掐断 ——
/// 表现就是「App 里能看到提醒，一退出 App 就再也收不到」。
///
/// 这里换成本质上更可靠的唤醒方式：`AlarmManager.setAlarmClock`（系统按闹钟对待，
/// Doze 与后台限制都不拦），到点由 `ReminderReceiver` 只投递一条普通通知
/// （横幅 + 提示音 + 锁屏可见，不抢屏幕、不响闹钟声）。
/// 闹钟模式仍走 [AlarmBridge]，两条路径互不影响。
class NotificationBridge {
  NotificationBridge._();

  static const MethodChannel _channel = MethodChannel(
    'com.shiji.trace.experience/diagnostics',
  );

  static bool get supported => Platform.isAndroid;

  static Future<bool> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    bool managed = false,
  }) async {
    if (!supported) return false;
    try {
      await _channel.invokeMethod<void>(
        'scheduleNotification',
        <String, Object?>{
          'id': id,
          'at': at.millisecondsSinceEpoch,
          'title': title,
          'body': body,
          'managed': managed,
        },
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelManaged(Set<int> knownIds) async {
    if (!supported) return;
    await _channel.invokeMethod<void>('cancelManagedAlerts', {
      'knownIds': knownIds.toList(),
    });
  }

  static Future<void> cancel(int id) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('cancelNotification', <String, Object?>{
        'id': id,
      });
    } catch (_) {}
  }

  /// 立刻投递一条普通通知。用于设置页的「5 秒后测试通知」与通知体检，
  /// 保证测试走的是真实到点时会走的那条通道。
  static Future<bool> postNow({
    required String title,
    required String body,
    int id = 880001,
  }) async {
    if (!supported) return false;
    try {
      await _channel.invokeMethod<void>(
        'postNotificationNow',
        <String, Object?>{'id': id, 'title': title, 'body': body},
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
