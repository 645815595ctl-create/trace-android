import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/calendar_models.dart';

class CalendarBridge {
  static const _channel = MethodChannel('com.shiji.trace.experience/calendar');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static Future<List<SystemCalendarEntry>> readVisibleCalendars() async {
    if (!supported) throw UnsupportedError('当前平台暂不支持导入系统日历');
    final result = await _channel.invokeListMethod<Object?>(
      'readVisibleEvents',
    );
    return [
      for (final row in result ?? [])
        SystemCalendarEntry.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }
}
