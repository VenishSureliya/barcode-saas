import 'dart:async';

import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/pull_to_refresh.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  testWidgets('refreshing types its dots in the gap above the page', (
    WidgetTester tester,
  ) async {
    final Completer<void> done = Completer<void>();

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PullToRefresh(
          onRefresh: () => done.future,
          child: const SingleChildScrollView(
            physics: AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            child: SizedBox(height: 300, child: Text('page')),
          ),
        ),
      ),
    );
    await tester.pump();

    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.text('page')),
    );
    await gesture.moveBy(const Offset(0, 140));
    await tester.pump();

    expect(find.text('Release to refresh'), findsOneWidget);

    await gesture.up();
    await tester.pump();

    // The page is held open, the instruction becomes "Refreshing", and the
    // three dots are already in the tree, waiting their turn.
    expect(find.text('Refreshing'), findsOneWidget);
    expect(find.text('.'), findsNWidgets(3));
    expect(tester.hasRunningAnimations, isTrue);

    done.complete();
    await tester.pumpAndSettle();

    expect(find.text('Refreshing'), findsNothing);
    expect(find.text('.'), findsNothing);
  });
}
