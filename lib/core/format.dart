import '../data/schedule.dart';

const List<String> kWeekdayFull = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

String two(int n) => n.toString().padLeft(2, '0');

String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

String md(DateTime d) => '${d.month}月${d.day}日';

String ymd(DateTime d) => '${d.year}年${d.month}月${d.day}日';

String weekdayLabel(DateTime d) => kWeekdayFull[d.weekday - 1];

String isoDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String greeting(int hour) {
  if (hour < 5) return '夜深了';
  if (hour < 9) return '早上好';
  if (hour < 11) return '上午好';
  if (hour < 13) return '中午好';
  if (hour < 18) return '下午好';
  if (hour < 23) return '晚上好';
  return '夜深了';
}

String relativeDay(DateTime d, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final target = dateOnly(d);
  final diff = target.difference(today).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  if (diff == -1) return '昨天';
  if (diff == 2) return '后天';
  if (diff == -2) return '前天';
  if (target.year != today.year) return '${target.year}年${target.month}月${target.day}日';
  return '${target.month}月${target.day}日';
}

String friendlyTime(DateTime d, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(d);
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 6 && sameDay(d, current)) return '${diff.inHours} 小时前';
  if (sameDay(d, current)) return '今天 ${hm(d)}';
  if (sameDay(d, current.subtract(const Duration(days: 1)))) return '昨天 ${hm(d)}';
  if (diff.inDays < 7) return '${weekdayLabel(d)} ${hm(d)}';
  return '${md(d)} ${hm(d)}';
}

String durationLabel(Duration d) {
  if (d.isNegative) return '已开始';
  if (d.inMinutes < 60) return '${d.inMinutes} 分钟';
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  return minutes == 0 ? '$hours 小时' : '$hours 小时 $minutes 分';
}

String weekRangeLabel(DateTime anyDayInWeek) {
  final monday = mondayOf(anyDayInWeek);
  final sunday = monday.add(const Duration(days: 6));
  if (monday.month == sunday.month) {
    return '${monday.month}月${monday.day}日 - ${sunday.day}日';
  }
  return '${monday.month}月${monday.day}日 - ${sunday.month}月${sunday.day}日';
}

String monthLabel(DateTime d) => '${d.year}年${d.month}月';

String sectionRangeLabel(int start, int end) =>
    start == end ? '第 ${start} 节' : '第 $start-$end 节';

String courseTimeLabel(int start, int end) {
  final s = sectionTime(start);
  final e = sectionTime(end);
  return '${s.startLabel} - ${e.endLabel}';
}
