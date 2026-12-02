import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/button_label.dart';
import 'app_permission.dart';

/// The rationale sheet before Android's own screen.
///
/// "Allow" does not grant anything by itself: it opens the system screen where
/// the person flips the switch. "Not now", a dismissed sheet and a refusal are
/// remembered by the gate, so the ask never becomes a nag; the update flow
/// still asks in context when an update is actually waiting.
Future<bool> showPermissionDialog(
  BuildContext context,
  AppPermission permission,
) async {
  final bool? allowed = await showShadDialog<bool>(
    context: context,
    builder: (BuildContext context) => AppDialog(
      title: Semantics(header: true, child: Text(permission.title)),
      description: Text(permission.reason),
      maxWidth: 420,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: () => Navigator.of(context).pop(false),
          child: const ButtonLabel('Not now'),
        ),
        ShadButton(
          height: 48,
          onPressed: () => Navigator.of(context).pop(true),
          child: const ButtonLabel('Allow'),
        ),
      ],
    ),
  );
  return allowed ?? false;
}
