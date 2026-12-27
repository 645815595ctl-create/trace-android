import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/notifications.dart';
import 'models.dart';
import 'schedule.dart';
import 'calendar_models.dart';
import '../core/calendar_engine.dart';

/// App data lives in one local JSON document. Drafts have separate slots.
class AppStore extends ChangeNotifier {
  AppStore({NotificationService? notifications})
    : notifications = notifications ?? NoopNotificationService();

  static const String _storageKey = 'trace_data_v1';
  static const String _draftKey = 'trace_moment_draft_v1';

  final NotificationService notifications;

  bool ready = false;
  bool storageUnavailable = false;
  List<ReminderItem> reminders = <ReminderItem>[];
  List<ReminderList> lists = _inboxOnly();
  List<Course> courses = <Course>[];
  List<Moment> moments = <Moment>[];
  List<DayOverride> overrides = <DayOverride>[];
  AppSettings settings = AppSettings();
  List<DayRecord> dayRecords = [];
  List<SystemCalendarEntry> calendarEntries = [];

  CourseEngine get engine =>
      CourseEngine(courses: courses, settings: settings, overrides: overrides);

  DateTime get today => dateOnly(DateTime.now());
  int get currentWeek => weekNumberOf(DateTime.now(), settings.semesterStart);
  bool get isOddWeek => currentWeek.isOdd;

  List<CourseSession> get todaySessions => engine.sessionsOn(DateTime.now());

  List<CourseSession> get upcomingSessions =>
      engine.upcoming(DateTime.now(), days: 21);

  List<ReminderItem> remindersOn(DateTime day) {
    final out = reminders.where((r) {
      if (r.isCourse) return false;
      return sameDay(r.dueAt, day);
    }).toList()..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return out;
  }

  List<ReminderItem> get todayReminders => remindersOn(DateTime.now());

  List<ReminderItem> get upcomingReminders {
    final now = DateTime.now();
    final horizon = now.add(const Duration(days: 7));
    final out =
        reminders
            .where(
              (r) =>
                  !r.isCourse &&
                  !r.done &&
                  r.dueAt.isAfter(now) &&
                  r.dueAt.isBefore(horizon),
            )
            .toList()
          ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return out;
  }

  List<Moment> get sortedMoments {
    final out = List<Moment>.from(moments)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  static List<ReminderList> _inboxOnly() => [
    ReminderList(id: 'inbox', name: '收件箱', icon: 'inbox'),
  ];

  ReminderList listById(String id) =>
      lists.firstWhere((l) => l.id == id, orElse: () => lists.first);

  // ---------------------------------------------------------------- lifecycle

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        _hydrate(jsonDecode(raw) as Map<String, dynamic>);
      } else {
        _hydrate(const <String, dynamic>{});
        await _persistNow();
      }
    } catch (error) {
      debugPrint('store load failed: ${error.runtimeType}');
      storageUnavailable = true;
      ready = true;
      notifyListeners();
      return;
    }
    storageUnavailable = false;
    _applySectionTimes();
    ready = true;
    notifyListeners();
    unawaited(rescheduleAll());
  }

  void _hydrate(Map<String, dynamic> json) {
    reminders = (json['reminders'] as List? ?? const [])
        .map((e) => ReminderItem.fromJson(e as Map<String, dynamic>))
        .toList();
    lists = (json['lists'] as List? ?? const [])
        .map((e) => ReminderList.fromJson(e as Map<String, dynamic>))
        .toList();
    courses = (json['courses'] as List? ?? const [])
        .map((e) => Course.fromJson(e as Map<String, dynamic>))
        .toList();
    moments = (json['moments'] as List? ?? const [])
        .map((e) => Moment.fromJson(e as Map<String, dynamic>))
        .toList();
    overrides = (json['overrides'] as List? ?? const [])
        .map((e) => DayOverride.fromJson(e as Map<String, dynamic>))
        .toList();
    dayRecords = (json['dayRecords'] as List? ?? [])
        .map((e) => DayRecord.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    calendarEntries = (json['calendarEntries'] as List? ?? [])
        .map(
          (e) =>
              SystemCalendarEntry.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    settings = AppSettings.fromJson(
      json['settings'] as Map<String, dynamic>? ?? {},
    );
    if (lists.isEmpty) {
      lists = _inboxOnly();
    }
  }

  Map<String, dynamic> toJson() => {
    'reminders': reminders.map((e) => e.toJson()).toList(),
    'lists': lists.map((e) => e.toJson()).toList(),
    'courses': courses.map((e) => e.toJson()).toList(),
    'moments': moments.map((e) => e.toJson()).toList(),
    'overrides': overrides.map((e) => e.toJson()).toList(),
    'settings': settings.toJson(),
    'dayRecords': dayRecords.map((e) => e.toJson()).toList(),
    'calendarEntries': calendarEntries.map((e) => e.toJson()).toList(),
  };

  /// 把设置里的自定义作息同步给 schedule.dart 的全局表，
  /// 课表网格、课程详情、手动填表都用同一套时间。
  void _applySectionTimes() {
    sectionTimeOverrides
      ..clear()
      ..addAll(settings.sectionTimes);
  }

  Future<void> _saveQueue = Future<void>.value();
  Future<void> flush() => _saveQueue;

  void _save() {
    if (storageUnavailable) return;
    final snapshot = jsonEncode(toJson());
    _saveQueue = _saveQueue
        .catchError((Object e) {
          debugPrint('previous save failed: ${e.runtimeType}');
        })
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          if (!await prefs.setString(_storageKey, snapshot)) {
            throw StateError('Unable to persist Trace data');
          }
        });
    notifyListeners();
  }

  Future<void> _persistNow() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_storageKey, jsonEncode(toJson()))) {
      throw StateError('Unable to persist Trace data');
    }
  }

  int _scheduleRevision = 0;
  String? _greetingCacheKey;
  List<Map<String, String>> _greetingCache = [];

  Future<void> rescheduleAll() async {
    if (storageUnavailable) return;
    final revision = ++_scheduleRevision;
    if (!settings.notificationsEnabled) {
      await notifications.cancelAll(
        knownIds: {
          for (final r in reminders) r.id.hashCode & 0x7fffffff,
          for (final c in courses)
            for (var day = 1; day <= 31; day++)
              (c.id.hashCode ^ day) & 0x7fffffff,
        },
      );
      return;
    }
    final entries = <ScheduledNotification>[];
    final now = DateTime.now();
    for (final r in reminders.where((r) => !r.done && !r.isCourse)) {
      final at = r.dueAt.subtract(Duration(minutes: r.remindBeforeMinutes));
      if (at.isAfter(now)) {
        entries.add(
          ScheduledNotification(
            id: r.id.hashCode & 0x7fffffff,
            title: r.alertMode == AlertMode.alarm ? '⏰ ${r.title}' : r.title,
            body: r.notes.isEmpty
                ? (r.remindBeforeMinutes > 0
                      ? '${r.remindBeforeMinutes} 分钟后开始'
                      : '${_hm(r.dueAt)} 开始')
                : r.notes,
            at: at,
            alertMode: r.alertMode,
            importance: r.priority,
            // 只有「闹钟」模式才带 alarm 载荷（点开进全屏闹钟）；
            // 「通知」模式不带载荷，点通知只是打开 App，不会弹全屏。
            payload: r.alertMode == AlertMode.alarm
                ? 'alarm|${r.title}|'
                      '${r.notes.isEmpty ? '${r.remindBeforeMinutes > 0 ? '${r.remindBeforeMinutes} 分钟后开始' : '${_hm(r.dueAt)} 开始'}' : r.notes}'
                      '|${r.id}'
                : null,
          ),
        );
      }
    }
    for (final session in engine.upcoming(now, days: 14)) {
      final at = session.start.subtract(
        Duration(minutes: session.course.remindBeforeMinutes),
      );
      if (at.isBefore(now)) continue;
      entries.add(
        ScheduledNotification(
          id: (session.course.id.hashCode ^ session.date.day) & 0x7fffffff,
          title: '${session.course.remindBeforeMinutes} 分钟后上课',
          body:
              '${session.course.name} · ${session.course.room.isEmpty ? '地点待定' : session.course.room}'
              ' · ${_hm(session.start)}-${_hm(session.end)}',
          at: at,
        ),
      );
    }
    if (settings.calendarGreetingsEnabled) {
      final cacheKey =
          '${calendarDayKey(now)}:${settings.displayName}:${settings.birthday}';
      if (_greetingCacheKey != cacheKey) {
        final computed = await compute(buildGreetingSchedule, {
          'now': now.toIso8601String(),
          'name': settings.displayName,
          'birthday': settings.birthday?.toIso8601String() ?? '',
        });
        if (revision != _scheduleRevision) return;
        _greetingCache = computed;
        _greetingCacheKey = cacheKey;
      }
      for (final greeting in _greetingCache) {
        final day = DateTime.parse(greeting['at']!);
        if (!day.isAfter(now)) continue;
        entries.add(
          ScheduledNotification(
            id: 'blessing:${calendarDayKey(day)}'.hashCode & 0x7fffffff,
            title: '\u65f6\u8ff9',
            body: greeting['message']!,
            at: day,
          ),
        );
      }
    }
    if (revision != _scheduleRevision) return;
    // Include completed items and every legacy course/day ID on first upgrade.
    // The native ledger keeps subsequent deletions and edits cancellable.
    final knownIds = <int>{
      for (final r in reminders) r.id.hashCode & 0x7fffffff,
      for (final c in courses)
        for (var day = 1; day <= 31; day++) (c.id.hashCode ^ day) & 0x7fffffff,
    };
    await notifications.scheduleAll(entries, knownIds: knownIds);
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  // ---------------------------------------------------------------- reminders

  void addReminder(ReminderItem item) {
    reminders.add(item);
    _save();
    unawaited(rescheduleAll());
  }

  void updateReminder(ReminderItem item) {
    final index = reminders.indexWhere((r) => r.id == item.id);
    if (index >= 0) {
      reminders[index] = item;
      _save();
      unawaited(rescheduleAll());
    }
  }

  void toggleReminder(String id) {
    final index = reminders.indexWhere((r) => r.id == id);
    if (index < 0) return;
    final item = reminders[index];
    final nextDone = !item.done;
    reminders[index] = item.copyWith(
      done: nextDone,
      completedAt: nextDone ? DateTime.now() : null,
    );
    if (nextDone && item.repeat != RepeatKind.none) {
      final next = nextOccurrence(item.dueAt, item.repeat);
      if (next != null) {
        reminders.add(
          item.copyWith(dueAt: next, done: false, completedAt: null),
        );
      }
    }
    _save();
    unawaited(rescheduleAll());
  }

  void deleteReminder(String id) {
    reminders.removeWhere((r) => r.id == id);
    _save();
    unawaited(rescheduleAll());
  }

  static DateTime? nextOccurrence(DateTime from, RepeatKind kind) {
    return switch (kind) {
      RepeatKind.none => null,
      RepeatKind.daily => from.add(const Duration(days: 1)),
      RepeatKind.weekdays => _nextWeekday(from),
      RepeatKind.weekly => from.add(const Duration(days: 7)),
      RepeatKind.monthly => DateTime(
        from.year,
        from.month + 1,
        from.day,
        from.hour,
        from.minute,
      ),
      RepeatKind.yearly => DateTime(
        from.year + 1,
        from.month,
        from.day,
        from.hour,
        from.minute,
      ),
    };
  }

  static DateTime _nextWeekday(DateTime from) {
    var next = from.add(const Duration(days: 1));
    while (next.weekday > 5) {
      next = next.add(const Duration(days: 1));
    }
    return next;
  }

  // ------------------------------------------------------------------ courses

  void addCourse(Course course) {
    courses.add(course);
    _save();
    unawaited(rescheduleAll());
  }

  void updateCourse(Course course) {
    final index = courses.indexWhere((c) => c.id == course.id);
    if (index >= 0) {
      courses[index] = course;
      _save();
      unawaited(rescheduleAll());
    }
  }

  void deleteCourse(String id) {
    courses.removeWhere((c) => c.id == id);
    _save();
    unawaited(rescheduleAll());
  }

  void importCourses(List<Course> imported, {bool replace = true}) {
    if (replace) {
      courses = List<Course>.from(imported);
    } else {
      courses.addAll(imported);
    }
    _save();
    unawaited(rescheduleAll());
  }

  void addOverride(DayOverride override) {
    overrides.removeWhere((o) => sameDay(o.date, override.date));
    overrides.add(override);
    overrides.sort((a, b) => a.date.compareTo(b.date));
    _save();
    unawaited(rescheduleAll());
  }

  void removeOverride(String id) {
    overrides.removeWhere((o) => o.id == id);
    _save();
    unawaited(rescheduleAll());
  }

  // ------------------------------------------------------------------ moments

  void addMoment(Moment moment) {
    moments.add(moment);
    _save();
  }

  // --------------------------------------------------------- moment draft

  Future<({String text, List<String> images, String? momentId})>
  loadMomentDraft({String? momentId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_slot(momentId)) ?? prefs.getString(_draftKey);
      if (raw == null || raw.isEmpty) {
        return (text: '', images: const <String>[], momentId: null);
      }
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (json['momentId'] != momentId) {
        return (text: '', images: const <String>[], momentId: null);
      }
      return (
        text: json['text'] as String? ?? '',
        images: (json['images'] as List? ?? const <Object>[]).cast<String>(),
        momentId: json['momentId'] as String?,
      );
    } catch (_) {
      return (text: '', images: const <String>[], momentId: null);
    }
  }

  String _slot(String? id) => id == null ? '${_draftKey}_new' : '${_draftKey}_edit_$id';

  Future<void> saveMomentDraft({
    required String text,
    required List<String> images,
    String? momentId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _slot(momentId),
        jsonEncode(<String, Object?>{
          'text': text,
          'images': images,
          'momentId': momentId,
        }),
      );
    } catch (_) {
      // A full draft store is best-effort; losing it is not fatal.
    }
  }

  Future<void> clearMomentDraft({String? momentId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_slot(momentId));
      final legacy = prefs.getString(_draftKey);
      if (legacy != null && (jsonDecode(legacy) as Map)['momentId'] == momentId) {
        await prefs.remove(_draftKey);
      }
    } catch (_) {}
  }

  void deleteMoment(String id) {
    final index = moments.indexWhere((m) => m.id == id);
    if (index >= 0) {
      moments.removeAt(index);
      _save();
    }
  }

  void updateMoment(Moment moment) {
    final index = moments.indexWhere((m) => m.id == moment.id);
    if (index >= 0) {
      moments[index] = moment;
      _save();
    }
  }

  void saveDayRecord(DayRecord record) {
    dayRecords.removeWhere((r) => r.id == record.id);
    dayRecords.add(record);
    _save();
  }

  void deleteDayRecord(String id) {
    dayRecords.removeWhere((r) => r.id == id);
    _save();
  }

  void checkIn(String id, DateTime day) {
    final record = dayRecords.firstWhere((r) => r.id == id);
    if (record.kind != DayRecordKind.habit ||
        dateOnly(day).isBefore(dateOnly(record.date)) ||
        dateOnly(day).isAfter(today))
      return;
    final key = calendarDayKey(day);
    if (!record.checkedDays.remove(key)) record.checkedDays.add(key);
    _save();
  }

  void replaceSystemCalendar(List<SystemCalendarEntry> entries) {
    final unique = {for (final event in entries) event.id: event};
    calendarEntries = unique.values.toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    _save();
  }

  // ----------------------------------------------------------------- settings

  void updateSettings(AppSettings next) {
    settings = next;
    _applySectionTimes();
    _save();
    unawaited(rescheduleAll());
  }

  void clearAll() {
    reminders = <ReminderItem>[];
    courses = <Course>[];
    moments = <Moment>[];
    overrides = <DayOverride>[];
    dayRecords = [];
    calendarEntries = [];
    lists = _inboxOnly();
    _save();
    unawaited(rescheduleAll());
  }

  /// Streak of consecutive days (ending today or yesterday) with a moment.
  int get streakDays {
    if (moments.isEmpty) return 0;
    final days = moments.map((m) => dateOnly(m.createdAt)).toSet();
    var cursor = dateOnly(DateTime.now());
    if (!days.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!days.contains(cursor)) return 0;
    }
    var streak = 0;
    while (days.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int momentsInRange(DateTime start, DateTime end) => moments
      .where((m) => m.createdAt.isAfter(start) && m.createdAt.isBefore(end))
      .length;
}
