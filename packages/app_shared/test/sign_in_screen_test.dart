import 'dart:async';

import 'package:app_shared/app_shared.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Auth without a network, with a gate a test can hold open while it checks the
/// pending state of the submit button.
class _GatedAuthRepository extends AuthRepository {
  _GatedAuthRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  Completer<void>? signInGate;
  Completer<bool>? signUpGate;
  int signInCalls = 0;
  int signUpCalls = 0;

  @override
  Future<void> signIn({required String email, required String password}) {
    signInCalls++;
    final Completer<void>? gate = signInGate;
    return gate == null ? Future<void>.value() : gate.future;
  }

  @override
  Future<bool> signUp({required String email, required String password}) {
    signUpCalls++;
    final Completer<bool>? gate = signUpGate;
    return gate == null ? Future<bool>.value(true) : gate.future;
  }
}

Widget _app(_GatedAuthRepository repo) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(repo),
    accountProvider.overrideWith((Ref ref) => const Stream<Account?>.empty()),
  ],
  child: ShadApp(theme: AppTheme.light(), home: const SignInScreen()),
);

Future<void> _enterCredentials(
  WidgetTester tester, {
  String email = 'owner@shop.test',
  String password = 'secret1',
}) async {
  await tester.enterText(find.byType(ShadInput).at(0), email);
  await tester.enterText(find.byType(ShadInput).at(1), password);
  await tester.pump();
}

void main() {
  testWidgets('invalid fields show inline errors and focus the first one', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final _GatedAuthRepository repo = _GatedAuthRepository();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    // Autofill and keyboard behaviour are untouched by the validation work.
    final ShadInput emailInput = tester.widget<ShadInput>(
      find.byType(ShadInput).at(0),
    );
    expect(emailInput.keyboardType, TextInputType.emailAddress);
    expect(emailInput.autofillHints, <String>[AutofillHints.email]);
    expect(emailInput.autocorrect, isFalse);
    final ShadInput passwordInput = tester.widget<ShadInput>(
      find.byType(ShadInput).at(1),
    );
    expect(passwordInput.obscureText, isTrue);
    expect(passwordInput.autofillHints, <String>[AutofillHints.password]);

    await tester.tap(find.widgetWithText(ShadButton, 'Sign in'));
    await tester.pump();

    expect(repo.signInCalls, 0);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Use at least 6 characters for the password.'),
      findsOneWidget,
    );
    final SemanticsNode emailError = tester.getSemantics(
      find.text('Enter a valid email address.'),
    );
    expect(emailError.flagsCollection.isLiveRegion, isTrue);

    final ShadInput invalidEmail = tester.widget<ShadInput>(
      find.byType(ShadInput).at(0),
    );
    expect(invalidEmail.decoration?.hasError, isTrue);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(ShadInput).at(0),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus,
      isTrue,
      reason: 'the first invalid field receives focus',
    );
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(ShadInput).at(1),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus,
      isFalse,
    );

    // Fixing the email clears its error; the short password keeps focus.
    await tester.enterText(find.byType(ShadInput).at(0), 'owner@shop.test');
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsNothing);
    expect(
      find.text('Use at least 6 characters for the password.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(ShadButton, 'Sign in'));
    await tester.pump();
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(ShadInput).at(1),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus,
      isTrue,
      reason: 'the password is now the first invalid field',
    );
    handle.dispose();
  });

  testWidgets('the submit button says it is signing in and disables itself', (
    WidgetTester tester,
  ) async {
    final _GatedAuthRepository repo = _GatedAuthRepository();
    final Completer<void> gate = Completer<void>();
    repo.signInGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await _enterCredentials(tester);
    await tester.tap(find.widgetWithText(ShadButton, 'Sign in'));
    await tester.pump();

    expect(find.text('Signing in…'), findsOneWidget);
    final ShadButton button = tester.widget<ShadButton>(
      find.ancestor(
        of: find.text('Signing in…'),
        matching: find.byType(ShadButton),
      ),
    );
    expect(button.enabled, isFalse);
    expect(repo.signInCalls, 1);

    // A second tap while pending cannot submit twice.
    await tester.tap(find.text('Signing in…'), warnIfMissed: false);
    await tester.pump();
    expect(repo.signInCalls, 1);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Signing in…'), findsNothing);
  });

  testWidgets('a failed sign in resets the button and shows the server error', (
    WidgetTester tester,
  ) async {
    final _GatedAuthRepository repo = _GatedAuthRepository();
    final Completer<void> gate = Completer<void>();
    repo.signInGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await _enterCredentials(tester);
    await tester.tap(find.widgetWithText(ShadButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Signing in…'), findsOneWidget);

    gate.completeError(const AuthFailure('Wrong email or password.'));
    await tester.pumpAndSettle();

    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(find.text('Signing in…'), findsNothing);
    final ShadButton button = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Sign in'),
    );
    expect(button.enabled, isTrue);
  });

  testWidgets('creating an account shows its own pending label and resets', (
    WidgetTester tester,
  ) async {
    final _GatedAuthRepository repo = _GatedAuthRepository();
    final Completer<bool> gate = Completer<bool>();
    repo.signUpGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await _enterCredentials(tester);

    await tester.tap(find.widgetWithText(ShadButton, 'Create account'));
    await tester.pump();

    expect(find.text('Creating account…'), findsOneWidget);
    expect(
      tester
          .widget<ShadButton>(
            find.ancestor(
              of: find.text('Creating account…'),
              matching: find.byType(ShadButton),
            ),
          )
          .enabled,
      isFalse,
    );
    expect(repo.signUpCalls, 1);

    // No session came back: the account needs its email confirmed.
    gate.complete(false);
    await tester.pumpAndSettle();

    expect(find.text('Creating account…'), findsNothing);
    expect(
      find.textContaining('Account created. Open the link we emailed you'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ShadButton>(find.widgetWithText(ShadButton, 'Sign in'))
          .enabled,
      isTrue,
    );
  });
}
