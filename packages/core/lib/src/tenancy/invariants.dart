import 'role.dart';

/// A business with one owner is deleted by that owner. A business with two or
/// more cannot be deleted by one of them, because the other partner did not
/// agree to lose it.
bool canDeleteBusiness(int activeOwners) => activeOwners == 1;

/// Leaving is the multi-owner path. The sole owner deletes instead, so a
/// business can never be left ownerless.
bool canRequestLeave(int activeOwners) => activeOwners > 1;

/// No owner can remove another owner, and an owner cannot remove themselves
/// through member control. The developer decides a leave request instead.
bool canChangeMemberAccess(BusinessRole targetRole) =>
    targetRole != BusinessRole.owner;

/// Whether the person may approve someone's join request. Any owner may, and
/// only owners may.
bool canDecideJoin(BusinessRole decider) => decider == BusinessRole.owner;

/// An employee proposes; an owner decides. Owners edit directly, so proposing
/// would be a slower way to do the same thing.
bool canProposeChange(BusinessRole requester) =>
    requester == BusinessRole.employee;

/// Whether stock on hand has fallen to its reorder point.
///
/// A product needs a reorder point before it can be low: zero is the database
/// default and means "nobody set a threshold", not "restock at zero". Without
/// this guard every freshly added product counts as low before anyone has had
/// a chance to record its opening stock, which turns the reminder into noise.
bool isLowStock({required double onHand, required double reorderPoint}) =>
    reorderPoint > 0 && onHand <= reorderPoint;
