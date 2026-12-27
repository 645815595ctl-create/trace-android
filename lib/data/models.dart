import 'dart:math';

/// ---------------------------------------------------------------------------
/// Data models · 时迹
/// ---------------------------------------------------------------------------

enum RepeatKind { none, daily, weekdays, weekly, monthly, yearly }

extension RepeatKindX on RepeatKind {
  String get label => switch (this) {
    RepeatKind.none => '不重复',
    RepeatKind.daily => '每天',
    RepeatKind.weekdays => '工作日',
    RepeatKind.weekly => '每周',
    RepeatKind.monthly => '每月',
    RepeatKind.yearly => '每年',
  };
}

/// 提醒的呈现方式：普通通知（横幅 + 提示音）或闹钟（全屏 + 闹钟铃声）。
enum AlertMode { notification, alarm }

extension AlertModeX on AlertMode {
  String get label => switch (this) {
    AlertMode.notification => '通知',
    AlertMode.alarm => '闹钟',
  };

  String get description => switch (this) {
    AlertMode.notification => '横幅弹出并播放提示音',
    AlertMode.alarm => '全屏响起，像闹钟一样叫醒你',
  };
}

class ReminderItem {
  ReminderItem({
    required this.id,
    required this.title,
    this.notes = '',
    required this.dueAt,
    this.allDay = false,
    this.done = false,
    this.completedAt,
    this.repeat = RepeatKind.none,
    this.listId = 'inbox',
    this.remindBeforeMinutes = 0,
    this.priority = 0,
    this.alertMode = AlertMode.notification,
    this.courseId,
    this.tags = const <String>[],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String title;
  String notes;
  DateTime dueAt;
  bool allDay;
  bool done;
  DateTime? completedAt;
  RepeatKind repeat;
  String listId;
  int remindBeforeMinutes;
  int priority; // 0 = 无, 1 = !, 2 = !!, 3 = !!!
  AlertMode alertMode;
  String? courseId;
  List<String> tags;
  final DateTime createdAt;

  bool get isCourse => courseId != null;

  ReminderItem copyWith({
    String? title,
    String? notes,
    DateTime? dueAt,
    bool? allDay,
    bool? done,
    DateTime? completedAt,
    RepeatKind? repeat,
    String? listId,
    int? remindBeforeMinutes,
    int? priority,
    AlertMode? alertMode,
    List<String>? tags,
  }) {
    return ReminderItem(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueAt: dueAt ?? this.dueAt,
      allDay: allDay ?? this.allDay,
      done: done ?? this.done,
      completedAt: completedAt ?? this.completedAt,
      repeat: repeat ?? this.repeat,
      listId: listId ?? this.listId,
      remindBeforeMinutes: remindBeforeMinutes ?? this.remindBeforeMinutes,
      priority: priority ?? this.priority,
      alertMode: alertMode ?? this.alertMode,
      courseId: courseId,
      tags: tags ?? this.tags,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'notes': notes,
    'dueAt': dueAt.toIso8601String(),
    'allDay': allDay,
    'done': done,
    'completedAt': completedAt?.toIso8601String(),
    'repeat': repeat.name,
    'listId': listId,
    'remindBeforeMinutes': remindBeforeMinutes,
    'priority': priority,
    'alertMode': alertMode.name,
    'courseId': courseId,
    'tags': tags,
    'createdAt': createdAt.toIso8601String(),
  };

  static ReminderItem fromJson(Map<String, dynamic> json) => ReminderItem(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    dueAt: DateTime.parse(json['dueAt'] as String),
    allDay: json['allDay'] as bool? ?? false,
    done: json['done'] as bool? ?? false,
    completedAt: json['completedAt'] == null
        ? null
        : DateTime.parse(json['completedAt'] as String),
    repeat: RepeatKind.values.firstWhere(
      (e) => e.name == json['repeat'],
      orElse: () => RepeatKind.none,
    ),
    listId: json['listId'] as String? ?? 'inbox',
    remindBeforeMinutes: json['remindBeforeMinutes'] as int? ?? 0,
    priority: json['priority'] as int? ?? 0,
    alertMode: AlertMode.values.firstWhere(
      (e) => e.name == json['alertMode'],
      orElse: () => AlertMode.notification,
    ),
    courseId: json['courseId'] as String?,
    tags: (json['tags'] as List?)?.cast<String>() ?? const <String>[],
    createdAt: json['createdAt'] == null
        ? DateTime.now()
        : DateTime.parse(json['createdAt'] as String),
  );
}

class ReminderList {
  ReminderList({
    required this.id,
    required this.name,
    this.colorIndex = 0,
    this.icon = 'list',
  });

  final String id;
  String name;
  int colorIndex;
  String icon;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'colorIndex': colorIndex,
    'icon': icon,
  };

  static ReminderList fromJson(Map<String, dynamic> json) => ReminderList(
    id: json['id'] as String,
    name: json['name'] as String,
    colorIndex: json['colorIndex'] as int? ?? 0,
    icon: json['icon'] as String? ?? 'list',
  );
}

/// A recurring university course.
class Course {
  Course({
    required this.id,
    required this.name,
    this.teacher = '',
    this.room = '',
    required this.weekday, // 1 = Monday ... 7 = Sunday
    required this.startSection, // 1-based, inclusive
    required this.endSection, // 1-based, inclusive
    required this.weeks, // explicit week numbers this course meets
    this.colorIndex = 0,
    this.remindBeforeMinutes = 20,
    this.note = '',
  });

  final String id;
  String name;
  String teacher;
  String room;
  int weekday;
  int startSection;
  int endSection;
  List<int> weeks;
  int colorIndex;
  int remindBeforeMinutes;
  String note;

  /// 复制一门课（手动填表里需要一份可编辑副本）。
  Course clone() => Course(
    id: id,
    name: name,
    teacher: teacher,
    room: room,
    weekday: weekday,
    startSection: startSection,
    endSection: endSection,
    weeks: List<int>.of(weeks),
    colorIndex: colorIndex,
    remindBeforeMinutes: remindBeforeMinutes,
    note: note,
  );

  /// 周次为空视为「每周都有」——识别残留或手动新建时可能没填周次，
  /// 但课表上必须看得见，否则会出现「明明有课却整列空着」。
  bool meetsInWeek(int week) => weeks.isEmpty || weeks.contains(week);

  String get weeksLabel => formatWeeks(weeks);

  static String formatWeeks(List<int> weeks) {
    if (weeks.isEmpty) return '未设置';
    final sorted = List<int>.from(weeks)..sort();
    if (sorted.length >= 16 && sorted.first == 1) {
      return '1-${sorted.last}周';
    }
    // Detect parity pattern.
    final oddOnly = sorted.every((w) => w.isOdd);
    final evenOnly = sorted.every((w) => w.isEven);
    if (oddOnly &&
        sorted.length > 2 &&
        sorted.last - sorted.first == (sorted.length - 1) * 2) {
      return '${sorted.first}-${sorted.last}周(单)';
    }
    if (evenOnly &&
        sorted.length > 2 &&
        sorted.last - sorted.first == (sorted.length - 1) * 2) {
      return '${sorted.first}-${sorted.last}周(双)';
    }
    final parts = <String>[];
    var start = sorted.first;
    var prev = sorted.first;
    for (var i = 1; i <= sorted.length; i++) {
      final current = i < sorted.length ? sorted[i] : null;
      if (current != null && current == prev + 1) {
        prev = current;
        continue;
      }
      parts.add(start == prev ? '$start' : '$start-$prev');
      if (current != null) {
        start = current;
        prev = current;
      }
    }
    final parity = oddOnly
        ? '(单)'
        : evenOnly
        ? '(双)'
        : '';
    return '${parts.join(',')}周$parity';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'teacher': teacher,
    'room': room,
    'weekday': weekday,
    'startSection': startSection,
    'endSection': endSection,
    'weeks': weeks,
    'colorIndex': colorIndex,
    'remindBeforeMinutes': remindBeforeMinutes,
    'note': note,
  };

  static Course fromJson(Map<String, dynamic> json) => Course(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    teacher: json['teacher'] as String? ?? '',
    room: json['room'] as String? ?? '',
    weekday: json['weekday'] as int? ?? 1,
    startSection: json['startSection'] as int? ?? 1,
    endSection: json['endSection'] as int? ?? 2,
    weeks: (json['weeks'] as List?)?.cast<int>() ?? const <int>[],
    colorIndex: json['colorIndex'] as int? ?? 0,
    remindBeforeMinutes: json['remindBeforeMinutes'] as int? ?? 20,
    note: json['note'] as String? ?? '',
  );
}

class Moment {
  Moment({
    required this.id,
    required this.text,
    this.images = const <String>[],
    required this.createdAt,
    this.mood = '',
    this.tags = const <String>[],
    this.editedAt,
  });

  final String id;
  String text;
  List<String> images;
  DateTime createdAt;
  String mood;
  List<String> tags;
  DateTime? editedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'images': images,
    'createdAt': createdAt.toIso8601String(),
    'mood': mood,
    'tags': tags,
    'editedAt': editedAt?.toIso8601String(),
  };

  static Moment fromJson(Map<String, dynamic> json) => Moment(
    id: json['id'] as String,
    text: json['text'] as String? ?? '',
    images: (json['images'] as List?)?.cast<String>() ?? const <String>[],
    createdAt: DateTime.parse(json['createdAt'] as String),
    mood: json['mood'] as String? ?? '',
    tags: (json['tags'] as List?)?.cast<String>() ?? const <String>[],
    editedAt: json['editedAt'] == null
        ? null
        : DateTime.tryParse(json['editedAt'] as String),
  );
}

enum DayOverrideKind { holiday, makeup }

/// 调休 / 节假日 override for the timetable.
class DayOverride {
  DayOverride({
    required this.id,
    required this.date,
    required this.kind,
    this.followsWeekday,
    this.label = '',
  });

  final String id;
  final DateTime date;
  final DayOverrideKind kind;
  final int? followsWeekday; // for makeup days: run that weekday's schedule
  String label;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'kind': kind.name,
    'followsWeekday': followsWeekday,
    'label': label,
  };

  static DayOverride fromJson(Map<String, dynamic> json) => DayOverride(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    kind: DayOverrideKind.values.firstWhere(
      (e) => e.name == json['kind'],
      orElse: () => DayOverrideKind.holiday,
    ),
    followsWeekday: json['followsWeekday'] as int?,
    label: json['label'] as String? ?? '',
  );
}

class AppSettings {
  AppSettings({
    this.displayName = '',
    this.semesterStart,
    this.totalWeeks = 18,
    this.defaultRemindMinutes = 20,
    this.notificationsEnabled = false,
    this.darkMode = false,
    this.permissionsAsked = false,
    this.birthday,
    this.calendarGreetingsEnabled = true,
    this.lastCalendarDate,
    Map<int, List<int>>? sectionTimes,
  }) : sectionTimes = sectionTimes ?? <int, List<int>>{};

  String displayName;
  DateTime? semesterStart;
  int totalWeeks;
  int defaultRemindMinutes;
  bool notificationsEnabled;
  bool darkMode;
  DateTime? birthday;
  bool calendarGreetingsEnabled;
  DateTime? lastCalendarDate;

  /// Copy all persisted fields so changing one preference never resets another.
  AppSettings copy() => AppSettings.fromJson(toJson());

  /// 只在第一次装机时问一次通知相关权限，之后不再打扰。
  bool permissionsAsked;

  /// 自定义作息：节次 -> [开始时, 开始分, 结束时, 结束分]。空表示用默认作息。
  Map<int, List<int>> sectionTimes;

  /// 复制一份设置并替换自定义作息（编辑页保存时用）。
  static AppSettings copyWithSectionTimes(
    AppSettings base,
    Map<int, List<int>> sectionTimes,
  ) {
    final next = base.copy();
    next.sectionTimes = {
      for (final entry in sectionTimes.entries)
        entry.key: List<int>.of(entry.value),
    };
    return next;
  }

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'semesterStart': semesterStart?.toIso8601String(),
    'totalWeeks': totalWeeks,
    'defaultRemindMinutes': defaultRemindMinutes,
    'notificationsEnabled': notificationsEnabled,
    'darkMode': darkMode,
    'permissionsAsked': permissionsAsked,
    'birthday': birthday?.toIso8601String(),
    'calendarGreetingsEnabled': calendarGreetingsEnabled,
    'greetingPreferenceVersion': 2,
    'lastCalendarDate': lastCalendarDate?.toIso8601String(),
    'sectionTimes': sectionTimes.map(
      (int k, List<int> v) => MapEntry<String, List<int>>('$k', v),
    ),
  };

  static AppSettings fromJson(Map<String, dynamic> json) => AppSettings(
    displayName: json['displayName'] as String? ?? '',
    semesterStart: json['semesterStart'] == null
        ? null
        : DateTime.parse(json['semesterStart'] as String),
    totalWeeks: json['totalWeeks'] as int? ?? 18,
    defaultRemindMinutes: json['defaultRemindMinutes'] as int? ?? 20,
    notificationsEnabled: json['notificationsEnabled'] as bool? ?? false,
    darkMode: json['darkMode'] as bool? ?? false,
    permissionsAsked: json['permissionsAsked'] as bool? ?? false,
    birthday: DateTime.tryParse(json['birthday'] as String? ?? ''),
    calendarGreetingsEnabled: json['greetingPreferenceVersion'] == 2
        ? (json['calendarGreetingsEnabled'] as bool? ?? true)
        : true,
    lastCalendarDate: DateTime.tryParse(
      json['lastCalendarDate'] as String? ?? '',
    ),
    sectionTimes: <int, List<int>>{
      for (final entry
          in ((json['sectionTimes'] as Map<String, dynamic>?) ??
                  <String, dynamic>{})
              .entries)
        if (int.tryParse(entry.key) != null &&
            entry.value is List &&
            (entry.value as List).length == 4)
          int.parse(entry.key): <int>[
            for (final v in (entry.value as List)) (v as num?)?.toInt() ?? 0,
          ],
    },
  );
}

String newId([String prefix = '']) {
  final rand = Random();
  return '$prefix${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${rand.nextInt(1 << 20).toRadixString(36)}';
}
