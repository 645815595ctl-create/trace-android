import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 提醒能不能按时响，取决于系统里几个分散的开关。
/// 这里把它们汇总成一张体检表，并允许一键跳到对应的系统设置页。
class DeviceDiagnostics {
  static const MethodChannel _channel = MethodChannel('com.shiji.trace.experience/diagnostics');

  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<Map<String, Object?>?> snapshot() async {
    if (!_android) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('snapshot');
      return raw;
    } catch (error) {
      debugPrint('diagnostics failed: ${error.runtimeType}');
      return null;
    }
  }

  static Future<void> openNotificationSettings() => _invoke('openNotificationSettings');

  static Future<void> openExactAlarmSettings() => _invoke('openExactAlarmSettings');

  static Future<void> openFullScreenIntentSettings() => _invoke('openFullScreenIntentSettings');

  static Future<void> openBatterySettings() => _invoke('openBatterySettings');

  static Future<void> openAppSettings() => _invoke('openAppSettings');

  /// 直接跳到「某个通知类别」的系统页 —— 悬浮通知、声音、锁屏样式都在那一页里。
  static Future<void> openChannelSettings(String channelId) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<bool>('openChannelSettings', <String, Object?>{
        'channelId': channelId,
      });
    } catch (error) {
      debugPrint('openChannelSettings failed: ${error.runtimeType}');
    }
  }

  /// 读某个通知类别的真实状态：重要级、有没有声音/振动、是否被彻底关掉。
  static Future<Map<String, Object?>?> channelInfo(String channelId) async {
    if (!_android) return null;
    try {
      return await _channel.invokeMapMethod<String, Object?>('channelInfo', <String, Object?>{
        'channelId': channelId,
      });
    } catch (error) {
      debugPrint('channelInfo failed: ${error.runtimeType}');
      return null;
    }
  }

  /// 请求「显示在其他应用上层」——有它才能在别的 App 上方弹自家横幅。
  static Future<void> openOverlaySettings() => _invoke('openOverlaySettings');

  static Future<void> _invoke(String method) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<bool>(method);
    } catch (error) {
      debugPrint('$method failed: ${error.runtimeType}');
    }
  }
}
