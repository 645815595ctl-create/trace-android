import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../shell.dart';
import '../widgets/common.dart';
import 'course_editor.dart';

/// 手动填课表：识别不准或截图太糊时的兜底入口。
///
/// 一个「周一到周日 × 5 个时段」的格子，点格子直接进课程编辑器，
/// 编辑结果只留在本页，确认导入后再写入课表。
Future<void> openManualTimetable(BuildContext context) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      pageBuilder: (context, animation, secondaryAnimation) =>
          const _ManualTimetablePage(),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Motion.expressive);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
      transitionDuration: Motion.slow,
    ),
  );
}

class _ManualTimetablePage extends StatefulWidget {
  const _ManualTimetablePage();

  @override
  State<_ManualTimetablePage> createState() => _ManualTimetablePageState();
}

class _ManualTimetablePageState extends State<_ManualTimetablePage> {
  final List<Course> _drafts = <Course>[];
  bool _loadedExistingCourses = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadedExistingCourses) return;
    _loadedExistingCourses = true;
    // 仅编辑本机已有课程的副本。
    final store = context.read<AppStore>();
    _drafts
      ..clear()
      ..addAll(store.courses.map((Course c) => c.clone()));
  }

  static const List<List<int>> _bands = <List<int>>[
    <int>[1, 2],
    <int>[3, 4],
    <int>[5, 6],
    <int>[7, 8],
    <int>[9, 10],
  ];

  Future<void> _editCell(int weekday, int band) async {
    final existing = _drafts.where(
      (c) => c.weekday == weekday && c.startSection == _bands[band][0],
    );
    final draft = existing.isEmpty
        ? Course(
            id: newId('c'),
            name: '',
            teacher: '',
            room: '',
            weekday: weekday,
            startSection: _bands[band][0],
            endSection: _bands[band][1],
            weeks: List<int>.generate(16, (i) => i + 1),
          )
        : existing.first;
    final result = await openCourseDraftEditor(context, draft);
    if (!mounted || result == null) return;
    setState(() {
      _drafts.removeWhere((c) => c.id == draft.id);
      if (result.name.trim().isNotEmpty) _drafts.add(result);
    });
  }

  Future<void> _import() async {
    if (_drafts.isEmpty) return;
    final store = context.read<AppStore>();
    final count = _drafts.length;
    store.importCourses(_drafts, replace: true);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已导入 $count 门课程')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            Gap.x4,
            Gap.x3,
            Gap.x4,
            context.isDesktop ? Gap.x10 : 132,
          ),
          child: ContentFrame(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: Gap.x3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('手动填课表', style: context.text.headlineSmall),
                          const SizedBox(height: 2),
                          Text(
                            '点格子填一门课，识别不准时用它最稳',
                            style: context.text.bodySmall?.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.x5),
                SurfaceCard(
                  padding: const EdgeInsets.all(Gap.x3),
                  child: Column(
                    children: <Widget>[
                      _WeekHeader(),
                      const SizedBox(height: 4),
                      for (var band = 0; band < _bands.length; band++)
                        _GridRow(
                          band: band,
                          start: _bands[band][0],
                          end: _bands[band][1],
                          drafts: _drafts,
                          onTap: (weekday) => _editCell(weekday, band),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.x4),
                PrimaryButton(
                  label: '保存课表',
                  icon: Icons.check_rounded,
                  onTap: _import,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 34,
          child: Text('节次', style: context.text.labelSmall?.copyWith(color: c.inkTertiary)),
        ),
        for (final day in kWeekdayFull)
          Expanded(
            child: Center(
              child: Text(
                day.replaceAll('周', ''),
                style: context.text.labelSmall?.copyWith(color: c.inkSecondary),
              ),
            ),
          ),
      ],
    );
  }
}

class _GridRow extends StatelessWidget {
  const _GridRow({
    required this.band,
    required this.start,
    required this.end,
    required this.drafts,
    required this.onTap,
  });

  final int band;
  final int start;
  final int end;
  final List<Course> drafts;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 34,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                start == end ? '$start' : '$start-$end',
                style: context.text.labelSmall?.copyWith(color: c.inkTertiary),
              ),
            ),
          ),
          for (var day = 1; day <= 7; day++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _Cell(
                  label: '',
                  colorIndex: _colorAt(day),
                  filled: _hasCourse(day),
                  onTap: () => onTap(day),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Course? _courseAt(int day) {
    for (final course in drafts) {
      if (course.weekday != day) continue;
      if (course.startSection <= end && course.endSection >= start) return course;
    }
    return null;
  }

  bool _hasCourse(int day) => _courseAt(day) != null;

  int _colorAt(int day) => _courseAt(day)?.colorIndex ?? 0;
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.colorIndex,
    required this.filled,
    required this.onTap,
  });

  final int colorIndex;

  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          // 格子太小放不下课名，就只用课程色填充；点开再看详情。
          color: filled
              ? c.subjectBackground(colorIndex).withValues(alpha: 0.9)
              : c.surfaceSunken,
          borderRadius: BorderRadius.circular(Radii.input - 4),
          border: Border.all(
            color: filled ? c.subjectForeground(colorIndex).withValues(alpha: 0.35) : c.line,
            width: filled ? 1 : 0.8,
          ),
        ),
        child: Text(
          filled ? '' : '＋',
          style: context.text.labelSmall?.copyWith(color: c.inkTertiary),
        ),
      ),
    );
  }
}
