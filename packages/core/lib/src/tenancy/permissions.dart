import 'role.dart';

/// Everything the product asks of a role, in one list.
///
/// Screens ask `can(role, action)` instead of repeating `role == owner` in every
/// button. When the answer changes, it changes here and every screen follows -
/// and the database still enforces the same rule, because a client-side check is
/// a courtesy, not a boundary.
enum BusinessAction {
  /// Read the catalogue, stock and prices across every outlet.
  viewCatalogue,

  /// Ring a sale at a chosen outlet, or record stock arriving there.
  recordSale,

  /// Read revenue, profit and the outlet comparison.
  viewReports,

  /// Change a product and have it take effect at once.
  editCatalogueDirectly,

  /// Ask an owner to apply a product change.
  proposeCatalogueChange,

  /// Move stock between outlets.
  transferStock,

  /// See the team list and deactivate an employee.
  manageTeam,

  /// Approve or reject someone who redeemed a key.
  decideJoinRequests,

  /// Approve or reject an employee's product change.
  decideChangeRequests,

  /// Create, rename and close outlets.
  manageOutlets,

  /// Read the business activity feed.
  viewActivity,

  /// Delete a business that has one owner.
  deleteBusiness,

  /// Ask the developer to leave a business with more than one owner.
  requestLeave,

  /// Add a customer and take payment against their bills.
  manageCustomers,

  /// Add a supplier at the counter while recording a purchase.
  createSupplier,

  /// Receive stock from a supplier and record its bill, including what was
  /// paid at delivery.
  recordPurchase,

  /// Edit or archive a supplier, record a payment on an existing credit bill,
  /// and void supplier payments or purchases.
  manageSuppliers,

  /// Record a shop expense for an owner to decide.
  recordExpense,

  /// Approve, reject or void expenses.
  decideExpenses,
}

/// The permission matrix from the PRD, as a function.
///
/// Owners run the business. Employees do the shop floor and may propose a
/// catalogue change, but the change waits for an owner. Both see money and every
/// outlet, which is the decision recorded for this tranche.
bool can(BusinessRole role, BusinessAction action) => switch (role) {
  BusinessRole.owner => true,
  BusinessRole.employee => switch (action) {
    BusinessAction.viewCatalogue ||
    BusinessAction.recordSale ||
    BusinessAction.viewReports ||
    BusinessAction.proposeCatalogueChange ||
    BusinessAction.manageCustomers ||
    BusinessAction.createSupplier ||
    BusinessAction.recordPurchase ||
    BusinessAction.recordExpense => true,
    BusinessAction.editCatalogueDirectly ||
    BusinessAction.transferStock ||
    BusinessAction.manageTeam ||
    BusinessAction.decideJoinRequests ||
    BusinessAction.decideChangeRequests ||
    BusinessAction.manageOutlets ||
    BusinessAction.viewActivity ||
    BusinessAction.deleteBusiness ||
    BusinessAction.requestLeave ||
    BusinessAction.manageSuppliers ||
    BusinessAction.decideExpenses => false,
  },
};
