import 'models.dart';

/// Standard 10-section timetable used by most Chinese universities.
class SectionTime {
  const SectionTime(
    this.section,
    this.startHour,
    this.startMinute,
    this.endHour,
    this.endMinute,
  );

  final int section;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;

  String get startLabel =>
      '${startHour.toString().padLeft(2, '0')}:${startMinute.toString().padLeft(2, '0')}';
  String get endLabel =>
      '${endHour.toString().padLeft(2, '0')}:${endMinute.toString().padLeft(2, '0')}';
}

const List<SectionTime> kSectionTimes = <SectionTime>[
  SectionTime(1, 8, 0, 8, 45),
  SectionTime(2, 8, 55, 9, 40),
  SectionTime(3, 10, 0, 10, 45),
  SectionTime(4, 10, 55, 11, 40),
  SectionTime(5, 14, 0, 14, 45),
  SectionTime(6, 14, 55, 15, 40),
  SectionTime(7, 16, 0, 16, 45),
  SectionTime(8, 16, 55, 17, 40),
  SectionTime(9, 19, 0, 19, 45),
  SectionTime(10, 19, 55, 20, 40),
];

/// 用户自定义的上课时间（节次 -> [开始小时, 开始分钟, 结束小时, 结束分钟]）。
/// 每个学校作息不同，这里允许整体覆盖 `kSectionTimes`。
final Map<int, List<int>> sectionTimeOverrides = <int, List<int>>{};

SectionTime sectionTime(int section) {
  final custom = sectionTimeOverrides[section];
  if (custom != null && custom.length == 4) {
    return SectionTime(section, custom[0], custom[1], custom[2], custom[3]);
  }
  final idx = (section - 1).clamp(0, kSectionTimes.length - 1);
  return kSectionTimes[idx];
}

/// 当前生效的一节课时间（含用户自定义）。
SectionTime effectiveSectionTime(int section) => sectionTime(section);

const List<String> kWeekdayLabels = <String>['一', '二', '三', '四', '五', '六', '日'];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime mondayOf(DateTime d) {
  final day = dateOnly(d);
  return day.subtract(Duration(days: day.weekday - 1));
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Week number (1-based) of [date] relative to [semesterStart].
int weekNumberOf(DateTime date, DateTime? semesterStart) {
  if (semesterStart == null) return 1;
  final start = mondayOf(semesterStart);
  final diff = mondayOf(date).difference(start).inDays;
  return (diff ~/ 7) + 1;
}

String semesterWeekLabel(int week, AppSettings settings) {
  if (settings.semesterStart == null) return '待设置学期';
  if (week < 1) return '尚未开学';
  if (week > settings.totalWeeks) return '学期已结束';
  return '第 $week 周';
}

class CourseSession {
  CourseSession({
    required this.course,
    required this.date,
    required this.start,
    required this.end,
    this.isAdjusted = false,
    this.overrideLabel = '',
  });

  final Course course;
  final DateTime date;
  final DateTime start;
  final DateTime end;
  final bool isAdjusted;
  final String overrideLabel;
}

class CourseEngine {
  CourseEngine({
    required this.courses,
    required this.settings,
    required this.overrides,
  });

  final List<Course> courses;
  final AppSettings settings;
  final List<DayOverride> overrides;

  DayOverride? overrideFor(DateTime date) {
    for (final o in overrides) {
      if (sameDay(o.date, date)) return o;
    }
    return null;
  }

  /// Effective weekday schedule for [date]; null when the day is a holiday.
  int? effectiveWeekday(DateTime date) {
    final o = overrideFor(date);
    if (o == null) return date.weekday;
    if (o.kind == DayOverrideKind.holiday) return null;
    return o.followsWeekday ?? date.weekday;
  }

  List<CourseSession> sessionsOn(DateTime date) {
    final weekday = effectiveWeekday(date);
    if (weekday == null) return const <CourseSession>[];
    final week = weekNumberOf(date, settings.semesterStart);
    if (settings.semesterStart != null &&
        (week < 1 || week > settings.totalWeeks)) {
      return const <CourseSession>[];
    }
    final o = overrideFor(date);
    final day = dateOnly(date);
    final result = <CourseSession>[];
    for (final course in courses) {
      if (course.weekday != weekday) continue;
      if (!course.meetsInWeek(week)) continue;
      final start = sectionTime(course.startSection);
      final end = sectionTime(course.endSection);
      result.add(
        CourseSession(
          course: course,
          date: day,
          start: DateTime(
            day.year,
            day.month,
            day.day,
            start.startHour,
            start.startMinute,
          ),
          end: DateTime(
            day.year,
            day.month,
            day.day,
            end.endHour,
            end.endMinute,
          ),
          isAdjusted: o != null && o.kind == DayOverrideKind.makeup,
          overrideLabel: o?.label ?? '',
        ),
      );
    }
    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }

  List<CourseSession> sessionsInWeek(DateTime anyDayInWeek) {
    final monday = mondayOf(anyDayInWeek);
    final out = <CourseSession>[];
    for (var i = 0; i < 7; i++) {
      out.addAll(sessionsOn(monday.add(Duration(days: i))));
    }
    return out;
  }

  /// Upcoming sessions starting from [from], looking [days] ahead.
  List<CourseSession> upcoming(DateTime from, {int days = 14}) {
    final out = <CourseSession>[];
    for (var i = 0; i < days; i++) {
      out.addAll(sessionsOn(dateOnly(from).add(Duration(days: i))));
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out.where((s) => s.end.isAfter(from)).toList();
  }
}
