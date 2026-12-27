enum DayRecordKind { important, anniversary, habit }

String calendarDayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class DayRecord {
  DayRecord({
    required this.id,
    required this.title,
    required this.date,
    this.kind = DayRecordKind.important,
    this.yearly = false,
    Set<String>? checkedDays,
  }) : checkedDays = Set.of(checkedDays ?? {});
  final String id;
  final String title;
  final DateTime date;
  final DayRecordKind kind;
  final bool yearly;
  final Set<String> checkedDays;

  /// Preserve history while only exposing check-ins valid for the edited record.
  Set<String> get activeCheckedDays {
    if (kind != DayRecordKind.habit) return const {};
    final start = calendarDayKey(date);
    return checkedDays.where((key) {
      final day = DateTime.tryParse(key);
      return day != null &&
          calendarDayKey(day) == key &&
          key.compareTo(start) >= 0;
    }).toSet();
  }

  int get checkedDayCount => activeCheckedDays.length;

  bool marks(DateTime day) =>
      activeCheckedDays.contains(calendarDayKey(day)) ||
      (yearly
          ? day.month == date.month && day.day == date.day
          : calendarDayKey(day) == calendarDayKey(date));

  int elapsedDays(DateTime today) =>
      DateTime.utc(
        today.year,
        today.month,
        today.day,
      ).difference(DateTime.utc(date.year, date.month, date.day)).inDays +
      1;

  int streak(DateTime today) {
    final active = activeCheckedDays;
    var day = DateTime(today.year, today.month, today.day);
    if (!active.contains(calendarDayKey(day)))
      day = day.subtract(const Duration(days: 1));
    var count = 0;
    while (active.contains(calendarDayKey(day))) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    'kind': kind.name,
    'yearly': yearly,
    'checkedDays': checkedDays.toList()..sort(),
  };
  factory DayRecord.fromJson(Map<String, dynamic> json) => DayRecord(
    id: json['id'] as String,
    title: json['title'] as String,
    date: DateTime.parse(json['date'] as String),
    kind: DayRecordKind.values.firstWhere(
      (e) => e.name == json['kind'],
      orElse: () => DayRecordKind.important,
    ),
    yearly: json['yearly'] as bool? ?? false,
    checkedDays: (json['checkedDays'] as List? ?? []).cast<String>().toSet(),
  );
}

class SystemCalendarEntry {
  const SystemCalendarEntry({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.source = '',
    this.allDay = false,
  });
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String source;
  final bool allDay;
  bool occursOn(DateTime day) {
    final begin = DateTime(day.year, day.month, day.day);
    final finish = begin.add(const Duration(days: 1));
    return start.isBefore(finish) && (end.isAfter(begin) || start == begin);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'source': source,
    'allDay': allDay,
  };
  factory SystemCalendarEntry.fromJson(Map<String, dynamic> j) =>
      SystemCalendarEntry(
        id: j['id'] as String,
        title: j['title'] as String,
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        source: j['source'] as String? ?? '',
        allDay: j['allDay'] as bool? ?? false,
      );
}
