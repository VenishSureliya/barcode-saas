/// Who is signed in and which shop they belong to.
///
/// Deliberately free of Supabase types: widgets and tests deal in these two
/// classes, and the SDK only appears inside [AuthRepository].
class Account {
  const Account({this.email});

  final String? email;
}

enum MemberRole {
  owner('Owner'),
  manager('Manager'),
  staff('Staff');

  const MemberRole(this.label);

  final String label;

  /// Anything unexpected is treated as the least privileged role.
  static MemberRole parse(Object? raw) => switch (raw) {
    'owner' => owner,
    'manager' => manager,
    _ => staff,
  };
}

class Membership {
  const Membership({
    required this.orgId,
    required this.orgName,
    required this.fullName,
    required this.role,
  });

  final String orgId;
  final String orgName;
  final String fullName;
  final MemberRole role;

  /// Only owners and managers create invite codes; the database enforces the
  /// same rule, this is just so the UI does not offer what would fail.
  bool get canInvite => role != MemberRole.staff;

  /// `VS` for "Venish Sureliya", `V` for one name.
  String get initials {
    final List<String> parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final String first = parts.first.substring(0, 1);
    if (parts.length == 1) return first.toUpperCase();
    return (first + parts[1].substring(0, 1)).toUpperCase();
  }
}
