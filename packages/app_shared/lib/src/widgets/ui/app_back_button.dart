import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import 'button_label.dart';

/// Returns from a page.
///
/// A page is an address, so leaving it is navigation, not a stack pop: back
/// goes to the address the page was opened from, or — when that is gone, as
/// after a refresh — to the page one step above it (`/inventory/product/p2/edit`
/// goes to `/inventory/product/p2`). The route says where the page was opened
/// from through its `extra`, which is how a bill opened from the till returns to
/// the till while the same bill opened from the history returns to the history.
class AppBackButton extends StatelessWidget {
  const AppBackButton({this.label = 'Back', super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ShadButton.ghost(
        height: 48,
        leading: const Icon(LucideIcons.arrowLeft, size: 15),
        onPressed: () => goBack(context),
        child: ButtonLabel(label),
      ),
    );
  }
}

/// Goes back from whatever page [context] sits in.
///
/// Shared by the back button and the phone's system back gesture so the two
/// cannot disagree about where "back" is.
///
/// This always navigates rather than popping. Popping would be wrong twice
/// over: a page reached with `go` is not on the navigator's stack at all, and
/// where it is on the stack it is the *tab* below it (`/sales` under a bill),
/// which is not where the reader came from.
void goBack(BuildContext context) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router == null) {
    Navigator.maybePop(context);
    return;
  }
  final GoRouterState state = GoRouterState.of(context);
  router.go(AppPath.backTarget(state.uri.path, state.extra));
}
