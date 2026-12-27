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

/// What to tell the person when a read does not finish.
///
/// A read already speaks in plain words when it fails through a known
/// [TenancyFailure], [AuthFailure] or [AccountSwitchFailure]. Anything else is
/// a bug or a broken connection, and a stack trace or exception string is not
/// the shopkeeper's business: they get a sentence that says the page could not
/// load and that trying again is safe. [fallback] lets a specific screen name
/// what could not be read while keeping the same recovery advice.
const String _defaultReadFailure =
    'Could not load this right now. Check your connection and try again.';

String readFailureMessage(
  Object error, {
  String fallback = _defaultReadFailure,
}) {
  if (error is TenancyFailure) return error.message;
  if (error is AuthFailure) return error.message;
  if (error is AccountSwitchFailure) return error.message;
  return fallback;
}
