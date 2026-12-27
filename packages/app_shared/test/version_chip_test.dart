import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class _FixedController extends UpdateController {
  _FixedController(this.fixed);

  final UpdateStatus fixed;
  int installs = 0;
  int restarts = 0;

  @override
  UpdateStatus build() => fixed;

  @override
  Future<void> install() async => installs++;

  @override
  Future<void> restart() async => restarts++;
}

const UpdateManifest _manifest = UpdateManifest(
  versionName: '0.1.0',
  versionCode: 5,
  apkUrl: 'https://example.com/stockly.apk',
  sha256:
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  sizeBytes: 18704354,
);

Widget _chip(UpdateStatus status, {double width = 160}) => ProviderScope(
  overrides: [
    updateStatusProvider.overrideWith(() => _FixedController(status)),
  ],
  child: ShadApp(
    theme: AppTheme.light(),
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: width, child: const VersionChip()),
    ),
  ),
);

void main() {
  testWidgets('shows the build number while nothing is newer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _chip(
        const UpdateStatus(
          phase: UpdatePhase.upToDate,
          current: InstalledVersion(name: '0.1.0', code: 4),
        ),
      ),
    );

    expect(find.text('0.1.0+4'), findsOneWidget);
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('replaces it with an update chip that installs on tap', (
    WidgetTester tester,
  ) async {
    final _FixedController controller = _FixedController(
      const UpdateStatus(
        phase: UpdatePhase.available,
        current: InstalledVersion(name: '0.1.0', code: 4),
        manifest: _manifest,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [updateStatusProvider.overrideWith(() => controller)],
        child: ShadApp(
          theme: AppTheme.light(),
          home: const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 160, child: VersionChip()),
          ),
        ),
      ),
    );

    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('Version'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Update available'));
    await tester.pump();
    expect(controller.installs, 1);
  });

  testWidgets('reports progress in the chip and ignores taps while busy', (
    WidgetTester tester,
  ) async {
    final _FixedController controller = _FixedController(
      const UpdateStatus(
        phase: UpdatePhase.downloading,
        current: InstalledVersion(name: '0.1.0', code: 4),
        manifest: _manifest,
        progress: 0.43,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [updateStatusProvider.overrideWith(() => controller)],
        child: ShadApp(
          theme: AppTheme.light(),
          home: const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 160, child: VersionChip()),
          ),
        ),
      ),
    );

    expect(find.text('Downloading 43%'), findsOneWidget);
    await tester.tap(find.text('Downloading 43%'));
    await tester.pump();
    expect(controller.installs, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pre-download says Preparing and still ignores taps', (
    WidgetTester tester,
  ) async {
    final _FixedController controller = _FixedController(
      const UpdateStatus(
        phase: UpdatePhase.downloading,
        current: InstalledVersion(name: '0.1.0', code: 4),
        manifest: _manifest,
        progress: 0.2,
        background: true,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [updateStatusProvider.overrideWith(() => controller)],
        child: ShadApp(
          theme: AppTheme.light(),
          home: const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 160, child: VersionChip()),
          ),
        ),
      ),
    );

    expect(find.text('Preparing 20%'), findsOneWidget);
    await tester.tap(find.text('Preparing 20%'));
    await tester.pump();
    expect(controller.installs, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a patch shows the chip without an APK manifest and restarts on tap',
    (WidgetTester tester) async {
      final _FixedController controller = _FixedController(
        const UpdateStatus(
          phase: UpdatePhase.restartRequired,
          current: InstalledVersion(name: '0.5.1', code: 29),
          patch: true,
          progress: 1,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [updateStatusProvider.overrideWith(() => controller)],
          child: ShadApp(
            theme: AppTheme.light(),
            home: const Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 160, child: VersionChip()),
            ),
          ),
        ),
      );

      expect(find.text('Restart to update'), findsOneWidget);
      await tester.tap(find.text('Restart to update'));
      await tester.pump();
      expect(controller.restarts, 1);
      expect(controller.installs, 0);
    },
  );

  testWidgets('a patch available shows Update available without a manifest', (
    WidgetTester tester,
  ) async {
    final _FixedController controller = _FixedController(
      const UpdateStatus(
        phase: UpdatePhase.available,
        current: InstalledVersion(name: '0.5.1', code: 29),
        patch: true,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [updateStatusProvider.overrideWith(() => controller)],
        child: ShadApp(
          theme: AppTheme.light(),
          home: const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 160, child: VersionChip()),
          ),
        ),
      ),
    );

    expect(find.text('Update available'), findsOneWidget);
    await tester.tap(find.text('Update available'));
    await tester.pump();
    expect(controller.installs, 1);
  });

  testWidgets('a busy chip label uses an ellipsis', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _chip(
        const UpdateStatus(
          phase: UpdatePhase.downloading,
          current: InstalledVersion(name: '0.5.1', code: 29),
          patch: true,
          progress: 0.1,
        ),
      ),
    );

    expect(find.text('Updating…'), findsOneWidget);
    expect(find.textContaining('...'), findsNothing);
  });

  testWidgets('installing uses an ellipsis too', (WidgetTester tester) async {
    await tester.pumpWidget(
      _chip(
        const UpdateStatus(
          phase: UpdatePhase.installing,
          current: InstalledVersion(name: '0.1.0', code: 4),
          manifest: _manifest,
          progress: 1,
        ),
      ),
    );

    expect(find.text('Installing…'), findsOneWidget);
    expect(find.textContaining('...'), findsNothing);
  });

  testWidgets('renders nothing where no updater is configured', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _chip(const UpdateStatus(phase: UpdatePhase.unsupported)),
    );

    expect(find.byType(Text), findsNothing);
  });
}
