import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/services.dart';

import 'alarm_bus.dart';

/// 原生闹钟通道。
///
/// 普通通知走 `flutter_local_notifications`，但「到点直接全屏」这件事它做不到：
/// 通知的 fullScreenIntent 只在锁屏/熄屏时生效，亮屏时系统只给一条横幅。
/// 所以闹钟模式改交系统闹钟服务（`AlarmManager.setAlarmClock`）——
/// 到点那一刻系统允许我方进程拉起界面，再由 AlarmReceiver 直接 startActivity。
class AlarmBridge {
  AlarmBridge._();

  static const MethodChannel _channel = MethodChannel(
    'com.shiji.trace.experience/diagnostics',
  );

  static bool _installed = false;

  /// 挂上「原生闹钟到点」的监听，App 启动时调一次。
  static void install() {
    if (_installed) return;
    _installed = true;
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'alarmFromNative') {
        final args =
            (call.arguments as Map?)?.cast<String, Object?>() ?? const {};
        AlarmBus.fire(
          AlarmRequest(
            nativeId: args['id'] as int?,
            token: args['token'] as String?,
            title: (args['title'] as String?) ?? '时迹',
            body: (args['body'] as String?) ?? '',
          ),
        );
      }
      return null;
    });
  }

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// 排一个真闹钟：到点系统会把 AlarmReceiver 叫醒。
  static Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    bool managed = false,
  }) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('scheduleAlarm', <String, Object?>{
        'id': id,
        'at': at.millisecondsSinceEpoch,
        'title': title,
        'body': body,
        'managed': managed,
      });
    } catch (_) {}
  }

  static Future<void> cancel(int id) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('cancelAlarm', <String, Object?>{
        'id': id,
      });
    } catch (_) {}
  }

  /// App 被闹钟拉起时，启动那一刻就要拿到标题和正文。
  static Future<AlarmRequest?> takePending() async {
    if (!supported) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('takePendingAlarm');
      final args = (raw as Map?)?.cast<String, Object?>();
      if (args == null) return null;
      final title = args['title'] as String?;
      final body = args['body'] as String?;
      if (title == null && body == null) return null;
      return AlarmRequest(nativeId: args['id'] as int?, token: args['token'] as String?, title: title ?? '时迹', body: body ?? '');
    } catch (_) {
      return null;
    }
  }

  static Future<void> dismiss(AlarmRequest request) async {
    if (!supported || request.token == null || request.nativeId == null) return;
    await _channel.invokeMethod<void>('dismissAlarmOccurrence', {
      'id': request.nativeId, 'token': request.token,
    });
  }

  static Future<bool> canDrawOverlays() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('canDrawOverlays') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openOverlaySettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openOverlaySettings');
    } catch (_) {}
  }
}
