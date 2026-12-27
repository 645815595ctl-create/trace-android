import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../shell.dart';
import '../widgets/common.dart';

/// 每节课上下课时间的编辑页。
///
/// 每个学校作息都不一样（有的 8:00 上课、有的 8:20），这里让用户直接改，
/// 改完之后课表网格、课程详情、手动填表都跟着变。
Future<void> openSectionTimesEditor(BuildContext context) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Motion.base,
      reverseTransitionDuration: Motion.fast,
      pageBuilder: (BuildContext context, Animation<double> a, Animation<double> b) =>
          const _SectionTimesPage(),
      transitionsBuilder: (BuildContext context, Animation<double> a,
              Animation<double> b, Widget child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
}

class _SectionTimesPage extends StatefulWidget {
  const _SectionTimesPage();

  @override
  State<_SectionTimesPage> createState() => _SectionTimesPageState();
}

class _SectionTimesPageState extends State<_SectionTimesPage> {
  late final AppStore _store;
  late Map<int, List<int>> _draft;

  @override
  void initState() {
    super.initState();
    _store = context.read<AppStore>();
    // 深拷贝，取消时不污染设置。
    _draft = <int, List<int>>{
      for (final entry in _store.settings.sectionTimes.entries)
        entry.key: List<int>.of(entry.value),
    };
  }

  List<int> _values(int section) {
    final custom = _draft[section];
    if (custom != null && custom.length == 4) return custom;
    final base = kSectionTimes[(section - 1).clamp(0, kSectionTimes.length - 1)];
    return <int>[
      base.startHour,
      base.startMinute,
      base.endHour,
      base.endMinute,
    ];
  }

  String _label(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Future<void> _pick(int section, bool start) async {
    final values = _values(section);
    final initial = start
        ? TimeOfDay(hour: values[0], minute: values[1])
        : TimeOfDay(hour: values[2], minute: values[3]);
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: start ? '第 $section 节 开始' : '第 $section 节 结束',
    );
    if (picked == null) return;
    setState(() {
      final next = List<int>.of(values);
      if (start) {
        next[0] = picked.hour;
        next[1] = picked.minute;
        // 结束时间早于开始就顺手推后 45 分钟，避免出现负数时段。
        final startMin = picked.hour * 60 + picked.minute;
        if (next[2] * 60 + next[3] <= startMin) {
          final end = startMin + 45;
          next[2] = (end ~/ 60).clamp(0, 23);
          next[3] = end % 60;
        }
      } else {
        final startMin = next[0] * 60 + next[1];
        final endMin = picked.hour * 60 + picked.minute;
        if (endMin <= startMin) {
          next[2] = (startMin + 45) ~/ 60;
          next[3] = (startMin + 45) % 60;
        } else {
          next[2] = picked.hour;
          next[3] = picked.minute;
        }
      }
      _draft[section] = next;
    });
  }

  void _reset() {
    setState(() => _draft = <int, List<int>>{});
  }

  void _save() {
    final next = AppSettings.copyWithSectionTimes(_store.settings, _draft);
    _store.updateSettings(next);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x3, Gap.x5, Gap.x2),
              child: Row(
                children: <Widget>[
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: Gap.x4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('上课时间', style: context.text.titleLarge),
                        const SizedBox(height: 2),
                        Text(
                          '按你们学校的作息改，改完课表就跟着变',
                          style: context.text.bodySmall?.copyWith(color: c.inkTertiary),
                        ),
                      ],
                    ),
                  ),
                  PillButton(
                    '恢复默认',
                    variant: PillVariant.ghost,
                    dense: true,
                    onTap: _reset,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x2, Gap.x5, 120),
                child: ContentFrame(
                  maxWidth: 720,
                  child: SurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.x4,
                      vertical: Gap.x2,
                    ),
                    child: Column(
                      children: <Widget>[
                        for (var section = 1; section <= kSectionTimes.length; section++)
                          _TimeRow(
                            section: section,
                            values: _values(section),
                            startLabel: _label(_values(section)[0], _values(section)[1]),
                            endLabel: _label(_values(section)[2], _values(section)[3]),
                            onPickStart: () => _pick(section, true),
                            onPickEnd: () => _pick(section, false),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.x5, 0, Gap.x5, Gap.x4),
              child: ContentFrame(
                maxWidth: 720,
                child: PrimaryButton(label: '保存上课时间', onTap: _save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.section,
    required this.values,
    required this.startLabel,
    required this.endLabel,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final int section;
  final List<int> values;
  final String startLabel;
  final String endLabel;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final changed = values[0] * 60 + values[1] !=
            kSectionTimes[(section - 1).clamp(0, kSectionTimes.length - 1)].startHour * 60 +
                kSectionTimes[(section - 1).clamp(0, kSectionTimes.length - 1)].startMinute ||
        values[2] * 60 + values[3] !=
            kSectionTimes[(section - 1).clamp(0, kSectionTimes.length - 1)].endHour * 60 +
                kSectionTimes[(section - 1).clamp(0, kSectionTimes.length - 1)].endMinute;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.x2),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 62,
            child: Text(
              '第 $section 节',
              style: context.text.bodyMedium?.copyWith(
                fontWeight: changed ? FontWeight.w600 : FontWeight.w500,
                color: changed ? c.accent : c.ink,
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: <Widget>[
                _TimeChip(label: startLabel, onTap: onPickStart),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.x2),
                  child: Text('至', style: context.text.bodySmall?.copyWith(color: c.inkTertiary)),
                ),
                _TimeChip(label: endLabel, onTap: onPickEnd),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gap.x3 + 2, vertical: Gap.x2),
        decoration: BoxDecoration(
          color: c.surfaceSunken,
          borderRadius: BorderRadius.circular(Radii.input),
          border: Border.all(color: c.line),
        ),
        child: Text(
          label,
          style: context.text.bodyMedium?.copyWith(
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
