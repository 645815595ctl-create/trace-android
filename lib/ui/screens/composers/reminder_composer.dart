import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../../../data/models.dart';
import '../../../data/store.dart';
import '../../widgets/common.dart';

Future<void> openReminderComposer(
  BuildContext context, {
  ReminderItem? existing,
  DateTime? initialDate,
}) {
  return showAppSheet(
    context: context,
    heightFactor: 0.72,
    builder: (context) =>
        _ReminderComposer(existing: existing, initialDate: initialDate),
  );
}

class _ReminderComposer extends StatefulWidget {
  const _ReminderComposer({this.existing, this.initialDate});

  final ReminderItem? existing;
  final DateTime? initialDate;

  @override
  State<_ReminderComposer> createState() => _ReminderComposerState();
}

class _ReminderComposerState extends State<_ReminderComposer> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late DateTime _date;
  late TimeOfDay _time;
  late String _listId;
  late RepeatKind _repeat;
  late int _remindBefore;
  late int _priority;
  late AlertMode _alertMode;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final existing = widget.existing;
    final base =
        existing?.dueAt ??
        (widget.initialDate != null
            ? DateTime(
                widget.initialDate!.year,
                widget.initialDate!.month,
                widget.initialDate!.day,
                9,
                0,
              )
            : DateTime.now().add(const Duration(hours: 1)));
    _date = base;
    _time = existing == null
        ? TimeOfDay(hour: base.hour, minute: base.minute - (base.minute % 5))
        : TimeOfDay.fromDateTime(base);
    _title = TextEditingController(text: existing?.title ?? '');
    _notes = TextEditingController(text: existing?.notes ?? '');
    _listId = existing?.listId ?? 'inbox';
    _repeat = existing?.repeat ?? RepeatKind.none;
    _remindBefore =
        existing?.remindBeforeMinutes ?? store.settings.defaultRemindMinutes;
    _priority = existing?.priority ?? 0;
    _alertMode = existing?.alertMode ?? AlertMode.notification;
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime get _dueAt =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: context.colors.accent,
            surface: context.colors.surface,
          ),
          datePickerTheme: DatePickerThemeData(
            backgroundColor: context.colors.canvas,
            headerBackgroundColor: context.colors.canvas,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.sheet),
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      // 打开钟表时永远定位在手机当前的系统时间，而不是这条日程原来的时间。
      initialTime: TimeOfDay.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: context.colors.accent,
            surface: context.colors.surface,
          ),
          timePickerTheme: TimePickerThemeData(
            backgroundColor: context.colors.canvas,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.sheet),
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final store = context.read<AppStore>();
    if (widget.existing != null) {
      store.updateReminder(
        widget.existing!.copyWith(
          title: title,
          notes: _notes.text.trim(),
          dueAt: _dueAt,
          listId: _listId,
          repeat: _repeat,
          remindBeforeMinutes: _remindBefore,
          priority: _priority,
          alertMode: _alertMode,
        ),
      );
    } else {
      store.addReminder(
        ReminderItem(
          id: newId('r'),
          title: title,
          notes: _notes.text.trim(),
          dueAt: _dueAt,
          listId: _listId,
          repeat: _repeat,
          remindBeforeMinutes: _remindBefore,
          priority: _priority,
          alertMode: _alertMode,
        ),
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final store = context.watch<AppStore>();

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetHeader(
            title: widget.existing == null ? '新日程' : '编辑日程',
            subtitle: relativeDay(_dueAt) + ' ' + hm(_dueAt),
            trailing: CircleIconButton(
              icon: Icons.close_rounded,
              size: 34,
              onTap: () => Navigator.of(context).pop(),
            ),
            leading: widget.existing == null
                ? null
                : CircleIconButton(
                    icon: Icons.delete_outline_rounded,
                    size: 34,
                    color: c.danger,
                    onTap: () {
                      store.deleteReminder(widget.existing!.id);
                      Navigator.of(context).pop();
                    },
                  ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Gap.x5, 0, Gap.x5, Gap.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  TextField(
                    controller: _title,
                    autofocus: false,
                    style: context.text.headlineSmall,
                    maxLines: 2,
                    minLines: 1,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: '要做点什么？',
                      hintStyle: context.text.headlineSmall?.copyWith(
                        color: c.inkTertiary,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: Gap.x3),
                  TextField(
                    controller: _notes,
                    style: context.text.bodyMedium,
                    maxLines: 3,
                    minLines: 1,
                    decoration: InputDecoration(
                      hintText: '备注（可选）',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: Gap.x4),
                  Container(height: 1, color: c.line),
                  const SizedBox(height: Gap.x4),
                  _OptionRow(
                    icon: Icons.calendar_today_outlined,
                    label: '日期',
                    value: relativeDay(_date),
                    onTap: _pickDate,
                  ),
                  _OptionRow(
                    icon: Icons.schedule_rounded,
                    label: '时间',
                    value: hm(DateTime(2000, 1, 1, _time.hour, _time.minute)),
                    onTap: _pickTime,
                  ),
                  _OptionRow(
                    icon: Icons.notifications_none_rounded,
                    label: '提醒',
                    value: _remindBefore == 0 ? '准时' : '提前 $_remindBefore 分钟',
                    onTap: () {},
                  ),
                  const SizedBox(height: Gap.x2),
                  _ChipRow<int>(
                    values: const <int>[0, 5, 10, 15, 30, 60],
                    selected: _remindBefore,
                    labelOf: (v) => v == 0 ? '准时' : '提前 $v 分钟',
                    onSelect: (v) => setState(() => _remindBefore = v),
                  ),
                  const SizedBox(height: Gap.x4),
                  const SectionLabel('重复'),
                  _ChipRow<RepeatKind>(
                    values: RepeatKind.values,
                    selected: _repeat,
                    labelOf: (v) => v.label,
                    onSelect: (v) => setState(() => _repeat = v),
                  ),
                  const SizedBox(height: Gap.x4),
                  const SectionLabel('清单'),
                  _ChipRow<String>(
                    values: store.lists.map((l) => l.id).toList(),
                    selected: _listId,
                    labelOf: (v) => store.listById(v).name,
                    onSelect: (v) => setState(() => _listId = v),
                  ),
                  const SizedBox(height: Gap.x4),
                  const SectionLabel('优先级'),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i <= 3; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: Gap.x2),
                          child: PillButton(
                            i == 0 ? '无' : '!' * i,
                            variant: _priority == i
                                ? PillVariant.solid
                                : PillVariant.tonal,
                            onTap: () => setState(() => _priority = i),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: Gap.x4),
                  const SectionLabel('提醒方式'),
                  Row(
                    children: <Widget>[
                      for (final mode in AlertMode.values)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: mode == AlertMode.values.last ? 0 : Gap.x3,
                            ),
                            child: _AlertModeCard(
                              mode: mode,
                              selected: _alertMode == mode,
                              onTap: () => setState(() => _alertMode = mode),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: Gap.x2),
                  Text(
                    _alertMode == AlertMode.alarm
                        ? '到点会全屏亮起并响铃，适合不能错过的安排。'
                        : _priority >= 2
                        ? '重要日程会弹出横幅、震动并播放提示音。'
                        : '到点会在屏幕顶部弹出横幅并播放提示音。',
                    style: context.text.bodySmall?.copyWith(
                      color: c.inkTertiary,
                    ),
                  ),
                  const SizedBox(height: Gap.x6),
                  SizedBox(
                    width: double.infinity,
                    child: _PrimaryButton(label: '保存日程', onTap: _save),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: c.inkTertiary),
            const SizedBox(width: Gap.x3),
            Text(label, style: context.text.bodyMedium),
            const Spacer(),
            Text(
              value,
              style: context.text.bodyMedium?.copyWith(color: c.accent),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkTertiary),
          ],
        ),
      ),
    );
  }
}

class _AlertModeCard extends StatelessWidget {
  const _AlertModeCard({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AlertMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isAlarm = mode == AlertMode.alarm;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.fast,
        curve: Motion.expressive,
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.x4,
          vertical: Gap.x3,
        ),
        decoration: BoxDecoration(
          color: selected ? c.accentSoft : c.surface,
          borderRadius: BorderRadius.circular(Radii.input),
          border: Border.all(
            color: selected ? c.accent.withValues(alpha: 0.55) : c.line,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              isAlarm
                  ? Icons.alarm_rounded
                  : Icons.notifications_active_outlined,
              size: 18,
              color: selected ? c.accent : c.inkTertiary,
            ),
            const SizedBox(width: Gap.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    mode.label,
                    style: context.text.bodyMedium?.copyWith(
                      color: selected ? c.accentInk : c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isAlarm ? '全屏响铃' : '横幅提示',
                    style: context.text.labelSmall?.copyWith(
                      color: c.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipRow<T> extends StatelessWidget {
  const _ChipRow({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelect,
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final v in values)
          PillButton(
            labelOf(v),
            dense: true,
            variant: v == selected ? PillVariant.solid : PillVariant.tonal,
            onTap: () => onSelect(v),
          ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      borderRadius: 16,
      scale: 0.985,
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.accent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: context.text.titleMedium?.copyWith(
            color: c.accentInk,
            fontSize: 15.5,
          ),
        ),
      ),
    );
  }
}
