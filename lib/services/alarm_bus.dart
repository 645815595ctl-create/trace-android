import 'package:flutter/foundation.dart';

/// 一次「现在要提醒你」的请求。闹钟模式会用它拉起全屏闹钟界面。
class AlarmRequest {
  const AlarmRequest({
    required this.title,
    required this.body,
    this.reminderId,
    this.nativeId,
    this.token,
    this.sound = true,
  });

  final int? nativeId;
  final String? token;
  final String title;
  final String body;
  final String? reminderId;
  final bool sound;
}

/// 通知 → UI 的单向事件总线。
///
/// 通知被点击（或全屏意图把 App 拉到前台）时，[LocalNotificationService]
/// 会把载荷丢进来；`TraceApp` 监听它并推入全屏闹钟页。
class AlarmBus {
  AlarmBus._();

  static final ValueNotifier<AlarmRequest?> current = ValueNotifier<AlarmRequest?>(null);

  static void fire(AlarmRequest request) {
    current.value = request;
  }

  static void clear() {
    current.value = null;
  }
}
