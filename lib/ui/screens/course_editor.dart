import 'package:flutter/cupertino.dart' show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../widgets/common.dart';

/// Add or edit a single course. [course] == null means "create".
Future<void> openCourseEditor(BuildContext context, {Course? course}) {
  return showAppSheet<void>(
    context: context,
    heightFactor: 0.72,
    builder: (context) => _CourseEditorSheet(course: course),
  );
}

/// Edits a course that is not in the store yet (used by the import review step).
/// Returns the corrected course, or null when dismissed.
Future<Course?> openCourseDraftEditor(BuildContext context, Course draft) {
  return showAppSheet<Course>(
    context: context,
    heightFactor: 0.72,
    builder: (context) => _CourseEditorSheet(course: draft, draftMode: true),
  );
}

class _CourseEditorSheet extends StatefulWidget {
  const _CourseEditorSheet({this.course, this.draftMode = false});

  final Course? course;
  final bool draftMode;

  @override
  State<_CourseEditorSheet> createState() => _CourseEditorSheetState();
}

class _CourseEditorSheetState extends State<_CourseEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _teacher;
  late final TextEditingController _room;

  late int _weekday;
  late int _startSection;
  late int _endSection;
  late int _weekStart;
  late int _weekEnd;
  late int _parity; // 0 = 全部, 1 = 单周, 2 = 双周
  late int _colorIndex;
  late int _remindBefore;

  @override
  void initState() {
    super.initState();
    final course = widget.course;
    _name = TextEditingController(text: course?.name ?? '');
    _teacher = TextEditingController(text: course?.teacher ?? '');
    _room = TextEditingController(text: course?.room ?? '');
    _weekday = course?.weekday ?? DateTime.now().weekday;
    _startSection = course?.startSection ?? 1;
    _endSection = course?.endSection ?? 2;
    _colorIndex = course?.colorIndex ?? 0;
    _remindBefore = course?.remindBeforeMinutes ?? 20;

    final weeks = course?.weeks ?? <int>[];
    if (weeks.isEmpty) {
      _weekStart = 1;
      _weekEnd = 16;
      _parity = 0;
    } else {
      final sorted = List<int>.from(weeks)..sort();
      _weekStart = sorted.first;
      _weekEnd = sorted.last;
      final oddOnly = sorted.every((w) => w.isOdd) && sorted.length > 1;
      final evenOnly = sorted.every((w) => w.isEven) && sorted.length > 1;
      _parity = oddOnly ? 1 : (evenOnly ? 2 : 0);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _teacher.dispose();
    _room.dispose();
    super.dispose();
  }

  List<int> get _weeks {
    final result = <int>[];
    for (var w = _weekStart; w <= _weekEnd; w++) {
      if (_parity == 1 && w.isEven) continue;
      if (_parity == 2 && w.isOdd) continue;
      result.add(w);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final editing = widget.course != null;
    final totalWeeks = context.watch<AppStore>().settings.totalWeeks;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SheetHandle(),
        SheetHeader(
          title: widget.draftMode
              ? '核对课程'
              : (editing ? '编辑课程' : '添加课程'),
          subtitle: widget.draftMode ? '导入前可以修改识别结果' : '上课时间会同步生成课前提醒',
          trailing: CircleIconButton(
            icon: Icons.close_rounded,
            size: 34,
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Gap.x5, 0, Gap.x5, Gap.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '课程名称',
                    hintText: '输入课程名称',
                  ),
                ),
                const SizedBox(height: Gap.x3),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _teacher,
                        decoration: const InputDecoration(labelText: '教师'),
                      ),
                    ),
                    const SizedBox(width: Gap.x3),
                    Expanded(
                      child: TextField(
                        controller: _room,
                        decoration: const InputDecoration(labelText: '教室'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.x5),
                const SectionLabel('上课日'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (var i = 1; i <= 7; i++)
                      PillButton(
                        kWeekdayFull[i - 1],
                        dense: true,
                        variant: _weekday == i ? PillVariant.solid : PillVariant.tonal,
                        onTap: () => setState(() => _weekday = i),
                      ),
                  ],
                ),
                const SizedBox(height: Gap.x5),
                const SectionLabel('节次'),
                _SectionStepper(
                  start: _startSection,
                  end: _endSection,
                  onChanged: (int s, int e) => setState(() {
                    _startSection = s;
                    _endSection = e;
                  }),
                  maxSection: kSectionTimes.length,
                  onPickTime: () => _pickCourseTimes(context),
                ),
                const SizedBox(height: Gap.x5),
                const SectionLabel('周次'),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < 3; i++) ...<Widget>[
                      PillButton(
                        <String>['全部', '单周', '双周'][i],
                        dense: true,
                        variant: _parity == i ? PillVariant.solid : PillVariant.tonal,
                        onTap: () => setState(() => _parity = i),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
                const SizedBox(height: Gap.x3),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _NumberStepper(
                        label: '起',
                        value: _weekStart,
                        min: 1,
                        max: _weekEnd,
                        suffix: '周',
                        onChanged: (v) => setState(() => _weekStart = v),
                      ),
                    ),
                    const SizedBox(width: Gap.x3),
                    Expanded(
                      child: _NumberStepper(
                        label: '止',
                        value: _weekEnd,
                        min: _weekStart,
                        max: totalWeeks < _weekStart ? _weekStart + 4 : totalWeeks,
                        suffix: '周',
                        onChanged: (v) => setState(() => _weekEnd = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.x2),
                Text(
                  '${Course.formatWeeks(_weeks)} · 共 ${_weeks.length} 个教学周',
                  style: context.text.labelMedium?.copyWith(color: c.inkTertiary),
                ),
                const SizedBox(height: Gap.x5),
                const SectionLabel('课程颜色'),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < 8; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Pressable(
                          onTap: () => setState(() => _colorIndex = i),
                          borderRadius: 99,
                          scale: 0.9,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: c.subjectBackground(i),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _colorIndex == i
                                    ? c.subjectForeground(i)
                                    : c.line,
                                width: _colorIndex == i ? 2 : 1,
                              ),
                            ),
                            child: _colorIndex == i
                                ? Icon(Icons.check_rounded,
                                    size: 15, color: c.subjectForeground(i))
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: Gap.x5),
                const SectionLabel('课前提醒'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final m in <int>[0, 5, 10, 15, 20, 30])
                      PillButton(
                        m == 0 ? '不提醒' : '$m 分钟',
                        dense: true,
                        variant: _remindBefore == m ? PillVariant.solid : PillVariant.tonal,
                        onTap: () => setState(() => _remindBefore = m),
                      ),
                  ],
                ),
                const SizedBox(height: Gap.x6),
                Row(
                  children: <Widget>[
                    if (editing && !widget.draftMode) ...<Widget>[
                      Expanded(
                        child: PillButton(
                          '删除课程',
                          variant: PillVariant.ghost,
                          icon: Icons.delete_outline_rounded,
                          onTap: () {
                            context.read<AppStore>().deleteCourse(widget.course!.id);
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                      const SizedBox(width: Gap.x3),
                    ],
                    Expanded(
                      flex: 2,
                      child: PrimaryButton(
                        label: widget.draftMode
                            ? '确认'
                            : (editing ? '保存修改' : '添加课程'),
                        onTap: _save,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 点「14:00 - 15:40」弹出 iOS 计时器式的滚轮，直接选这节课的上下课时间。
  /// 选完写进设置里的自定义作息（按起始节/结束节落位），课表全局跟着变。
  Future<void> _pickCourseTimes(BuildContext context) async {
    final store = context.read<AppStore>();
    final startBase = sectionTime(_startSection);
    final endBase = sectionTime(_endSection);
    DateTime toDate(int h, int m) => DateTime(2026, 1, 1, h, m);

    var startAt = toDate(startBase.startHour, startBase.startMinute);
    var endAt = toDate(endBase.endHour, endBase.endMinute);

    final confirmed = await showAppSheet<bool>(
      context: context,
      heightFactor: 0.62,
      builder: (BuildContext sheetContext) {
        final c = sheetContext.colors;
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            Widget wheel(String title, DateTime value, ValueChanged<DateTime> onChanged) {
              return Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(title, style: context.text.labelMedium?.copyWith(color: c.inkSecondary)),
                    SizedBox(
                      height: 168,
                      child: CupertinoDatePicker(
                        mode: CupertinoDatePickerMode.time,
                        use24hFormat: true,
                        minuteInterval: 5,
                        initialDateTime: value,
                        onDateTimeChanged: (DateTime next) {
                          setSheetState(() => onChanged(next));
                        },
                      ),
                    ),
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(Gap.x2, Gap.x3, Gap.x2, 0),
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Center(
                  child: Text(
                    '第 $_startSection-$_endSection 节',
                    style: context.text.titleMedium,
                  ),
                ),
                const SizedBox(height: Gap.x2),
                Row(
                  children: <Widget>[
                    wheel('开始', startAt, (DateTime v) => startAt = v),
                    wheel('结束', endAt, (DateTime v) => endAt = v),
                  ],
                ),
                const SizedBox(height: Gap.x4),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: PillButton(
                        '恢复默认',
                        variant: PillVariant.ghost,
                        onTap: () {
                          setSheetState(() {
                            startAt = toDate(startBase.startHour, startBase.startMinute);
                            endAt = toDate(endBase.endHour, endBase.endMinute);
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: Gap.x3),
                    Expanded(
                      flex: 2,
                      child: PrimaryButton(
                        label: '用这个时间',
                        height: 46,
                        onTap: () => Navigator.of(sheetContext).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
              ),
            );
          },
        );
      },
    );

    if (confirmed != true) return;
    final next = <int, List<int>>{
      for (final entry in store.settings.sectionTimes.entries)
        entry.key: List<int>.of(entry.value),
    };
    // 起始节与结束节都要写：时间块显示的是「起始节的开始 → 结束节的结束」，
    // 只写起始节的话，用户把结束调到 11:50，界面还是显示结束节默认的 11:40。
    for (final section in <int>{_startSection, _endSection}) {
      next[section] = <int>[
        startAt.hour,
        startAt.minute,
        endAt.hour,
        endAt.minute,
      ];
    }
    store.updateSettings(AppSettings.copyWithSectionTimes(store.settings, next));
    if (mounted) setState(() {});
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('给课程起个名字吧')),
      );
      return;
    }
    final store = context.read<AppStore>();
    final course = Course(
      id: widget.course?.id ?? newId('c'),
      name: name,
      teacher: _teacher.text.trim(),
      room: _room.text.trim(),
      weekday: _weekday,
      startSection: _startSection,
      endSection: _endSection,
      weeks: _weeks,
      colorIndex: _colorIndex,
      remindBeforeMinutes: _remindBefore,
      note: widget.course?.note ?? '',
    );
    if (widget.draftMode) {
      Navigator.of(context).pop(course);
      return;
    }
    if (widget.course == null) {
      store.addCourse(course);
    } else {
      store.updateCourse(course);
    }
    Navigator.of(context).pop();
  }
}

class _SectionStepper extends StatelessWidget {
  const _SectionStepper({
    required this.start,
    required this.end,
    required this.onChanged,
    required this.maxSection,
    required this.onPickTime,
  });

  final int start;
  final int end;
  final void Function(int start, int end) onChanged;
  final int maxSection;

  /// 点时间预览时弹出滚轮，直接改这节课的上下课时间。
  final VoidCallback onPickTime;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: <Widget>[
        Expanded(
          child: _NumberStepper(
            label: '第',
            value: start,
            min: 1,
            max: end,
            suffix: '节起',
            onChanged: (v) => onChanged(v, end),
          ),
        ),
        const SizedBox(width: Gap.x3),
        Expanded(
          child: _NumberStepper(
            label: '至',
            value: end,
            min: start,
            max: maxSection,
            suffix: '节止',
            onChanged: (v) => onChanged(start, v),
          ),
        ),
        const SizedBox(width: Gap.x3),
        Expanded(
          flex: 2,
          child: Pressable(
            onTap: onPickTime,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: Gap.x2, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceSunken.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.line),
              ),
              alignment: Alignment.center,
              child: Text(
                courseTimeLabel(start, end),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(
                  color: c.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NumberStepper extends StatelessWidget {
  const _NumberStepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.suffix,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final String suffix;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            label,
            style: context.text.labelSmall?.copyWith(color: c.inkTertiary),
          ),
          const SizedBox(height: 3),
          Row(
            children: <Widget>[
              _MiniButton(
                icon: Icons.remove_rounded,
                enabled: value > min,
                onTap: () => onChanged(value - 1),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$value$suffix',
                      maxLines: 1,
                      style: context.text.titleSmall?.copyWith(fontSize: 14),
                    ),
                  ),
                ),
              ),
              _MiniButton(
                icon: Icons.add_rounded,
                enabled: value < max,
                onTap: () => onChanged(value + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.enabled, required this.onTap});

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: enabled ? onTap : null,
      borderRadius: 8,
      scale: 0.9,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: c.surfaceSunken,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 14, color: enabled ? c.ink : c.inkTertiary),
      ),
    );
  }
}
