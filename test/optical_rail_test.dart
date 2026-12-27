import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace/app.dart';
import 'package:trace/data/store.dart';
import 'package:trace/ui/widgets/optical_glass.dart';
import 'package:trace/ui/widgets/glass_rail.dart';
import 'package:trace/ui/widgets/glass.dart';

void main() {
  for (final highContrast in [true, false]) {
    testWidgets(
      'Accessible glass fallback keeps selection, drag and cancel (high contrast=$highContrast)',
      (tester) async {
        tester.view.physicalSize = const Size(370, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final budget = OpticalGlass.budget.value;
        addTearDown(() => OpticalGlass.budget.value = budget);
        OpticalGlass.budget.value = highContrast;
        SharedPreferences.setMockInitialValues({});
        final store = AppStore();
        await store.load();
        store.settings.darkMode = !highContrast;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
              highContrast: highContrast,
              disableAnimations: !highContrast,
            ),
            child: TraceApp(store: store),
          ),
        );
        await tester.pumpAndSettle();
        Finder tab(String label) => find.byKey(ValueKey('nav-$label'));
        final context = tester.element(tab('日程'));
        expect(MediaQuery.highContrastOf(context), highContrast);
        expect(OpticalGlass.allowed(context), isFalse);
        expect(find.byType(GlassLens), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        for (final name in ['日程', '想法', '课表', '日历']) {
          expect(
            find.descendant(
              of: find.byType(GlassRail),
              matching: find.bySemanticsLabel(name),
            ),
            findsOneWidget,
          );
        }
        final start = tester.getCenter(tab('日程'));
        final end = tester.getCenter(tab('日历'));
        final drag = await tester.startGesture(start);
        await tester.pump(const Duration(milliseconds: 620));
        await drag.moveTo(end);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byTooltip('设置'), findsOneWidget);
        await drag.up();
        await tester.pumpAndSettle();
        expect(find.byTooltip('记录重要日子'), findsOneWidget);
        final cancel = await tester.startGesture(end);
        await tester.pump(const Duration(milliseconds: 620));
        await cancel.moveTo(start);
        await cancel.moveTo(start - const Offset(0, 100));
        await cancel.up();
        await tester.pumpAndSettle();
        expect(find.byTooltip('记录重要日子'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
