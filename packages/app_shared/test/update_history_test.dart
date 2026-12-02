import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class _FixedController extends UpdateController {
  _FixedController(this.fixed);

  final UpdateStatus fixed;

  @override
  UpdateStatus build() => fixed;
}

UpdateManifest _manifest() => UpdateManifest.fromJson(<String, dynamic>{
  'versionName': '0.1.0',
  'versionCode': 12,
  'apkUrl': 'https://example.com/gstock.apk',
  'sha256': 'a' * 64,
  'sizeBytes': 1000000,
  'notes': 'Twelve',
  'releases': <Map<String, dynamic>>[
    <String, dynamic>{
      'versionName': '0.1.0',
      'versionCode': 10,
      'notes': 'Ten',
    },
    <String, dynamic>{
      'versionName': '0.1.0',
      'versionCode': 11,
      'notes': 'Eleven',
    },
    <String, dynamic>{
      'versionName': '0.1.0',
      'versionCode': 12,
      'notes': 'Twelve',
    },
  ],
});

Future<void> _pump(WidgetTester tester, UpdateStatus status) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        updateStatusProvider.overrideWith(() => _FixedController(status)),
      ],
      child: ShadApp(
        theme: AppTheme.light(),
        home: Center(child: SizedBox(width: 380, child: const UpdateCard())),
      ),
    ),
  );
}

void main() {
  testWidgets('a skipped version sees every pending release', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      UpdateStatus(
        phase: UpdatePhase.available,
        current: const InstalledVersion(name: '0.1.0', code: 9),
        manifest: _manifest(),
      ),
    );

    expect(find.text('3 updates in this install'), findsOneWidget);
    expect(find.text('0.1.0+10'), findsOneWidget);
    expect(find.text('Ten'), findsOneWidget);
    expect(find.text('Eleven'), findsOneWidget);
    expect(find.text('Twelve'), findsOneWidget);
    expect(find.text('0.1.0+9'), findsNothing);
  });

  testWidgets('one pending release needs no count header', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      UpdateStatus(
        phase: UpdatePhase.available,
        current: const InstalledVersion(name: '0.1.0', code: 11),
        manifest: _manifest(),
      ),
    );

    expect(find.textContaining('updates in this install'), findsNothing);
    expect(find.text('Twelve'), findsOneWidget);
    expect(find.text('Eleven'), findsNothing);
  });

  testWidgets('a pre-downloaded update offers Install', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      UpdateStatus(
        phase: UpdatePhase.ready,
        current: const InstalledVersion(name: '0.1.0', code: 11),
        manifest: _manifest(),
        progress: 1,
      ),
    );

    expect(find.text('Install update'), findsOneWidget);
    expect(find.textContaining('Ready to install'), findsOneWidget);
  });
}
