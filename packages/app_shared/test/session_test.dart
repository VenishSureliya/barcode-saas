import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Membership member(
    BusinessRole role, {
    String businessId = 'b1',
    String name = 'Shop',
  }) => Membership(
    businessId: businessId,
    businessName: name,
    role: role,
  );

  const Account account = Account(id: 'user', email: 'asha@shop.test');

  group('BusinessRole', () {
    test('parses the two values the database stores', () {
      expect(BusinessRole.parse('owner'), BusinessRole.owner);
      expect(BusinessRole.parse('employee'), BusinessRole.employee);
    });

    test('treats anything unexpected as an employee', () {
      expect(BusinessRole.parse(null), BusinessRole.employee);
      expect(BusinessRole.parse('manager'), BusinessRole.employee);
    });
  });

  group('Session', () {
    test('resolves the selected business, falling back to the first', () {
      final Session session = Session(
        account: account,
        fullName: 'Asha Patel',
        memberships: <Membership>[
          member(BusinessRole.owner, businessId: 'b1'),
          member(BusinessRole.employee, businessId: 'b2', name: 'Second'),
        ],
      );

      expect(session.memberOf('b2')?.businessId, 'b2');
      expect(session.memberOf('stale')?.businessId, 'b1');
      expect(session.current?.businessId, 'b1');
      expect(session.hasBusiness, isTrue);
      expect(session.canSwitchBusiness, isTrue);
    });

    test('has no business when the list is empty', () {
      const Session session = Session(
        account: account,
        fullName: 'New Person',
        memberships: <Membership>[],
      );

      expect(session.hasBusiness, isFalse);
      expect(session.current, isNull);
      expect(session.canSwitchBusiness, isFalse);
    });

    test('takes the first letter of the first two words', () {
      expect(
        const Session(
          account: account,
          fullName: 'Venish Sureliya',
          memberships: <Membership>[],
        ).initials,
        'VS',
      );
      expect(
        const Session(
          account: account,
          fullName: 'Asha  R  Patel',
          memberships: <Membership>[],
        ).initials,
        'AR',
      );
    });

    test('handles one word and blanks', () {
      expect(
        const Session(
          account: account,
          fullName: 'Venish',
          memberships: <Membership>[],
        ).initials,
        'V',
      );
      expect(
        const Session(
          account: account,
          fullName: '   ',
          memberships: <Membership>[],
        ).initials,
        '?',
      );
    });
  });
}
