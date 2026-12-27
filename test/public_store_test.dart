import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace/data/calendar_models.dart';
import 'package:trace/data/models.dart';
import 'package:trace/data/schedule.dart';
import 'package:trace/data/store.dart';
import 'package:trace/services/notifications.dart';

const _key = 'trace_data_v1';

// Isolate storage tests from the background holiday calculation.
class _StorageStore extends AppStore {
  @override
  Future<void> rescheduleAll() async {}
}

class _NotificationProbe extends NoopNotificationService {
  int writes = 0;

  @override
  Future<void> scheduleAll(
    List<ScheduledNotification> entries, {
    Set<int> knownIds = const {},
  }) async {
    writes++;
  }

  @override
  Future<void> cancelAll({Set<int> knownIds = const {}}) async {
    writes++;
  }
}

Future<_StorageStore> _open() async {
  final store = _StorageStore();
  addTearDown(store.dispose);
  await store.load();
  expect(store.ready, isTrue);
  expect(store.storageUnavailable, isFalse);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(sectionTimeOverrides.clear);

  test('首次启动只建立空存档和一个系统收件箱', () async {
    final store = await _open();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), unorderedEquals([_key]));
    final raw = jsonDecode(prefs.getString(_key)!) as Map<String, dynamic>;
    const collections = [
      'reminders',
      'courses',
      'moments',
      'overrides',
      'dayRecords',
      'calendarEntries',
    ];
    expect(raw.keys, unorderedEquals([...collections, 'lists', 'settings']));
    for (final key in collections) {
      expect(raw[key], equals([]), reason: key);
    }
    expect(raw['lists'], [
      {'id': 'inbox', 'name': '收件箱', 'colorIndex': 0, 'icon': 'inbox'},
    ]);
    expect(raw, store.toJson());
    expect(store.listById('inbox').id, 'inbox');
    final draft = await store.loadMomentDraft();
    expect(draft.text, isEmpty);
    expect(draft.images, isEmpty);
    expect(draft.momentId, isNull);
    expect((await _open()).toJson(), raw);
  });

  test('首次设置与缺失字段回退使用相同的非个人化默认值', () async {
    final store = await _open();
    const defaults = {
      'displayName': '',
      'semesterStart': null,
      'totalWeeks': 18,
      'defaultRemindMinutes': 20,
      'notificationsEnabled': false,
      'darkMode': false,
      'permissionsAsked': false,
      'birthday': null,
      'calendarGreetingsEnabled': true,
      'greetingPreferenceVersion': 2,
      'lastCalendarDate': null,
      'sectionTimes': <String, dynamic>{},
    };
    expect(AppSettings().toJson(), defaults);
    expect(AppSettings.fromJson({}).toJson(), defaults);
    expect(store.settings.toJson(), defaults);
    expect(
      AppSettings.fromJson({'notificationsEnabled': true}).notificationsEnabled,
      isTrue,
    );
    final moment = Moment(id: 'm1', text: 'A', createdAt: DateTime.utc(2030));
    expect(moment.toJson().keys, unorderedEquals([
      'id', 'text', 'images', 'createdAt', 'mood', 'tags', 'editedAt',
    ]));
  });

  test('四页记录和课时设置在连续保存后可重载', () async {
    final store = await _open();
    final day = DateTime(2030, 1, 7);
    store.updateSettings(
      AppSettings(
        semesterStart: day,
        sectionTimes: {1: [9, 15, 10, 0]},
      ),
    );
    store.addReminder(
      ReminderItem(
        id: 'r1',
        title: 'A',
        dueAt: day,
        alertMode: AlertMode.alarm,
      ),
    );
    store.addCourse(
      Course(
        id: 'c1',
        name: 'B',
        weekday: day.weekday,
        startSection: 1,
        endSection: 1,
        weeks: [1],
      ),
    );
    store.addMoment(Moment(id: 'm1', text: 'C', createdAt: day));
    store.saveDayRecord(DayRecord(id: 'd1', title: 'D', date: day));
    await store.flush();
    sectionTimeOverrides.clear();

    final restored = await _open();
    expect(restored.toJson(), store.toJson());
    expect(restored.remindersOn(day).single.alertMode, AlertMode.alarm);
    final session = restored.engine.sessionsOn(day).single;
    expect(session.course.name, 'B');
    expect(session.start, day.add(const Duration(hours: 9, minutes: 15)));
    expect(restored.moments.single.text, 'C');
    expect(restored.dayRecords.single.title, 'D');
  });

  test('新建和两条编辑草稿分别保存、读取和清除', () async {
    final store = await _open();
    await store.saveMomentDraft(text: 'A', images: ['a.png']);
    await store.saveMomentDraft(text: 'B', images: [], momentId: 'm1');
    await store.saveMomentDraft(text: '', images: ['c.png'], momentId: 'm2');
    final restored = await _open();
    final draft = await restored.loadMomentDraft();
    expect(draft.text, 'A');
    expect(draft.images, ['a.png']);
    expect(draft.momentId, isNull);
    final first = await restored.loadMomentDraft(momentId: 'm1');
    expect(first.text, 'B');
    expect(first.images, isEmpty);
    expect(first.momentId, 'm1');
    await restored.clearMomentDraft(momentId: 'm1');
    expect((await restored.loadMomentDraft(momentId: 'm1')).text, isEmpty);
    expect((await restored.loadMomentDraft()).text, 'A');
    final second = await restored.loadMomentDraft(momentId: 'm2');
    expect(second.images, ['c.png']);
    expect(second.momentId, 'm2');
    expect(restored.moments, isEmpty);
  });

  const damaged = {
    'JSON 不完整': '{"moments":[{"id":"m1","text":"甲"',
    '单个字段无法解析': '{"moments":[{"id":"m1","createdAt":"invalid"}]}',
  };
  for (final entry in damaged.entries) {
    test('${entry.key}时保留原始存档且不改变通知排程', () async {
      SharedPreferences.setMockInitialValues({_key: entry.value});
      final prefs = await SharedPreferences.getInstance();
      final probe = _NotificationProbe();
      final store = AppStore(notifications: probe);
      addTearDown(store.dispose);
      await store.load();
      expect(store.ready, isTrue);
      expect(store.storageUnavailable, isTrue);
      expect(prefs.getString(_key), entry.value);
      store.addMoment(Moment(id: 'm2', text: 'B', createdAt: DateTime.utc(2030)));
      store.updateSettings(AppSettings(notificationsEnabled: false));
      await store.flush();
      await store.rescheduleAll();
      await prefs.reload();
      expect(utf8.encode(prefs.getString(_key)!), utf8.encode(entry.value));
      expect(probe.writes, 0);
    });
  }
}
