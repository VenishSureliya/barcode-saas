import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Throwaway entry point: the real app, signed in as the demo owner so the
/// screens can be looked at without Supabase credentials.
///
/// The approval queue is seeded too, because that is the one part of the
/// dashboard that cannot be seen from the demo totals alone.
void main() {
  // Same addresses as the real build, so the preview shows what a link does.
  usePathUrlStrategy();
  trimIconFonts();
  // The link that was opened, read before the app starts (see `main.dart`).
  final String startupLocation = Uri.base.path;
  // The preview has no backend: this shop answers every call in memory, so a
  // save really lands and its confirmation is telling the truth.
  final DemoStore store = DemoStore(
    joins: <JoinRequest>[
      JoinRequest(
        id: 'j1',
        businessId: demoBusinessId,
        userId: '00000000-0000-0000-0000-0000000000e1',
        memberName: 'Rohan Mehta',
        role: BusinessRole.employee,
        status: RequestStatus.pending,
        requestedAt: DateTime(2026, 12, 7, 9, 20),
      ),
    ],
    changes: <ChangeRequest>[
      ChangeRequest(
        id: 'r1',
        businessId: demoBusinessId,
        kind: ChangeKind.add,
        payload: const <String, Object?>{
          'name': 'Paper Cups',
          'unit': 'kg',
          'opening_qty': 4,
          'opening_outlet': demoSecondOutletId,
        },
        requestedBy: '00000000-0000-0000-0000-0000000000e1',
        requesterName: 'Asha Patel',
        status: RequestStatus.pending,
        requestedAt: DateTime(2026, 12, 7, 10, 5),
      ),
      ChangeRequest(
        id: 'r2',
        businessId: demoBusinessId,
        kind: ChangeKind.edit,
        payload: const <String, Object?>{'name': 'Solstice Desk Lamp'},
        requestedBy: '00000000-0000-0000-0000-0000000000e1',
        requesterName: 'Asha Patel',
        status: RequestStatus.pending,
        requestedAt: DateTime(2026, 12, 7, 10, 40),
        productId: 'p2',
      ),
    ],
  );

  runApp(
    signedInApp(
      _Preview(startupLocation: startupLocation),
      store: store,
      repository: store,
    ),
  );
}

class _Preview extends ConsumerWidget {
  const _Preview({this.startupLocation});

  final String? startupLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ref.watch(darkModeProvider)
        ? AppTheme.dark()
        : AppTheme.light();

    return ShadApp(
      title: 'GStock preview',
      theme: theme,
      darkTheme: theme,
      builder: (BuildContext context, Widget? child) => AppPlatformChrome(
        brightness: theme.brightness,
        child: child ?? const SizedBox.shrink(),
      ),
      home: AuthGate(startupLocation: startupLocation),
    );
  }
}
