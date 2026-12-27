import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace/app.dart';
import 'package:trace/data/store.dart';
import 'package:trace/core/theme.dart';
import 'package:trace/ui/screens/settings_sheet.dart';

Finder tab(String name) => find.byKey(ValueKey('nav-$name'));

Future<AppStore> openPhone(WidgetTester tester, bool reduced) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final store = AppStore();
  await store.load();
  store.settings.darkMode = reduced;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view)
          .copyWith(disableAnimations: reduced),
      child: TraceApp(store: store),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(tab('日程'));
  expect(MediaQuery.disableAnimationsOf(context), reduced);
  expect(
    Theme.of(context).brightness,
    reduced ? Brightness.dark : Brightness.light,
  );
  return store;
}

void main() {
  for (final reduced in [false, true]) {
    final mode = reduced ? 'dark, reduced motion' : 'light, normal motion';

    testWidgets('rapid taps and drag-out cancellation ($mode)', (tester) async {
      await openPhone(tester, reduced);
      for (final name in ['想法', '课表', '日历', '日程', '课表']) {
        await tester.tap(tab(name));
        await tester.pump(const Duration(milliseconds: 42));
      }
      await tester.pumpAndSettle();
      expect(find.byTooltip('导入课表截图'), findsOneWidget);
      final drag = await tester.startGesture(tester.getCenter(tab('课表')));
      await tester.pump(const Duration(milliseconds: 600));
      final otherTab = tester.getCenter(tab('日程'));
      await drag.moveTo(otherTab);
      await tester.pump(const Duration(milliseconds: 120));
      await drag.moveTo(otherTab - const Offset(0, 130));
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.byTooltip('导入课表截图'), findsOneWidget);
      expect(find.byTooltip('设置'), findsNothing);
      await tester.tap(tab('日历'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('记录重要日子'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings back and unfinished editor recovery ($mode)', (
      tester,
    ) async {
      final store = await openPhone(tester, reduced);
      await tester.tap(find.byTooltip('设置'));
      // The notification diagnostics spinner can outlive the page transition.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SettingsPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byTooltip('新建日程'), findsOneWidget);
      await tester.tap(tab('想法'));
      await tester.pumpAndSettle();
      final initialCount = store.moments.length;
      await tester.tap(find.byTooltip('记录此刻'));
      await tester.pumpAndSettle();
      const draft = '临时想法 · 退回后继续写';
      await tester.enterText(find.byType(TextField).first, draft);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect((await store.loadMomentDraft()).text, draft);
      expect(store.moments, hasLength(initialCount));
      await tester.tap(find.byTooltip('记录此刻'));
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(find.byType(TextField).first);
      expect(input.controller?.text, draft);
      final banner = find.text('接着上次没写完的内容');
      final ink = tester.widget<Text>(banner).style!.color!;
      final paper = tester.element(banner).colors.accentSoft;
      final fg = ink.computeLuminance() + .05;
      final bg = paper.computeLuminance() + .05;
      expect(fg > bg ? fg / bg : bg / fg, greaterThanOrEqualTo(4.5));
      expect(tester.takeException(), isNull);
    });
  }
}
