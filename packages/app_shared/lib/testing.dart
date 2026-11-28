/// Test doubles for the auth layer.
///
/// Not exported from `app_shared.dart`, so this never reaches a build; the apps
/// import it as `package:app_shared/testing.dart` in their widget tests.
///
/// Each helper returns a [ProviderScope], not a list of overrides, because
/// Riverpod 3 keeps `Override` out of its public surface.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/auth/auth_providers.dart';
import 'src/auth/session.dart';

const Membership demoMember = Membership(
  orgId: '00000000-0000-0000-0000-000000000001',
  orgName: 'Sureliya Traders',
  fullName: 'Venish Sureliya',
  role: MemberRole.owner,
);

/// A signed-in owner, so a widget test lands on the dashboard instead of the
/// sign-in screen. Neither override touches Supabase.
Widget signedInApp(
  Widget home, {
  Membership member = demoMember,
  String email = 'venish@shop.test',
}) => ProviderScope(
  overrides: [
    accountProvider.overrideWith(
      (Ref ref) => Stream<Account?>.value(Account(email: email)),
    ),
    membershipProvider.overrideWith(
      (Ref ref) => Future<Membership?>.value(member),
    ),
  ],
  child: home,
);

/// A signed-in account that has not joined a shop yet.
Widget onboardingApp(Widget home, {String email = 'new@shop.test'}) =>
    ProviderScope(
      overrides: [
        accountProvider.overrideWith(
          (Ref ref) => Stream<Account?>.value(Account(email: email)),
        ),
        membershipProvider.overrideWith(
          (Ref ref) => Future<Membership?>.value(null),
        ),
      ],
      child: home,
    );

/// Nobody signed in.
Widget signedOutApp(Widget home) => ProviderScope(
  overrides: [
    accountProvider.overrideWith((Ref ref) => Stream<Account?>.value(null)),
    membershipProvider.overrideWith(
      (Ref ref) => Future<Membership?>.value(null),
    ),
  ],
  child: home,
);
