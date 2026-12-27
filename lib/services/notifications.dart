import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import 'alarm_bridge.dart';
import 'notification_bridge.dart';
import 'alarm_bus.dart';

class ScheduledNotification {
  const ScheduledNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    this.alertMode = AlertMode.notification,
    this.importance = 0,
    this.payload,
  });

  final int id;
  final String title;
  final String body;
  final DateTime at;
  final AlertMode alertMode;

  /// 0 = 普通, 1 = 重要, 2 = 紧急。只有「通知」模式会用它挑渠道，
  /// 「闹钟」模式始终走高优先级渠道。
  final int importance;

  /// 点开通知时要交给 App 的载荷；闹钟模式用它拉起全屏闹钟界面。
  final String? payload;
}

abstract class NotificationService {
  Future<void> initialize();

  Future<bool> requestPermission();

  Future<void> scheduleAll(
    List<ScheduledNotification> entries, {
    Set<int> knownIds = const {},
  });

  Future<void> cancelAll({Set<int> knownIds = const {}});

  /// 5 秒后弹一条测试提醒，用来确认后台能不能收到。
  Future<void> scheduleTestIn(
    Duration delay, {
    AlertMode alertMode = AlertMode.alarm,
  });

  /// 系统层面是否允许本应用发通知。
  Future<bool> canNotify();

  Future<void> showNow({
    required String title,
    required String body,
    AlertMode alertMode = AlertMode.notification,
  });
}

/// Used on platforms/tests where notifications are unavailable.
class NoopNotificationService implements NotificationService {
  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> scheduleAll(
    List<ScheduledNotification> entries, {
    Set<int> knownIds = const {},
  }) async {}

  @override
  Future<void> scheduleTestIn(
    Duration delay, {
    AlertMode alertMode = AlertMode.alarm,
  }) async {}

  @override
  Future<bool> canNotify() async => false;

  @override
  Future<void> cancelAll({Set<int> knownIds = const {}}) async {}

  @override
  Future<void> showNow({
    required String title,
    required String body,
    AlertMode alertMode = AlertMode.notification,
  }) async {}
}

class LocalNotificationService implements NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  Future<void>? _initializing;
  Future<void> _scheduleQueue = Future<void>.value();

  Future<void> _serialize(Future<void> Function() action) {
    final next = _scheduleQueue
        .catchError((Object e) {
          debugPrint('schedule failed: ${e.runtimeType}');
        })
        .then((_) => action());
    _scheduleQueue = next;
    return next;
  }

  bool get available => _initialized;

  /// 已交给原生闹钟服务排程的「普通提醒」，取消时要一并清掉。
  final List<int> _nativeIds = <int>[];

  // 渠道一旦创建，重要级就不可修改，所以按用途拆成三个独立渠道，
  // 避免被历史版本创建的低优先级渠道「锁死」在通知栏里。
  static final AndroidNotificationDetails _normal = AndroidNotificationDetails(
    // 老渠道建好之后重要级就固定了，这里换 v4，确保横幅、锁屏、声音全部强制生效。
    'trace_remind_normal_v4',
    '日程提醒',
    channelDescription: '日程和课前提醒，展示方式由系统通知设置决定',
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    enableVibration: true,
    category: AndroidNotificationCategory.reminder,
    visibility: NotificationVisibility.private,
    ticker: '时迹 · 日程提醒',
    // 强制显示：即使 DND 模式也要显示（但不响铃）
    showWhen: true,
    when: null,
    styleInformation: BigTextStyleInformation(''),
  );

  static final AndroidNotificationDetails _important =
      AndroidNotificationDetails(
        'trace_remind_important',
        '日程提醒 · 重要',
        channelDescription: '重要日程，横幅弹出、震动并播放提示音',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        vibrationPattern: Int64List.fromList(<int>[0, 260, 160, 260]),
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.private,
        styleInformation: BigTextStyleInformation(''),
      );

  static final AndroidNotificationDetails _alarm = AndroidNotificationDetails(
    'trace_alarm_ring',
    '日程闹钟',
    channelDescription: '闹钟提醒，全屏显示受系统设置限制',
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('trace_alarm'),
    enableVibration: true,
    vibrationPattern: Int64List.fromList(<int>[0, 700, 300, 700]),
    category: AndroidNotificationCategory.alarm,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    fullScreenIntent: true,
    ticker: '时迹 · 日程闹钟',
    styleInformation: BigTextStyleInformation(''),
  );

  static const DarwinNotificationDetails _darwinNormal =
      DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
      );

  static const DarwinNotificationDetails _darwinAlarm =
      DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      );

  NotificationDetails _detailsFor(ScheduledNotification entry) {
    final AndroidNotificationDetails android;
    if (entry.alertMode == AlertMode.alarm) {
      android = _alarm;
    } else if (entry.importance >= 1) {
      android = _important;
    } else {
      android = _normal;
    }
    final darwin = entry.alertMode == AlertMode.alarm
        ? _darwinAlarm
        : _darwinNormal;
    return NotificationDetails(android: android, iOS: darwin, macOS: darwin);
  }

  @override
  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initializing ??= _initialize().whenComplete(
      () => _initializing = null,
    );
  }

  Future<void> _initialize() async {
    if (_initialized) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(await _resolveLocation());
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/trace_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          web: WebInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: _onResponse,
        onDidReceiveBackgroundNotificationResponse: _onBackgroundResponse,
      );
      _initialized = true;
      await _ensureChannels();
    } catch (error) {
      debugPrint('notifications unavailable: ${error.runtimeType}');
    }
  }

  /// 通知被点开（或全屏意图把 App 拽到前台）时，把载荷交给 UI 层。
  static void _handlePayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    final parts = payload.split('|');
    if (parts.length < 3 || parts[0] != 'alarm') return;
    AlarmBus.fire(
      AlarmRequest(
        title: parts[1],
        body: parts[2],
        reminderId: parts.length > 3 ? parts[3] : null,
      ),
    );
  }

  static void _onResponse(NotificationResponse response) =>
      _handlePayload(response.payload);

  @pragma('vm:entry-point')
  static void _onBackgroundResponse(NotificationResponse response) =>
      _handlePayload(response.payload);

  /// 主动创建渠道，确保「横幅弹出 + 声音」一开始就是开启状态。
  Future<void> _ensureChannels() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    for (final details in <AndroidNotificationDetails>[
      _normal,
      _important,
      _alarm,
    ]) {
      try {
        await android.createNotificationChannel(
          AndroidNotificationChannel(
            details.channelId,
            details.channelName,
            description: details.channelDescription,
            importance: details.importance,
            playSound: true,
            enableVibration: true,
            sound: details.sound,
            audioAttributesUsage: details.audioAttributesUsage,
          ),
        );
      } catch (error) {
        debugPrint(
          'createNotificationChannel(${details.channelId}) failed: ${error.runtimeType}',
        );
      }
    }
  }

  Future<tz.Location> _resolveLocation() async {
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      return tz.getLocation(name);
    } catch (_) {
      // Fall back to a location matching the current UTC offset.
      final offset = DateTime.now().timeZoneOffset;
      for (final name in tz.timeZoneDatabase.locations.keys) {
        final location = tz.timeZoneDatabase.locations[name]!;
        final now = tz.TZDateTime.now(location);
        if (now.timeZoneOffset == offset) return location;
      }
      return tz.UTC;
    }
  }

  @override
  Future<bool> requestPermission() async {
    await initialize();
    if (!_initialized) return false;
    try {
      if (kIsWeb) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  WebFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        // Special permissions are separate, optional actions in diagnostics.
        if (await android.areNotificationsEnabled() ?? false) return true;
        if (await android.requestNotificationsPermission() != true) return false;
        return await android.areNotificationsEnabled() ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return true;
    } catch (error) {
      debugPrint('requestPermission failed: ${error.runtimeType}');
      return false;
    }
  }

  /// 最近一次排程结果，设置页的「通知体检」会读它。
  int lastScheduled = 0;
  int lastFailed = 0;

  /// 闹钟模式用 `alarmClock`（setAlarmClock，Doze 也照响），普通提醒优先精确、退到非精确。
  /// 修复：只有明确的 alertMode.alarm 才走闹钟路径，importance 不再影响判断。
  List<AndroidScheduleMode> _modesFor(ScheduledNotification entry) {
    if (entry.alertMode == AlertMode.alarm) {
      return const <AndroidScheduleMode>[
        AndroidScheduleMode.alarmClock,
        AndroidScheduleMode.exactAllowWhileIdle,
        AndroidScheduleMode.inexactAllowWhileIdle,
      ];
    }
    return const <AndroidScheduleMode>[
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ];
  }

  @override
  Future<void> scheduleAll(
    List<ScheduledNotification> entries, {
    Set<int> knownIds = const {},
  }) => _serialize(() => _replaceSchedules(entries, knownIds));

  Future<void> _replaceSchedules(
    List<ScheduledNotification> entries,
    Set<int> knownIds,
  ) async {
    await initialize();
    if (!_initialized) {
      lastScheduled = 0;
      lastFailed = entries.length;
      return;
    }
    try {
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('cancelAll failed: ${error.runtimeType}');
    }

    if (NotificationBridge.supported) {
      await NotificationBridge.cancelManaged(knownIds);
    }
    _nativeIds.clear();
    // Android permissions can be revoked outside the app between launches.
    if (!await canNotify()) {
      lastScheduled = 0;
      lastFailed = entries.length;
      return;
    }
    var scheduled = 0;
    var failed = 0;
    final now = DateTime.now();
    for (final entry in entries) {
      // 修复启动响铃：跳过已经过期的闹钟，防止 AlarmManager 立即触发
      if (entry.at.isBefore(now)) {
        continue;
      }
      // 闹钟模式交给系统闹钟服务：只有它能做到「到点直接全屏」。
      // 1.0.8 起回到 1.0.3 的通知模型：只有「闹钟」模式走系统闹钟，
      // 普通提醒仍用通知通道（横幅 + 声音），不打扰全天。
      if (entry.alertMode == AlertMode.alarm && AlarmBridge.supported) {
        await AlarmBridge.schedule(
          id: entry.id,
          at: entry.at,
          title: entry.title,
          body: entry.body,
          managed: true,
        );
        scheduled++;
        continue;
      }
      // 普通提醒：同样用系统闹钟级的唤醒（setAlarmClock），
      // 但到点只投递一条普通通知（横幅 + 提示音），不抢屏幕。
      // 这样才不会被国产 ROM 的「后台广播限制」掐断 —— 以前正是链路断在这里。
      if (entry.alertMode == AlertMode.notification &&
          NotificationBridge.supported) {
        final ok = await NotificationBridge.schedule(
          id: entry.id,
          at: entry.at,
          title: entry.title,
          body: entry.body,
          managed: true,
        );
        if (ok) {
          _nativeIds.add(entry.id);
          scheduled++;
          continue;
        }
        debugPrint(
          'native notification bridge unavailable, fallback to plugin',
        );
      }

      var done = false;
      for (final mode in _modesFor(entry)) {
        try {
          await _plugin.zonedSchedule(
            id: entry.id,
            title: entry.title,
            body: entry.body,
            scheduledDate: tz.TZDateTime.from(entry.at, tz.local),
            notificationDetails: _detailsFor(entry),
            androidScheduleMode: mode,
            payload: entry.payload,
          );
          done = true;
          break;
        } on PlatformException catch (error) {
          // 精确闹钟未授权时系统会抛 here，退到下一档继续排，不能整批放弃。
          debugPrint('zonedSchedule(${mode.name}) failed: ${error.code}');
        } catch (error) {
          debugPrint('zonedSchedule(${mode.name}) failed: ${error.runtimeType}');
        }
      }
      if (done) {
        scheduled++;
      } else {
        failed++;
      }
    }
    lastScheduled = scheduled;
    lastFailed = failed;
    debugPrint('scheduled $scheduled / failed $failed');
  }

  /// 5 秒后弹一条测试通知，用来确认「App 退到后台还能不能收到」。
  Future<void> scheduleTestIn(
    Duration delay, {
    AlertMode alertMode = AlertMode.alarm,
  }) async {
    await initialize();
    if (!_initialized) return;
    final at = DateTime.now().add(delay);
    if (alertMode == AlertMode.alarm && AlarmBridge.supported) {
      await AlarmBridge.schedule(
        id: 990001,
        at: at,
        title: '时迹 · 测试闹钟',
        body: '看到这条说明到点会直接全屏响铃。',
      );
      return;
    }
    if (alertMode == AlertMode.notification && NotificationBridge.supported) {
      await NotificationBridge.schedule(
        id: 990002,
        at: at,
        title: '时迹 · 测试通知',
        body: '看到这条说明后台提醒是通的。退出 App 也能收到就对了。',
      );
      return;
    }
    final entry = ScheduledNotification(
      id: 990001,
      title: alertMode == AlertMode.alarm ? '⏰ 时迹 · 测试闹钟' : '时迹 · 测试通知',
      body: '看到这条说明后台提醒是通的。退出 App 也能收到就对了。',
      at: at,
      alertMode: alertMode,
      importance: 2,
      payload: alertMode == AlertMode.alarm
          ? 'alarm|时迹 · 测试闹钟|看到这条说明后台提醒是通的。退出 App 也能收到就对了。'
          : null,
    );
    for (final mode in _modesFor(entry)) {
      try {
        await _plugin.zonedSchedule(
          id: entry.id,
          title: entry.title,
          body: entry.body,
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: _detailsFor(entry),
          androidScheduleMode: mode,
        );
        return;
      } catch (error) {
        debugPrint('scheduleTest(${mode.name}) failed: ${error.runtimeType}');
      }
    }
  }

  @override
  Future<bool> canNotify() async {
    await initialize();
    if (!_initialized) return false;
    if (kIsWeb) return true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? false;
      }
      return true;
    } catch (error) {
      debugPrint('canNotify failed: ${error.runtimeType}');
      return false;
    }
  }

  @override
  Future<void> cancelAll({Set<int> knownIds = const {}}) =>
      _serialize(() async {
        if (NotificationBridge.supported)
          await NotificationBridge.cancelManaged(knownIds);
        _nativeIds.clear();
        if (_initialized) await _plugin.cancelAll();
      });

  @override
  Future<void> showNow({
    required String title,
    required String body,
    AlertMode alertMode = AlertMode.notification,
  }) async {
    if (alertMode == AlertMode.notification && NotificationBridge.supported) {
      final ok = await NotificationBridge.postNow(title: title, body: body);
      if (ok) return;
    }
    await initialize();
    if (!_initialized) return;
    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: _detailsFor(
          ScheduledNotification(
            id: 0,
            title: title,
            body: body,
            at: DateTime.now(),
            alertMode: alertMode,
          ),
        ),
        payload: alertMode == AlertMode.alarm ? 'alarm|$title|$body' : null,
      );
    } catch (error) {
      debugPrint('showNow failed: ${error.runtimeType}');
    }
  }
}
