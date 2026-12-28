import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('BusinessRole', () {
    test('parses the two database values', () {
      expect(BusinessRole.parse('owner'), BusinessRole.owner);
      expect(BusinessRole.parse('employee'), BusinessRole.employee);
    });

    test('treats anything unexpected as the least privileged role', () {
      expect(BusinessRole.parse(null), BusinessRole.employee);
      expect(BusinessRole.parse('manager'), BusinessRole.employee);
      expect(BusinessRole.parse('admin'), BusinessRole.employee);
    });
  });

  group('can', () {
    test('an owner can do everything', () {
      for (final BusinessAction action in BusinessAction.values) {
        expect(can(BusinessRole.owner, action), isTrue, reason: action.name);
      }
    });

    test('an employee runs the floor but does not manage the business', () {
      const List<BusinessAction> allowed = <BusinessAction>[
        BusinessAction.viewCatalogue,
        BusinessAction.recordSale,
        BusinessAction.viewReports,
        BusinessAction.proposeCatalogueChange,
        BusinessAction.createSupplier,
        BusinessAction.recordPurchase,
        BusinessAction.manageCustomers,
        BusinessAction.recordExpense,
      ];
      const List<BusinessAction> refused = <BusinessAction>[
        BusinessAction.editCatalogueDirectly,
        BusinessAction.transferStock,
        BusinessAction.manageTeam,
        BusinessAction.decideJoinRequests,
        BusinessAction.decideChangeRequests,
        BusinessAction.manageOutlets,
        BusinessAction.viewActivity,
        BusinessAction.deleteBusiness,
        BusinessAction.requestLeave,
        BusinessAction.manageSuppliers,
        BusinessAction.decideExpenses,
      ];

      for (final BusinessAction action in allowed) {
        expect(can(BusinessRole.employee, action), isTrue, reason: action.name);
      }
      for (final BusinessAction action in refused) {
        expect(
          can(BusinessRole.employee, action),
          isFalse,
          reason: action.name,
        );
      }
    });

    test('every action is covered by the matrix', () {
      for (final BusinessAction action in BusinessAction.values) {
        expect(() => can(BusinessRole.employee, action), returnsNormally);
      }
    });
  });

  group('ownership invariants', () {
    test('a sole owner deletes, never leaves', () {
      expect(canDeleteBusiness(1), isTrue);
      expect(canRequestLeave(1), isFalse);
    });

    test('a co-owned business cannot be deleted or left alone', () {
      expect(canDeleteBusiness(2), isFalse);
      expect(canRequestLeave(2), isTrue);
      expect(canDeleteBusiness(5), isFalse);
    });

    test('an owner is never removed by member control', () {
      expect(canChangeMemberAccess(BusinessRole.owner), isFalse);
      expect(canChangeMemberAccess(BusinessRole.employee), isTrue);
    });

    test('only an owner decides a join or a change', () {
      expect(canDecideJoin(BusinessRole.owner), isTrue);
      expect(canDecideJoin(BusinessRole.employee), isFalse);
      expect(canProposeChange(BusinessRole.employee), isTrue);
      expect(canProposeChange(BusinessRole.owner), isFalse);
    });
  });

  group('low stock', () {
    test('a product with no reorder point is never low', () {
      // Zero is the column default: the shop never set a threshold, so a
      // freshly added product with no stock must not appear in the reminder.
      expect(isLowStock(onHand: 0, reorderPoint: 0), isFalse);
      expect(isLowStock(onHand: 12, reorderPoint: 0), isFalse);
    });

    test('a product at or under its reorder point is low', () {
      expect(isLowStock(onHand: 0, reorderPoint: 5), isTrue);
      expect(isLowStock(onHand: 5, reorderPoint: 5), isTrue);
      expect(isLowStock(onHand: 4.5, reorderPoint: 5), isTrue);
    });

    test('stock above the reorder point is fine', () {
      expect(isLowStock(onHand: 5.5, reorderPoint: 5), isFalse);
      expect(isLowStock(onHand: 40, reorderPoint: 5), isFalse);
    });
  });

  group('request status', () {
    test('only a pending request is decidable', () {
      expect(RequestStatus.pending.isDecidable, isTrue);
      expect(RequestStatus.approved.isDecidable, isFalse);
      expect(RequestStatus.rejected.isDecidable, isFalse);
      expect(RequestStatus.cancelled.isDecidable, isFalse);
    });

    test('a decision maps to exactly one status', () {
      expect(RequestStatus.fromDecision(approve: true), RequestStatus.approved);
      expect(
        RequestStatus.fromDecision(approve: false),
        RequestStatus.rejected,
      );
      expect(
        const RequestDecision(approve: true).status,
        RequestStatus.approved,
      );
    });

    test('unknown values read as pending rather than as a decision', () {
      expect(RequestStatus.parse('whatever'), RequestStatus.pending);
      expect(RequestStatus.parse('approved'), RequestStatus.approved);
    });
  });

  group('ChangeKind', () {
    test('parses and labels the three catalogue changes', () {
      expect(ChangeKind.parse('add'), ChangeKind.add);
      expect(ChangeKind.parse('delete'), ChangeKind.delete);
      expect(ChangeKind.parse('edit'), ChangeKind.edit);
      expect(ChangeKind.add.label, 'Add');
      expect(ChangeKind.delete.label, 'Remove');
    });
  });

  group('Member initials', () {
    Member named(String name) => Member(
      membershipId: 'm',
      userId: 'u',
      fullName: name,
      role: BusinessRole.employee,
      active: true,
      joinedAt: DateTime(2026),
    );

    test('takes the first letter of the first two words', () {
      expect(named('Venish Sureliya').initials, 'VS');
      expect(named('Asha  R  Patel').initials, 'AR');
    });

    test('handles one word and blanks', () {
      expect(named('Venish').initials, 'V');
      expect(named('   ').initials, '?');
    });
  });
}
