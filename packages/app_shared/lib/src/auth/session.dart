import 'package:app_core/app_core.dart';

/// Who is signed in. Identity only: the businesses they can act in are separate
/// rows, because one login may hold a place in several of them.
class Account {
  const Account({required this.id, this.email});

  final String id;
  final String? email;
}

/// A person's place in one business. The name is a convenience: the business row
/// is the source of truth.
class Membership {
  const Membership({
    required this.businessId,
    required this.businessName,
    required this.role,
  });

  final String businessId;
  final String businessName;
  final BusinessRole role;
}

/// Everything a signed-in person needs before the shell can draw itself.
class Session {
  const Session({
    required this.account,
    required this.fullName,
    required this.memberships,
    this.currentBusinessId,
  });

  final Account account;
  final String fullName;

  /// Ordered by business name, so the switcher is stable.
  final List<Membership> memberships;

  /// The last business picked in this session. Null means "the first one".
  final String? currentBusinessId;

  bool get hasBusiness => memberships.isNotEmpty;

  /// The business with [id], or the first one when [id] is unknown. A stale
  /// selection can therefore never leave the shell without a tenant.
  Membership? memberOf(String? id) {
    if (memberships.isEmpty) return null;
    for (final Membership membership in memberships) {
      if (membership.businessId == id) return membership;
    }
    return memberships.first;
  }

  /// The business the screens should read.
  Membership? get current => memberOf(currentBusinessId);

  bool get canSwitchBusiness => memberships.length > 1;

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
