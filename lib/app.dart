import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'data/store.dart';
import 'services/alarm_bridge.dart';
import 'services/alarm_bus.dart';
import 'ui/screens/alarm_screen.dart';
import 'ui/shell.dart';
import 'ui/widgets/common.dart';

class TraceApp extends StatefulWidget {
  const TraceApp({super.key, required this.store});

  final AppStore store;

  @override
  State<TraceApp> createState() => _TraceAppState();
}

class _TraceAppState extends State<TraceApp> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  bool _alarmOpen = false;

  @override
  void initState() {
    super.initState();
    AlarmBus.current.addListener(_onAlarm);
    // 冷启动时，只在真正由闹钟拉起时才处理；正常打开 APP 不响应。
    // 问题根源：addPostFrameCallback 中的 _onAlarm() 会读取 AlarmBus.current.value，
    // 即使是正常启动，如果 AlarmBus 有残留值就会弹全屏。
    // 修复：移除这个自动调用，只依赖 AlarmBridge/AlarmBus 主动 fire 的事件。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final pending = await AlarmBridge.takePending();
      if (!mounted) return;
      if (pending != null) {
        AlarmBus.fire(pending);
      } else {
        _maybeAskPermissions();
      }
    });
  }

  @override
  void dispose() {
    AlarmBus.current.removeListener(_onAlarm);
    super.dispose();
  }

  Future<void> _maybeAskPermissions() async {
    final store = widget.store;
    if (store.storageUnavailable || kIsWeb || !Platform.isAndroid) return;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted || _alarmOpen || store.settings.permissionsAsked ||
        store.settings.notificationsEnabled) {
      return;
    }
    final navigator = _navigator.currentState;
    if (navigator == null || navigator.canPop()) return;
    final optedIn = await showModalBottomSheet<bool>(
      context: navigator.context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PermissionsSheet(),
    );
    if (!mounted) return;
    final granted = optedIn == true && await store.notifications.requestPermission();
    if (!mounted) return;
    store.updateSettings(store.settings.copy()
      ..permissionsAsked = true
      ..notificationsEnabled = granted);
    if (optedIn == true && !granted) {
      _messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('通知未开启。可在「设置」的通知体检中查看系统权限。')),
      );
    }
  }

  void _onAlarm() {
    final request = AlarmBus.current.value;
    if (request == null) return;
    if (_alarmOpen) return;
    _alarmOpen = true;
    _navigator.currentState?.push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (context, animation, secondaryAnimation) =>
            AlarmScreen(request: request),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    ).whenComplete(() {
      _alarmOpen = false;
      final next = AlarmBus.current.value;
      if (identical(next, request) || (request.token != null && next?.token == request.token)) {
        AlarmBus.clear();
      } else if (mounted) {
        _onAlarm();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ChangeNotifierProvider<AppStore>.value(
      value: store,
      child: Consumer<AppStore>(
        builder: (context, store, _) {
          final dark = store.settings.darkMode;
          return MaterialApp(
            navigatorKey: _navigator,
            scaffoldMessengerKey: _messenger,
            title: '时迹',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            home: store.storageUnavailable
                ? Scaffold(body: SafeArea(child: Center(child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('暂时无法读取本机存档'),
                      const Text('原存档已保留，写入与提醒重排已暂停。'),
                      TextButton(onPressed: store.load, child: const Text('重新读取')),
                    ]),
                  ))))
                : const AppShell(),
            builder: (context, child) {
              // Keep the design honest on phones that request huge text sizes.
              final scale = MediaQuery.textScalerOf(context).clamp(
                minScaleFactor: 0.9,
                maxScaleFactor: 1.2,
              );
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: scale),
                child: child ?? const SizedBox.shrink(),
              );
            },
          );
        },
      ),
    );
  }
}

/// The sheet itself never invokes Android settings or asks for permission.
class _PermissionsSheet extends StatelessWidget {
  const _PermissionsSheet();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlassPanel(
      radius: Radii.sheet,
      strong: true,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x3, Gap.x5, Gap.x3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.lineStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: Gap.x5),
              Text('需要时迹提醒你吗？', style: context.text.titleLarge),
              const SizedBox(height: Gap.x2),
              Text(
                '开启后可收到日程、课前提醒和节日祝福。跳过也可以照常记录，之后可在设置中开启。',
                style: context.text.bodyMedium?.copyWith(height: 1.6),
              ),
              const SizedBox(height: Gap.x3),
              Text(
                '这里只申请通知权限。精确闹钟、全屏和上层显示可在「通知体检」中按需设置。',
                style: context.text.bodySmall?.copyWith(height: 1.6),
              ),
              const SizedBox(height: Gap.x5),
              PrimaryButton(
                label: '开启通知',
                icon: Icons.notifications_active_outlined,
                onTap: () => Navigator.of(context).pop(true),
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('暂时跳过'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
