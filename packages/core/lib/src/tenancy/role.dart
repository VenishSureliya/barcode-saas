/// The two places a person can hold in a business.
///
/// There is no manager level: a business either trusts someone to run it or it
/// does not. Anything in between was a third role nobody used, and it made every
/// permission question ambiguous.
enum BusinessRole {
  owner('Owner'),
  employee('Employee');

  const BusinessRole(this.label);

  /// Shown beside a person's name.
  final String label;

  /// The database stores `owner` and `employee`. Anything unexpected is treated
  /// as the least privileged role, so a new value cannot silently widen access.
  static BusinessRole parse(Object? raw) =>
      raw == 'owner' ? owner : employee;
}
