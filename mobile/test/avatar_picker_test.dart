import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/widgets/profile.dart';
import 'package:riffrush/widgets/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'four batches show every animal and browsing leaves the saved avatar alone',
    (tester) async {
      SharedPreferences.setMockInitialValues({'nickname': '乐手', 'avatar': 23});
      final state = AppState(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => editProfile(context, state),
                child: const Text('资料'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('资料'));
      await tester.pumpAndSettle();
      final seen = <int>{};
      for (var page = 0; page < 4; page++) {
        final batch = tester
            .widgetList<Avatar>(
              find.descendant(
                of: find.byType(Wrap),
                matching: find.byType(Avatar),
              ),
            )
            .map((animal) => animal.index)
            .toList();
        expect(batch.length, 6);
        expect(seen.intersection(batch.toSet()), isEmpty);
        seen.addAll(batch);
        await tester.tap(find.byTooltip(avatarNames[batch.first]));
        await tester.pumpAndSettle();
        expect(find.text(avatarNames[batch.first]), findsOneWidget);
        await tester.tap(find.text('换一批'));
        await tester.pumpAndSettle();
      }
      expect(seen.length, avatarNames.length);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(state.avatar, 23);
      state.dispose();
    },
  );
}
