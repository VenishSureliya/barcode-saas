import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// The label a business key is issued for.
///
/// A key is either for an employee or for a co-owner, even though the role
/// itself is stored as [BusinessRole.owner].
String keyRoleLabel(BusinessRole role) =>
    role == BusinessRole.owner ? 'Co-owner' : 'Employee';

/// The one chip used for a person's role or a key's role.
class RoleChip extends StatelessWidget {
  const RoleChip({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ShadBadge.secondary(child: Text(label));
  }
}

/// A name with its role chip directly beside it, instead of pushed to the far
/// edge of the row.
class NameWithRole extends StatelessWidget {
  const NameWithRole({
    required this.name,
    required this.role,
    this.style,
    this.maxLines = 1,
    super.key,
  });

  final String name;
  final BusinessRole role;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            name,
            style: style ?? theme.bodyStrong,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: Space.sm),
        RoleChip(label: role.label),
      ],
    );
  }
}
