import 'package:flutter/services.dart';

/// 全屏闹钟要真的响、真的震：音频与振动交给系统，Flutter 只管画。
class AlarmRing {
  AlarmRing._();

  static const MethodChannel _channel = MethodChannel('com.shiji.trace.experience/diagnostics');

  static Future<void> start({bool sound = true}) async {
    try {
      await _channel.invokeMethod<void>('ringStart', <String, Object>{'sound': sound});
    } catch (_) {
      // 桌面/网页没有这条通道，静默降级。
    }
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('ringStop');
    } catch (_) {}
  }
}
