import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../shell.dart';
import '../widgets/common.dart';
import 'course_editor.dart';
import 'import_timetable_flow.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  late DateTime _weekStart = mondayOf(DateTime.now());

  Future<void> _pickSemester(BuildContext context, AppStore store) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: store.settings.semesterStart ?? now,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 3),
      helpText: '选择第一周内第一次上课的日期',
    );
    if (picked == null || !mounted) return;
    store.updateSettings(
      store.settings.copy()..semesterStart = dateOnly(picked),
    );
    await store.flush();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final c = context.colors;
    final week = weekNumberOf(_weekStart, store.settings.semesterStart);
    final sessions = store.engine.sessionsInWeek(_weekStart);
    final isCurrentWeek = week == store.currentWeek;
    final overrides = store.overrides
        .where(
          (o) =>
              !o.date.isBefore(_weekStart) &&
              o.date.isBefore(_weekStart.add(const Duration(days: 7))),
        )
        .toList();

    return SafeArea(
      bottom: false,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: Gap.x4,
            right: Gap.x4,
            top: Gap.x4,
            bottom: context.isDesktop ? Gap.x10 : 132,
          ),
          child: ContentFrame(
            maxWidth: 1080,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.x1),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Text('课表', style: context.text.displaySmall),
                                const SizedBox(width: Gap.x3),
                                InkWell(
                                  onTap: () => _pickSemester(context, store),
                                  child: _ParityBadge(week: week),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '本周 ${sessions.length} 节课 · ${store.courses.length} 门课程',
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.document_scanner_outlined,
                        tooltip: '导入课表截图',
                        onTap: () => openTimetableImport(context),
                      ),
                      const SizedBox(width: Gap.x2),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.x3),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _pickSemester(context, store),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.flag_outlined,
                          size: 16,
                          color: c.inkSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            store.settings.semesterStart == null
                                ? '设置第一周上课日期，校准单双周'
                                : '第一周上课日期  ${ymd(store.settings.semesterStart!)}',
                            style: context.text.bodySmall,
                          ),
                        ),
                        Text(
                          '修改',
                          style: context.text.labelMedium?.copyWith(
                            color: c.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.x2),
                _WeekNav(
                  week: week,
                  start: _weekStart,
                  isCurrent: isCurrentWeek,
                  onPrev: () => setState(
                    () => _weekStart = _weekStart.subtract(
                      const Duration(days: 7),
                    ),
                  ),
                  onNext: () => setState(
                    () => _weekStart = _weekStart.add(const Duration(days: 7)),
                  ),
                  onToday: () =>
                      setState(() => _weekStart = mondayOf(DateTime.now())),
                  onImport: () => openTimetableImport(context),
                ),
                if (overrides.isNotEmpty) ...<Widget>[
                  const SizedBox(height: Gap.x3),
                  _OverrideBanner(
                    overrides: overrides,
                    onTap: () => _showOverrideSheet(context, store),
                  ),
                ],
                const SizedBox(height: Gap.x4),
                if (store.courses.isEmpty)
                  SurfaceCard(
                    child: EmptyState(
                      title: '还没有课表',
                      message: '选择一张课表截图，在本机识别课程、教室与单双周。',
                      icon: Icons.calendar_view_week_outlined,
                      action: PillButton(
                        '导入课表',
                        icon: Icons.document_scanner_outlined,
                        variant: PillVariant.accent,
                        onTap: () => openTimetableImport(context),
                      ),
                    ),
                  )
                else
                  FadeSlideIn(
                    delay: 40,
                    child: _WeekGrid(
                      weekStart: _weekStart,
                      sessions: sessions,
                      store: store,
                      showWeekend: true,
                      onTapSession: (s) => _showSessionSheet(context, s, store),
                      onLongPressSession: (s) =>
                          openCourseEditor(context, course: s.course),
                    ),
                  ),
                const SizedBox(height: Gap.x4),
                _GridFooter(
                  store: store,
                  onAdd: () => openCourseEditor(context),
                ),
                const SizedBox(height: Gap.x2),
                Text(
                  '提示：长按课程可以修改上课时间、教室与单双周；调休日会按「跟随周几」的规则显示课程。',
                  style: context.text.labelMedium?.copyWith(
                    color: c.inkTertiary,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSessionSheet(
    BuildContext context,
    CourseSession session,
    AppStore store,
  ) {
    final c = context.colors;
    showAppSheet(
      context: context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetHeader(
            title: session.course.name,
            subtitle: '${weekdayLabel(session.date)} · ${md(session.date)}',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
            child: Column(
              children: <Widget>[
                _DetailRow(
                  color: c.subjectForeground(session.course.colorIndex),
                  icon: Icons.schedule_rounded,
                  label: '上课时间',
                  value:
                      '${courseTimeLabel(session.course.startSection, session.course.endSection)}'
                      ' · ${sectionRangeLabel(session.course.startSection, session.course.endSection)}',
                ),
                _DetailRow(
                  color: c.subjectForeground(session.course.colorIndex),
                  icon: Icons.place_outlined,
                  label: '地点',
                  value: session.course.room.isEmpty
                      ? '待定'
                      : session.course.room,
                ),
                _DetailRow(
                  color: c.subjectForeground(session.course.colorIndex),
                  icon: Icons.person_outline_rounded,
                  label: '教师',
                  value: session.course.teacher.isEmpty
                      ? '待定'
                      : session.course.teacher,
                ),
                _DetailRow(
                  color: c.subjectForeground(session.course.colorIndex),
                  icon: Icons.event_repeat_outlined,
                  label: '周次',
                  value: session.course.weeksLabel,
                ),
                _DetailRow(
                  color: c.subjectForeground(session.course.colorIndex),
                  icon: Icons.notifications_none_rounded,
                  label: '提醒',
                  value: '课前 ${session.course.remindBeforeMinutes} 分钟',
                ),
                if (session.isAdjusted)
                  _DetailRow(
                    color: c.gold,
                    icon: Icons.swap_horiz_rounded,
                    label: '调休',
                    value: session.overrideLabel,
                  ),
              ],
            ),
          ),
          const SizedBox(height: Gap.x4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: PillButton(
                    '编辑课程',
                    icon: Icons.edit_outlined,
                    variant: PillVariant.accent,
                    onTap: () {
                      Navigator.of(context).pop();
                      openCourseEditor(context, course: session.course);
                    },
                  ),
                ),
                const SizedBox(width: Gap.x3),
                Expanded(
                  child: PillButton(
                    '关闭',
                    variant: PillVariant.ghost,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showOverrideSheet(BuildContext context, AppStore store) {
    showAppSheet(
      context: context,
      builder: (context) => _OverrideManager(store: store),
    );
  }
}

class _ParityBadge extends StatelessWidget {
  const _ParityBadge({required this.week});

  final int week;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final odd = week.isOdd;
    final settings = context.watch<AppStore>().settings;
    final inSemester =
        settings.semesterStart != null &&
        week >= 1 &&
        week <= settings.totalWeeks;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: odd ? c.accentSoft : c.indigoSoft,
        borderRadius: BorderRadius.circular(Radii.chip),
      ),
      child: Text(
        inSemester ? (odd ? '单周' : '双周') : semesterWeekLabel(week, settings),
        style: context.text.labelMedium?.copyWith(
          color: odd ? c.accent : c.indigo,
          fontSize: 11,
          height: 1.3,
        ),
      ),
    );
  }
}

class _WeekNav extends StatelessWidget {
  const _WeekNav({
    required this.week,
    required this.start,
    required this.isCurrent,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onImport,
  });

  final int week;
  final DateTime start;
  final bool isCurrent;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(Gap.x2),
      child: Row(
        children: <Widget>[
          _ArrowButton(icon: Icons.chevron_left_rounded, onTap: onPrev),
          Expanded(
            child: GestureDetector(
              onTap: isCurrent ? null : onToday,
              behavior: HitTestBehavior.opaque,
              child: Column(
                children: <Widget>[
                  Text(
                    semesterWeekLabel(week, context.watch<AppStore>().settings),
                    style: context.text.titleMedium?.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    weekRangeLabel(start),
                    style: context.text.labelMedium?.copyWith(
                      color: c.inkTertiary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _ArrowButton(icon: Icons.chevron_right_rounded, onTap: onNext),
          const SizedBox(width: Gap.x2),
          if (!isCurrent)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: PillButton(
                '本周',
                dense: true,
                variant: PillVariant.tonal,
                onTap: onToday,
              ),
            ),
          PillButton(
            '导入',
            dense: true,
            icon: Icons.add_photo_alternate_outlined,
            variant: PillVariant.accent,
            onTap: onImport,
          ),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      borderRadius: 10,
      scale: 0.9,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: c.surfaceSunken.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 17, color: c.inkSecondary),
      ),
    );
  }
}

class _OverrideBanner extends StatelessWidget {
  const _OverrideBanner({required this.overrides, required this.onTap});

  final List<DayOverride> overrides;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = overrides.first;
    final isMakeup = first.kind == DayOverrideKind.makeup;
    final label = isMakeup
        ? '${md(first.date)} 调休补课 · 按${weekdayLabel(DateTime(2020, 1, 6 + (first.followsWeekday ?? 1) - 1))}课表上课'
        : '${md(first.date)} ${first.label.isEmpty ? '停课' : first.label}';
    return Pressable(
      onTap: onTap,
      borderRadius: 14,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gap.x4, vertical: 10),
        decoration: BoxDecoration(
          color: c.goldSoft.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.gold.withValues(alpha: 0.22)),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.swap_horiz_rounded, size: 16, color: c.gold),
            const SizedBox(width: Gap.x2),
            Expanded(
              child: Text(
                label,
                style: context.text.labelMedium?.copyWith(
                  color: c.gold,
                  fontSize: 12,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: c.gold),
          ],
        ),
      ),
    );
  }
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({
    required this.weekStart,
    required this.sessions,
    required this.store,
    required this.showWeekend,
    required this.onTapSession,
    required this.onLongPressSession,
  });

  final DateTime weekStart;
  final List<CourseSession> sessions;
  final AppStore store;
  final bool showWeekend;
  final ValueChanged<CourseSession> onTapSession;
  final ValueChanged<CourseSession> onLongPressSession;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const days = 7; // 周末也放进表格里，不再单独塞在下方
    // Empty evening rows are noise; show what the week actually needs.
    var usedSections = 0;
    for (final session in sessions) {
      if (session.course.endSection > usedSections)
        usedSections = session.course.endSection;
    }
    final rows = usedSections.clamp(7, kSectionTimes.length);
    final rowHeight = context.isDesktop
        ? 88.0
        : (context.isCompact ? 68.0 : 76.0);
    final timeColumn = context.isCompact ? 30.0 : 40.0;

    return Container(
      decoration: cardDecoration(c, radius: 20),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // 7 列挤在手机宽度里会非常窄：给每列一个最小宽度，
          // 放不下时整张表横向滚动，而不是把字挤成一列。
          final available = constraints.maxWidth - 12 - timeColumn;
          final dayWidth = (available / days).clamp(40.0, 220.0).toDouble();
          final gridWidth = dayWidth * days + timeColumn + 12;
          final needScroll = false; // 一屏看全 7 天，不再横向滚动
          final grid = Column(
            children: <Widget>[
              Container(
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                padding: const EdgeInsets.only(left: 6, right: 6, top: 8),
                child: Row(
                  children: <Widget>[
                    SizedBox(width: timeColumn),
                    for (var i = 0; i < days; i++)
                      SizedBox(
                        width: dayWidth,
                        child: _DayHeader(
                          date: weekStart.add(Duration(days: i)),
                          isToday: sameDay(
                            weekStart.add(Duration(days: i)),
                            DateTime.now(),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: rows * rowHeight,
                child: Stack(
                  children: <Widget>[
                    for (var i = 0; i <= rows; i++)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: i * rowHeight,
                        child: Container(
                          height: 1,
                          color: c.line.withValues(alpha: 0.55),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: timeColumn + 6,
                      child: Column(
                        children: <Widget>[
                          for (var i = 0; i < rows; i++)
                            SizedBox(
                              height: rowHeight,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Text(
                                    '${i + 1}',
                                    style: context.text.labelMedium?.copyWith(
                                      fontSize: context.isCompact ? 10 : 11.5,
                                      color: c.inkTertiary,
                                      height: 1.2,
                                    ),
                                  ),
                                  if (!context.isCompact)
                                    Text(
                                      kSectionTimes[i].startLabel,
                                      style: context.text.labelSmall?.copyWith(
                                        fontSize: 8,
                                        letterSpacing: 0.1,
                                        color: c.inkTertiary.withValues(
                                          alpha: 0.8,
                                        ),
                                        height: 1.3,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (var i = 1; i < days; i++)
                      Positioned(
                        left: 6 + timeColumn + dayWidth * i,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 1,
                          color: c.line.withValues(alpha: 0.4),
                        ),
                      ),
                    ..._buildBlocks(
                      context,
                      days,
                      rowHeight,
                      timeColumn,
                      dayWidth,
                    ),
                    ..._buildNowLine(context, rowHeight, timeColumn),
                  ],
                ),
              ),
            ],
          );
          return needScroll
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: gridWidth, child: grid),
                )
              : grid;
        },
      ),
    );
  }

  List<Widget> _buildBlocks(
    BuildContext context,
    int days,
    double rowHeight,
    double timeColumn,
    double dayWidth,
  ) {
    final c = context.colors;
    final blocks = <Widget>[];

    for (final session in sessions) {
      final dayIndex = session.date.weekday - 1;
      if (dayIndex >= days) continue;
      final course = session.course;
      final top = (course.startSection - 1) * rowHeight + 2;
      final height =
          (course.endSection - course.startSection + 1) * rowHeight - 4;
      final left = 6 + timeColumn + dayIndex * dayWidth + 2;
      blocks.add(
        Positioned(
          left: left,
          top: top,
          width: dayWidth - 4,
          height: height,
          child: _CourseBlock(
            session: session,
            height: height,
            onTap: () => onTapSession(session),
            onLongPress: () => onLongPressSession(session),
            color: c.subjectBackground(course.colorIndex),
            foreground: c.subjectForeground(course.colorIndex),
          ),
        ),
      );
    }
    return blocks;
  }

  List<Widget> _buildNowLine(
    BuildContext context,
    double rowHeight,
    double timeColumn,
  ) {
    final now = DateTime.now();
    if (!sameDay(weekStart, mondayOf(now)) &&
        !(weekStart.weekday <= now.weekday &&
            weekStart.add(const Duration(days: 6)).isAfter(now))) {
      return const <Widget>[];
    }
    final y = _timeToY(now, rowHeight);
    if (y == null) return const <Widget>[];
    final c = context.colors;
    return <Widget>[
      Positioned(
        left: 6 + timeColumn,
        right: 0,
        top: y,
        child: IgnorePointer(
          child: Row(
            children: <Widget>[
              Transform.translate(
                offset: const Offset(-2, 0),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  height: 1,
                  color: c.accent.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  static double? _timeToY(DateTime now, double rowHeight) {
    final minutes = now.hour * 60 + now.minute;
    for (var i = 0; i < kSectionTimes.length; i++) {
      final s = kSectionTimes[i];
      final start = s.startHour * 60 + s.startMinute;
      final end = s.endHour * 60 + s.endMinute;
      if (minutes >= start && minutes <= end) {
        final ratio = (minutes - start) / (end - start);
        return i * rowHeight + ratio * rowHeight;
      }
    }
    return null;
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.isToday});

  final DateTime date;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: <Widget>[
          Text(
            weekdayLabel(date).replaceAll('周', ''),
            style: context.text.labelMedium?.copyWith(
              fontSize: 10.5,
              color: isToday ? c.accent : c.inkTertiary,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? c.accent : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${date.day}',
              style: context.text.titleSmall?.copyWith(
                fontSize: 12.5,
                color: isToday ? c.accentInk : c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseBlock extends StatelessWidget {
  const _CourseBlock({
    required this.session,
    required this.height,
    required this.onTap,
    required this.onLongPress,
    required this.color,
    required this.foreground,
  });

  final CourseSession session;
  final double height;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final compact = height < 110;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: 10,
      scale: 0.96,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 7,
          vertical: compact ? 5 : 8,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,
            colors:[Color.lerp(color,context.colors.surface,.16)!,color]),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: foreground.withValues(alpha: 0.14),width:.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (session.isAdjusted)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '调休',
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 7.5,
                    color: foreground,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            Flexible(
              child: Text(
                session.course.name,
                style: context.text.labelLarge?.copyWith(
                  color: foreground,
                  fontSize: compact ? 8.6 : 9.6,
                  height: 1.2,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Spacer(),
            if (session.course.room.isNotEmpty && !compact)
              Text(
                session.course.room,
                style: context.text.labelSmall?.copyWith(
                  color: foreground.withValues(alpha: 0.88),
                  fontSize: 9,
                  letterSpacing: 0,
                  height: 1.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}

class _WeekendStrip extends StatelessWidget {
  const _WeekendStrip({required this.weekStart, required this.store});

  final DateTime weekStart;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final weekend = <CourseSession>[
      ...store.engine.sessionsOn(weekStart.add(const Duration(days: 5))),
      ...store.engine.sessionsOn(weekStart.add(const Duration(days: 6))),
    ];
    if (weekend.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(Gap.x3, Gap.x3, Gap.x3, Gap.x3),
      decoration: BoxDecoration(
        color: c.canvasAlt,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '周末课程',
            style: context.text.labelSmall?.copyWith(
              color: c.inkTertiary,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final s in weekend)
                TagChip(
                  '${weekdayLabel(s.date)} ${hm(s.start)} ${s.course.name}',
                  color: c.subjectForeground(s.course.colorIndex),
                  background: c.subjectBackground(s.course.colorIndex),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GridFooter extends StatelessWidget {
  const _GridFooter({required this.store, required this.onAdd});

  final AppStore store;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            '共 ${store.courses.length} 门课 · 每天自动生成提醒',
            style: context.text.labelMedium?.copyWith(color: c.inkTertiary),
          ),
        ),
        PillButton('添加课程', dense: true, icon: Icons.add_rounded, onTap: onAdd),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.color,
    required this.icon,
    required this.label,
    required this.value,
  });

  final Color color;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 17, color: c.inkTertiary),
          const SizedBox(width: Gap.x3),
          Text(
            label,
            style: context.text.bodySmall?.copyWith(color: c.inkTertiary),
          ),
          const SizedBox(width: Gap.x3),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: context.text.bodyMedium?.copyWith(
                color: c.ink,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverrideManager extends StatelessWidget {
  const _OverrideManager({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SheetHandle(),
        SheetHeader(
          title: '调休与停课',
          subtitle: '按学校的实际安排调整课表显示',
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
              children: <Widget>[
                if (store.overrides.isEmpty)
                  Text('还没有调休安排', style: context.text.bodySmall)
                else
                  for (final o in store.overrides)
                    Container(
                      margin: const EdgeInsets.only(bottom: Gap.x2),
                      padding: const EdgeInsets.all(Gap.x4),
                      decoration: cardDecoration(c, radius: 16),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            o.kind == DayOverrideKind.holiday
                                ? Icons.beach_access_outlined
                                : Icons.swap_horiz_rounded,
                            size: 18,
                            color: c.gold,
                          ),
                          const SizedBox(width: Gap.x3),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${ymd(o.date)} · ${o.kind == DayOverrideKind.holiday ? '停课' : '补课'}',
                                  style: context.text.titleMedium?.copyWith(
                                    fontSize: 13.5,
                                  ),
                                ),
                                if (o.label.isNotEmpty)
                                  Text(
                                    o.label,
                                    style: context.text.labelMedium?.copyWith(
                                      color: c.inkTertiary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              store.removeOverride(o.id);
                              Navigator.of(context).pop();
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: c.inkTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: Gap.x3),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: '添加调休安排',
                    icon: Icons.add_rounded,
                    height: 46,
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 120),
                        ),
                        lastDate: DateTime.now().add(const Duration(days: 240)),
                      );
                      if (date == null || !context.mounted) return;
                      showAppSheet(
                        context: context,
                        builder: (context) =>
                            _AddOverrideSheet(store: store, date: date),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AddOverrideSheet extends StatefulWidget {
  const _AddOverrideSheet({required this.store, required this.date});

  final AppStore store;
  final DateTime date;

  @override
  State<_AddOverrideSheet> createState() => _AddOverrideSheetState();
}

class _AddOverrideSheetState extends State<_AddOverrideSheet> {
  bool _makeup = true;
  int _follows = 1;
  final TextEditingController _label = TextEditingController(text: '调休补课');

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SheetHandle(),
        SheetHeader(
          title: '${md(widget.date)} 的安排',
          subtitle: weekdayLabel(widget.date),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  PillButton(
                    '补课',
                    variant: _makeup ? PillVariant.solid : PillVariant.tonal,
                    onTap: () => setState(() => _makeup = true),
                  ),
                  const SizedBox(width: Gap.x2),
                  PillButton(
                    '停课',
                    variant: !_makeup ? PillVariant.solid : PillVariant.tonal,
                    onTap: () => setState(() => _makeup = false),
                  ),
                ],
              ),
              if (_makeup) ...<Widget>[
                const SizedBox(height: Gap.x4),
                const SectionLabel('按周几的课表上课'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (var i = 1; i <= 7; i++)
                      PillButton(
                        kWeekdayFull[i - 1],
                        dense: true,
                        variant: _follows == i
                            ? PillVariant.solid
                            : PillVariant.tonal,
                        onTap: () => setState(() => _follows = i),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: Gap.x4),
              TextField(
                controller: _label,
                decoration: const InputDecoration(hintText: '备注，例如：国庆调休'),
              ),
              const SizedBox(height: Gap.x4),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton(
                  label: '保存',
                  onTap: () {
                    widget.store.addOverride(
                      DayOverride(
                        id: newId('o'),
                        date: widget.date,
                        kind: _makeup
                            ? DayOverrideKind.makeup
                            : DayOverrideKind.holiday,
                        followsWeekday: _makeup ? _follows : null,
                        label: _label.text.trim(),
                      ),
                    );
                    Navigator.of(context).pop();
                    Navigator.of(context).pop();
                  },
                ),
              ),
              const SizedBox(height: Gap.x2),
            ],
          ),
        ),
      ],
    );
  }
}
