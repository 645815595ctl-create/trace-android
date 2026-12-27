import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_info.dart';
import 'notices_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../../services/alarm_bus.dart';
import '../../services/device_diagnostics.dart';
import '../shell.dart';
import '../widgets/common.dart';

/// 设置：移动端是独立整页，桌面端是居中对话框。
/// 不再用「几乎铺满屏幕的底部面板」——那种形态会让人觉得自己被面板吞掉了。
Future<void> showSettingsSheet(BuildContext context) {
  if (context.isDesktop) {
    return showDialog<void>(
      context: context,
      barrierColor: const Color(0x66111010),
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: Gap.x6,
          vertical: Gap.x8,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
          child: GlassPanel(
            radius: Radii.sheet,
            strong: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.x5,
                Gap.x4,
                Gap.x5,
                Gap.x4,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _SettingsBar(
                    onClose: () => Navigator.of(dialogContext).pop(),
                  ),
                  const SizedBox(height: Gap.x2),
                  const Flexible(child: _SettingsBody()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.base,
      reverseTransitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fast,
      pageBuilder: (context, animation, secondary) => const SettingsPage(),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Motion.expressive,
        );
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
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.canvas,
      body: PaperLight(child: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.x4,
                Gap.x3,
                Gap.x4,
                Gap.x2,
              ),
              child: ContentFrame(
                maxWidth: 720,
                child: _SettingsBar(
                  onClose: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            const Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(
                  left: Gap.x4,
                  right: Gap.x4,
                  bottom: Gap.x12,
                ),
                child: ContentFrame(maxWidth: 720, child: _SettingsBody()),
              ),
            ),
          ],
        ),
      )),
    );
  }
}

class _SettingsBar extends StatelessWidget {
  const _SettingsBar({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        CircleIconButton(
          icon: Icons.arrow_back_rounded,
          size: 38,
          onTap: onClose,
        ),
        const SizedBox(width: Gap.x3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('设置', style: context.text.headlineSmall),
              const SizedBox(height: 2),
              Text('让时迹更贴合你的作息', style: context.text.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsBody extends StatefulWidget {
  const _SettingsBody();

  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  late final TextEditingController _name;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppStore>().settings;
    _name = TextEditingController(text: settings.displayName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _setNotifications(bool enabled) async {
    if (_requesting) return;
    final store = context.read<AppStore>();
    if (enabled == store.settings.notificationsEnabled) return;
    if (!enabled) {
      _patch((s) => s.notificationsEnabled = false);
      return;
    }
    setState(() => _requesting = true);
    final granted = await store.notifications.requestPermission();
    if (!mounted) return;
    setState(() => _requesting = false);
    _patch((s) {
      s.permissionsAsked = true;
      s.notificationsEnabled = granted;
    });
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('通知未开启。请在「通知体检」中查看系统通知权限。')),
      );
    }
  }

  void _patch(void Function(AppSettings s) update) {
    final store = context.read<AppStore>();
    final next = store.settings.copy();
    update(next);
    store.updateSettings(next);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final settings = store.settings;
    final c = context.colors;
    final semester = settings.semesterStart;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Avatar(name: settings.displayName, size: 52, isMe: true),
            const SizedBox(width: Gap.x4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    settings.displayName.isEmpty ? '同学' : settings.displayName,
                    style: context.text.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '第 ${store.currentWeek} 周 · ${store.moments.length} 条想法',
                    style: context.text.labelMedium?.copyWith(
                      color: c.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.x5),
        const SectionLabel('个人'),
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: '昵称',
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
          onChanged: (v) =>
              _patch((s) => s.displayName = v.trim()),
        ),
        const SizedBox(height: Gap.x3),
        _SettingTile(
          icon: Icons.cake_outlined,
          title: '生日',
          value: settings.birthday == null ? '未设置' : ymd(settings.birthday!),
          trailing: settings.birthday == null ? null : IconButton(
            tooltip: '清除生日', icon: const Icon(Icons.close_rounded),
            onPressed: () => _patch((s) => s.birthday = null),
          ),
          onTap: () async {
            final date = await showDatePicker(context: context,
              initialDate: settings.birthday ?? DateTime.now(),
              firstDate: DateTime(1900), lastDate: DateTime.now());
            if (mounted && date != null) _patch((s) => s.birthday = date);
          },
        ),
        const SizedBox(height: Gap.x5),
        const SectionLabel('学期'),
        _SettingTile(
          icon: Icons.flag_outlined,
          title: '第一周上课日期',
          value: semester == null ? '未设置' : ymd(semester),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: semester ?? DateTime.now(),
              firstDate: DateTime(DateTime.now().year - 2),
              lastDate: DateTime(DateTime.now().year + 2),
            );
            if (picked != null) {
              _patch((s) => s.semesterStart = dateOnly(picked));
            }
          },
        ),
        const SizedBox(height: Gap.x2),
        _SettingTile(
          icon: Icons.timelapse_rounded,
          title: '学期总周数',
          value: '${settings.totalWeeks} 周',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final w in <int>[16, 18, 20])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: PillButton(
                    '$w',
                    dense: true,
                    variant: settings.totalWeeks == w
                        ? PillVariant.solid
                        : PillVariant.tonal,
                    onTap: () => _patch((s) => s.totalWeeks = w),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.x5),
        const SectionLabel('提醒'),
        _SettingTile(
          icon: Icons.notifications_active_outlined,
          title: '默认提前提醒',
          value: '${settings.defaultRemindMinutes} 分钟',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final m in <int>[5, 10, 20, 30])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: PillButton(
                    '$m',
                    dense: true,
                    variant: settings.defaultRemindMinutes == m
                        ? PillVariant.solid
                        : PillVariant.tonal,
                    onTap: () => _patch((s) => s.defaultRemindMinutes = m),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.x2),
        ToggleRow(
          icon: Icons.alarm_rounded,
          title: '开启通知',
          subtitle: _requesting ? '等待系统确认…' : '日程、课前提醒和节日祝福',
          value: settings.notificationsEnabled,
          onChanged: _setNotifications,
        ),
        const SizedBox(height: Gap.x3),
        _NotifyHealthCard(key: ValueKey(settings.notificationsEnabled)),
        const SizedBox(height: Gap.x5),
        const SectionLabel('外观'),
        ToggleRow(
          icon: Icons.dark_mode_outlined,
          title: '深色模式',
          subtitle: '夜间阅读更柔和',
          value: settings.darkMode,
          onChanged: (v) => _patch((s) => s.darkMode = v),
        ),
        const SizedBox(height: Gap.x5),
        const SectionLabel('数据'),
        _SettingTile(
          icon: Icons.delete_sweep_outlined,
          title: '清空本地记录',
          value: '保留设置与草稿',
          danger: true,
          onTap: () => _confirm(
            title: '清空本地记录？',
            message: '清空日程、清单、课程、想法和日历记录，保留设置和草稿。此操作无法撤销。',
            action: '清空',
            onConfirm: () => store.clearAll(),
          ),
        ),
        const SizedBox(height: Gap.x6),
        Center(
          child: Column(
            children: <Widget>[
              Text(
                AppInfo.name,
                style: context.text.titleMedium?.copyWith(letterSpacing: 4),
              ),
              const SizedBox(height: 4),
              Text(
                '${AppInfo.versionLabel} · ${AppInfo.tagline}',
                style: context.text.labelSmall?.copyWith(
                  color: c.inkTertiary,
                  letterSpacing: 0.6,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const NoticesScreen()),
                ),
                child: const Text('隐私与许可'),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.x2),
      ],
    );
  }

  void _confirm({
    required String title,
    required String message,
    required String action,
    required VoidCallback onConfirm,
  }) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(title, style: context.text.titleMedium),
        content: Text(message, style: context.text.bodySmall),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              onConfirm();
              Navigator.of(context).pop();
            },
            child: Text(action, style: TextStyle(color: context.colors.danger)),
          ),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
    this.trailing,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      borderRadius: 14,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gap.x3, vertical: 10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.line),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 17, color: danger ? c.danger : c.inkTertiary),
            const SizedBox(width: Gap.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: context.text.titleSmall?.copyWith(
                      fontSize: 13.5,
                      color: danger ? c.danger : c.ink,
                    ),
                  ),
                  Text(
                    value,
                    style: context.text.labelMedium?.copyWith(
                      color: c.inkTertiary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (onTap != null && trailing == null)
              Icon(Icons.chevron_right_rounded, size: 18, color: c.inkTertiary),
          ],
        ),
      ),
    );
  }
}

/// System grants are independent of the app’s notification preference.
class _NotifyHealthCard extends StatefulWidget {
  const _NotifyHealthCard({super.key});

  @override
  State<_NotifyHealthCard> createState() => _NotifyHealthCardState();
}

class _NotifyHealthCardState extends State<_NotifyHealthCard>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _notifyAllowed = false;
  bool _exactAlarms = false;
  bool _ignoringBattery = false;
  bool _android = false;
  bool _canOverlay = false;
  bool _fullScreenIntent = false;
  bool _channelBanner = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final store = context.read<AppStore>();
    final allowed = await store.notifications.canNotify();
    final snapshot = await DeviceDiagnostics.snapshot();
    final channel = await DeviceDiagnostics.channelInfo(
      'trace_remind_normal_v6',
    );
    final importance = (channel?['importance'] as int?) ?? 0;
    if (!mounted) return;
    setState(() {
      _channelBanner = importance >= 4;
      _fullScreenIntent = snapshot?['canUseFullScreenIntent'] as bool? ?? false;
      _notifyAllowed = allowed;
      _android = snapshot != null;
      _exactAlarms = snapshot?['exactAlarms'] as bool? ?? false;
      _ignoringBattery =
          snapshot?['ignoringBatteryOptimizations'] as bool? ?? false;
      _canOverlay = snapshot?['canDrawOverlays'] as bool? ?? false;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final store = context.read<AppStore>();
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(Gap.x4, Gap.x4, Gap.x4, Gap.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('通知体检', style: context.text.titleSmall),
              const SizedBox(width: Gap.x2),
              if (_loading)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.4,
                    color: c.inkTertiary,
                  ),
                )
              else
                Pressable(
                  onTap: _refresh,
                  borderRadius: Radii.chip,
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 15,
                    color: c.inkTertiary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '系统通知权限和应用内开关都开启后才会安排提醒。其他设置按需选择。',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Gap.x3),
          _CheckRow(
            ok: _notifyAllowed,
            label: '系统通知权限',
            hint: _notifyAllowed ? '系统已允许' : '系统未允许通知',
            actionLabel: '查看',
            onTap: DeviceDiagnostics.openNotificationSettings,
          ),
          if (_android) ...<Widget>[
            _CheckRow(
              ok: _exactAlarms,
              label: '精确闹钟',
              hint: _exactAlarms ? '已允许' : '可选，未开启时提醒可能延迟',
              actionLabel: '查看',
              onTap: DeviceDiagnostics.openExactAlarmSettings,
            ),
            _CheckRow(
              ok: _ignoringBattery,
              label: '后台不受限制',
              hint: _ignoringBattery ? '已允许后台运行' : '可选，省电策略可能影响后台提醒',
              actionLabel: '查看',
              onTap: DeviceDiagnostics.openBatterySettings,
            ),
            _CheckRow(
              ok: _channelBanner,
              label: '「日程提醒」横幅',
              hint: _channelBanner ? '通知重要程度较高' : '可选，横幅显示取决于系统通知类别设置',
              actionLabel: '查看',
              onTap: () => DeviceDiagnostics.openChannelSettings(
                'trace_remind_normal_v6',
              ),
            ),
            _CheckRow(
              ok: _fullScreenIntent,
              label: '全屏闹钟权限',
              hint: _fullScreenIntent ? '系统允许全屏通知' : '可选，未开启时闹钟可能仅以通知显示',
              actionLabel: '查看',
              onTap: DeviceDiagnostics.openFullScreenIntentSettings,
            ),
            _CheckRow(
              ok: _canOverlay,
              label: '在其他 App 上方显示',
              hint: _canOverlay ? '允许在其他应用上方显示提醒' : '可选，允许额外的提醒横幅覆盖其他应用',
              actionLabel: '查看',
              onTap: DeviceDiagnostics.openOverlaySettings,
            ),
          ],
          const SizedBox(height: Gap.x3),
          if (store.settings.notificationsEnabled && _notifyAllowed)
            Row(
              children: <Widget>[
                Expanded(
                  child: PillButton(
                  '5 秒后测试闹钟',
                  icon: Icons.alarm_rounded,
                  variant: PillVariant.accent,
                  onTap: () async {
                    await store.notifications.scheduleTestIn(
                      const Duration(seconds: 5),
                      alertMode: AlertMode.alarm,
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('已请求 5 秒后测试闹钟，可返回桌面查看效果。'),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: Gap.x2),
              CircleIconButton(
                icon: Icons.notifications_active_outlined,
                tooltip: '5 秒后测试通知',
                onTap: () async {
                  await store.notifications.scheduleTestIn(
                    const Duration(seconds: 5),
                    alertMode: AlertMode.notification,
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已请求 5 秒后测试普通通知。')),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: Gap.x2),
          PillButton(
            '预览全屏闹钟',
            icon: Icons.fullscreen_rounded,
            variant: PillVariant.ghost,
            onTap: () {
              AlarmBus.fire(
                const AlarmRequest(
                  title: '闹钟预览',
                  body: '这是一条预览，不会保存到日程。',
                  reminderId: 'preview',
                ),
              );
            },
          ),
          const SizedBox(height: Gap.x2),
          Text(
            '仅预览闹钟界面无需通知权限。开启通知后可测试投递，实际时间和展示方式受系统设置影响。',
            style: context.text.labelSmall?.copyWith(
              color: c.inkTertiary,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.ok,
    required this.label,
    required this.hint,
    required this.actionLabel,
    required this.onTap,
  });

  final bool ok;
  final String label;
  final String hint;
  final String actionLabel;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.x2),
      child: Row(
        children: <Widget>[
          Icon(
            ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
            size: 16,
            color: ok ? c.sage : c.inkTertiary,
          ),
          const SizedBox(width: Gap.x2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: context.text.labelMedium?.copyWith(color: c.ink),
                ),
                Text(
                  hint,
                  style: context.text.labelSmall?.copyWith(
                    color: c.inkTertiary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          if (!ok)
            Pressable(
              onTap: onTap,
              borderRadius: Radii.chip,
              child: Text(
                actionLabel,
                style: context.text.labelMedium?.copyWith(
                  color: c.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
