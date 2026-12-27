import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace/app.dart';
import 'package:trace/data/store.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets('short drag returns, full tear turns one day, reduced=$reduced',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = AppStore();
      await store.load();
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: reduced),
        child: TraceApp(store: store),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-日历')));
      await tester.pumpAndSettle();
      final paper = find.byKey(const ValueKey('day-paper'));
      expect(MediaQuery.disableAnimationsOf(tester.element(paper)), reduced);
      final now = DateTime.now();
      String visibleDay() {
        final ink = find.descendant(of: paper, matching: find.byType(Text));
        return tester.widgetList<Text>(ink).where((t) => t.style?.fontSize == 88).last.data!;
      }
      expect(visibleDay(), '${now.day}');
      await tester.drag(paper, const Offset(0,-28));
      await tester.pumpAndSettle();
      expect(visibleDay(), '${now.day}');
      await tester.drag(paper, const Offset(0,-156));
      await tester.pumpAndSettle();
      expect(visibleDay(), '${DateTime(now.year, now.month, now.day+1).day}');
      expect(tester.takeException(),isNull);
    });
  }
}
