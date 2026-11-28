import 'package:app_shared/app_shared.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Membership member(MemberRole role, {String name = 'Asha Patel'}) =>
      Membership(orgId: 'org', orgName: 'Shop', fullName: name, role: role);

  group('MemberRole', () {
    test('parses the database values', () {
      expect(MemberRole.parse('owner'), MemberRole.owner);
      expect(MemberRole.parse('manager'), MemberRole.manager);
      expect(MemberRole.parse('staff'), MemberRole.staff);
    });

    test('falls back to the least privileged role', () {
      expect(MemberRole.parse(null), MemberRole.staff);
      expect(MemberRole.parse('admin'), MemberRole.staff);
    });

    test('only owners and managers may invite', () {
      expect(member(MemberRole.owner).canInvite, isTrue);
      expect(member(MemberRole.manager).canInvite, isTrue);
      expect(member(MemberRole.staff).canInvite, isFalse);
    });
  });

  group('Membership.initials', () {
    test('takes the first letter of the first two words', () {
      expect(member(MemberRole.staff, name: 'Venish Sureliya').initials, 'VS');
      expect(member(MemberRole.staff, name: 'Asha  R  Patel').initials, 'AR');
    });

    test('handles one word and blanks', () {
      expect(member(MemberRole.staff, name: 'Venish').initials, 'V');
      expect(member(MemberRole.staff, name: '   ').initials, '?');
    });
  });
}
