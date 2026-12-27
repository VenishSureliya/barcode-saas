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

Widget _card(UpdateStatus status, {double width = 320}) => ProviderScope(
  overrides: [
    updateStatusProvider.overrideWith(() => _FixedController(status)),
  ],
  child: ShadApp(
    theme: AppTheme.light(),
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: width, child: const UpdateCard()),
    ),
  ),
);

void main() {
  const UpdateManifest manifest = UpdateManifest(
    versionName: '0.1.0',
    versionCode: 4,
    apkUrl: 'https://example.com/stockly.apk',
    sha256:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    notes: 'Faster scanning',
    sizeBytes: 17720902,
  );

  testWidgets('shows the installed version and one install button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(
        const UpdateStatus(
          phase: UpdatePhase.available,
          current: InstalledVersion(name: '0.1.0', code: 3),
          manifest: manifest,
        ),
      ),
    );

    expect(find.text('Installed 0.1.0+3'), findsOneWidget);
    expect(find.text('Faster scanning'), findsOneWidget);
    expect(find.text('Version 0.1.0+4 is ready (16.9 MB)'), findsOneWidget);
    expect(find.text('Download and install'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers the manual check while idle', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(
        const UpdateStatus(
          phase: UpdatePhase.idle,
          current: InstalledVersion(name: '0.1.0', code: 3),
        ),
      ),
    );

    expect(find.text('Version 0.1.0+3'), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.textContaining('Download and install'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pre-downloaded patch offers Restart, not Install', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(
        const UpdateStatus(
          phase: UpdatePhase.available,
          current: InstalledVersion(name: '0.5.1', code: 29),
          patch: true,
          message:
              'A small update is ready. Download it and restart GStock; '
              'nothing is reinstalled.',
        ),
      ),
    );

    expect(find.text('Installed 0.5.1+29'), findsOneWidget);
    expect(find.textContaining('nothing is reinstalled'), findsOneWidget);
    expect(find.text('Download update'), findsOneWidget);
    expect(find.text('Download and install'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a downloaded patch asks for a restart', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(
        const UpdateStatus(
          phase: UpdatePhase.restartRequired,
          current: InstalledVersion(name: '0.5.1', code: 29),
          patch: true,
          progress: 1,
        ),
      ),
    );

    expect(find.text('Installed 0.5.1+29'), findsOneWidget);
    expect(find.text('Restart app'), findsOneWidget);
    expect(find.textContaining('no reinstall needed'), findsOneWidget);
    expect(find.text('Install update'), findsNothing);
  });

  testWidgets('a check in progress uses an ellipsis, not three dots', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(
        const UpdateStatus(
          phase: UpdatePhase.checking,
          current: InstalledVersion(name: '0.1.0', code: 3),
        ),
      ),
    );

    expect(find.text('Checking for updates…'), findsOneWidget);
    expect(find.text('Checking…'), findsOneWidget);
    expect(find.textContaining('...'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a patch download uses an ellipsis in its status and button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(
        const UpdateStatus(
          phase: UpdatePhase.downloading,
          current: InstalledVersion(name: '0.5.1', code: 29),
          patch: true,
        ),
      ),
    );

    expect(find.text('Downloading the update…'), findsOneWidget);
    expect(find.text('Downloading…'), findsOneWidget);
    expect(find.textContaining('...'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders nothing where no updater is configured', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _card(const UpdateStatus(phase: UpdatePhase.unsupported)),
    );

    expect(find.text('Check for updates'), findsNothing);
    expect(find.textContaining('Version'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
