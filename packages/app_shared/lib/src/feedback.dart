import 'auth/auth_repository.dart';
import 'auth/linked_accounts.dart';
import 'tenancy/tenancy_repository.dart';

/// What to tell the person when a write does not finish.
///
/// The repository already turns database and auth errors into
/// [TenancyFailure] with a sentence written for a shopkeeper. Anything else is
/// a bug or a broken connection, and its stack trace is not the shopkeeper's
/// business: they get one plain sentence that says the thing did not happen and
/// that trying again is safe.
String failureMessage(Object error) {
  if (error is TenancyFailure) return error.message;
  if (error is AuthFailure) return error.message;
  if (error is AccountSwitchFailure) return error.message;
  return 'Something went wrong. Nothing was saved. Try again.';
}
