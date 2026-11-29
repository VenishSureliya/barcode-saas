/// Something the person can act on, in the same spirit as `AuthFailure`.
class UpdateFailure implements Exception {
  const UpdateFailure(this.message);

  final String message;

  @override
  String toString() => message;
}
