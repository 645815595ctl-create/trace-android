import 'package:lunar/lunar.dart';

import '../data/calendar_models.dart';

/// Runs in a worker isolate so a year's lunar calculations never block gestures.
List<Map<String, String>> buildGreetingSchedule(Map<String, String> request) {
  final now = DateTime.parse(request['now']!);
  final birthday = DateTime.tryParse(request['birthday'] ?? '');
  final result = <Map<String, String>>[];
  for (var i = 0; i < 367; i++) {
    final day = DateTime(now.year, now.month, now.day + i, 9);
    if (!day.isAfter(now)) continue;
    final message = CalendarAlmanac.greeting(day, request['name']!, birthday);
    if (message != null)
      result.add({'at': day.toIso8601String(), 'message': message});
  }
  return result;
}

class CalendarAlmanac {
  CalendarAlmanac(DateTime day) : solar = Solar.fromDate(day);
  final Solar solar;
  late final Lunar lunar = solar.getLunar();
  String get lunarLabel =>
      '${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}';
  late final String solarTerm = lunar.getJieQi();
  late final List<String> festivals =
      {...solar.getFestivals(), ...lunar.getFestivals()}.toList();
  String get shortLabel =>
      festivals.firstOrNull ??
      (solarTerm.isNotEmpty ? solarTerm : lunar.getDayInChinese());

  static bool birthdayOn(DateTime day, DateTime birthday) {
    final leap = DateTime(day.year, 3, 0).day == 29;
    final targetDay = birthday.month == 2 && birthday.day == 29 && !leap
        ? 28
        : birthday.day;
    return day.month == birthday.month && day.day == targetDay;
  }

  static String? greeting(DateTime day, String name, DateTime? birthday) {
    final who = name.isEmpty ? '同学' : name;
    if (birthday != null && birthdayOn(day, birthday))
      return '$who，今天是你的生日，祝你生日快乐！';
    if (day.month == 12 && day.day == 31)
      return '$who，感谢这一年的认真生活。愿明年的你，继续自在生长。';
    if (day.month == 1 && day.day == 1) return '$who，新年快乐！新的一页，慢慢写。';
    final festivals = CalendarAlmanac(day).festivals;
    const happy = {'春节', '元宵节', '端午节', '七夕节', '中秋节', '重阳节', '除夕'};
    for (final festival in festivals) {
      if (happy.contains(festival)) return '$who，今天是$festival，愿你平安、自在、与喜欢的人相伴。';
    }
    return null;
  }

  static String shareText(DayRecord record, DateTime today) {
    if (record.kind == DayRecordKind.habit) {
      return '${record.title}\n累计打卡 ${record.checkedDayCount} 天，当前连续 ${record.streak(today)} 天。\n每一个认真坚持的今天，都有意义。';
    }
    final days = record.elapsedDays(today);
    return days > 0
        ? '${record.title}\n这是我们记录的第 $days 天。'
        : '${record.title}\n还有 ${1 - days} 天，期待这一天。';
  }
}
