/// One shape for every approval in the app.
enum RequestStatus {
  pending,
  approved,
  rejected,
  cancelled;

  static RequestStatus parse(Object? raw) => switch (raw) {
    'approved' => approved,
    'rejected' => rejected,
    'cancelled' => cancelled,
    _ => pending,
  };

  /// Only a pending request can be decided. This is what stops a double tap
  /// from approving something twice.
  bool get isDecidable => this == pending;

  /// The answer to a decision, so a caller does not have to spell out both
  /// enum values.
  static RequestStatus fromDecision({required bool approve}) =>
      approve ? approved : rejected;
}

/// What an employee wants to do to the catalogue.
enum ChangeKind {
  add('Add'),
  edit('Edit'),
  delete('Remove');

  const ChangeKind(this.label);

  final String label;

  static ChangeKind parse(Object? raw) => switch (raw) {
    'add' => add,
    'delete' => delete,
    _ => edit,
  };
}

/// A page of a person's request history.
class RequestDecision {
  const RequestDecision({
    required this.approve,
    this.note,
  });

  final bool approve;
  final String? note;

  RequestStatus get status => RequestStatus.fromDecision(approve: approve);
}
