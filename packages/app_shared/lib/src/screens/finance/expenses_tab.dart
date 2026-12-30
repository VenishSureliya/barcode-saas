import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/finance/finance_format.dart';
import '../../widgets/finance/finance_parts.dart';
import '../../widgets/ui/app_dialog.dart';
import '../../widgets/ui/app_panel.dart';
import '../../widgets/ui/app_text_field.dart';
import '../../widgets/ui/app_toast.dart';
import '../../widgets/ui/approval_row.dart';
import '../../widgets/ui/async_content.dart';
import '../../widgets/ui/button_label.dart';
import '../../widgets/ui/loading_trace.dart';
import '../../widgets/ui/wrapping_button.dart';

/// Shop expenses: recent rows everyone can read, and the owner's approval
/// queue. Employees add an expense and see where it stands; owners approve,
/// reject or void it.
class ExpensesTab extends ConsumerStatefulWidget {
  const ExpensesTab({super.key});

  @override
  ConsumerState<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends ConsumerState<ExpensesTab> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _deciding = <String>{};
  final Set<String> _voiding = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openForm() {
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(AppPath.newExpense, extra: AppPath.financeTab('expenses'));
      return;
    }
    context.go(AppPath.newExpense, extra: AppPath.financeTab('expenses'));
  }

  void _clearSearch() {
    _search.clear();
    setState(() {});
  }

  Future<void> _decide(Expense expense, bool approve) async {
    if (_deciding.contains(expense.id)) return;
    setState(() => _deciding.add(expense.id));
    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      await repo.decideExpense(expense.id, approve: approve);
      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: approve ? 'Expense approved' : 'Expense rejected',
        description: approve
            ? '${formatPaise(expense.amountPaise)} ${expense.category} now counts as an approved expense.'
            : '${formatPaise(expense.amountPaise)} ${expense.category} was not approved.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The decision was not saved',
        description: failureMessage(error),
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _deciding.remove(expense.id));
    }
  }

  Future<void> _void(Expense expense, String outletName) async {
    if (_voiding.contains(expense.id)) return;
    final bool confirmed =
        await showAppDialog<bool>(
          context: context,
          builder: (BuildContext context) => AppDialog(
            title: Semantics(
              header: true,
              child: const Text('Void this expense?'),
            ),
            description: Text(
              'This marks ${formatPaise(expense.amountPaise)} '
              '${expense.category} at $outletName as voided. It will no longer '
              'count as an approved expense.',
            ),
            maxWidth: 440,
            actions: <Widget>[
              ShadButton.outline(
                height: AppTheme.controlHeight,
                onPressed: () => Navigator.of(context).pop(false),
                child: const ButtonLabel('Keep expense'),
              ),
              ShadButton.destructive(
                height: AppTheme.controlHeight,
                onPressed: () => Navigator.of(context).pop(true),
                child: const ButtonLabel('Void expense'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    setState(() => _voiding.add(expense.id));
    try {
      await ref.read(tenancyRepositoryProvider).voidExpense(expense.id);
      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Expense voided',
        description:
            '${formatPaise(expense.amountPaise)} ${expense.category} no longer counts.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The expense was not voided',
        description: failureMessage(error),
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _voiding.remove(expense.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final AsyncValue<List<Expense>> expenses = ref.watch(expensesProvider);
    final Map<String, String> outletNames = <String, String>{
      for (final Outlet outlet
          in ref.watch(outletsProvider).value ?? const <Outlet>[])
        outlet.id: outlet.name,
    };
    final String query = _search.text.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: Space.md,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            WrappingButton(
              label: 'Add expense',
              variant: AppButtonVariant.primary,
              leading: const Icon(LucideIcons.plus, size: 16),
              onPressed: _openForm,
            ),
            Text(
              owner
                  ? 'Expenses you add are approved straight away.'
                  : 'Your expenses wait for an owner to approve them.',
              style: theme.tiny,
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          label: 'Search expenses',
          controller: _search,
          placeholder: 'Category, payee or note',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.lg),
        AsyncContent<List<Expense>>(
          value: expenses,
          height: 320,
          loading: 'Reading expenses',
          onRetry: () => ref.invalidate(expensesProvider),
          builder: (List<Expense> all) {
            if (all.isEmpty) {
              return EmptyState(
                title: 'No expenses yet',
                body: owner
                    ? 'Record a shop expense to keep track of what you spent.'
                    : 'Add an expense you paid for; an owner will approve or reject it.',
                icon: LucideIcons.receiptText,
              );
            }
            final List<Expense> sorted = <Expense>[...all]
              ..sort((Expense a, Expense b) {
                final int byDate = b.incurredOn.compareTo(a.incurredOn);
                return byDate != 0
                    ? byDate
                    : b.createdAt.compareTo(a.createdAt);
              });
            final List<Expense> matching = query.isEmpty
                ? sorted
                : sorted
                      .where(
                        (Expense expense) =>
                            _matches(expense, query, outletNames) ||
                            formatPaise(expense.amountPaise)
                                .toLowerCase()
                                .contains(query),
                      )
                      .toList();
            if (matching.isEmpty) {
              return EmptyState(
                title: 'No expenses match',
                body: 'Try a different word or clear the search.',
                icon: LucideIcons.searchX,
                action: ShadButton.outline(
                  height: AppTheme.controlHeight,
                  leading: const Icon(LucideIcons.x, size: 15),
                  onPressed: _clearSearch,
                  child: const ButtonLabel('Clear search'),
                ),
              );
            }

            final List<Expense> pending = owner
                ? matching
                      .where((Expense expense) => expense.isPending)
                      .toList()
                : const <Expense>[];
            final List<Expense> history = owner
                ? matching
                      .where((Expense expense) => !expense.isPending)
                      .toList()
                : matching;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (pending.isNotEmpty) ...<Widget>[
                  AppPanel(
                    title: 'Waiting for approval',
                    eyebrow: pending.length == 1
                        ? '1 claim'
                        : '${pending.length} claims',
                    subtitle: 'Approve or reject what your team submitted.',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (int i = 0; i < pending.length; i++) ...<Widget>[
                          if (i > 0)
                            Container(
                              height: 1,
                              color: theme.colorScheme.border,
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: Space.md,
                            ),
                            child: ApprovalRow(
                              details: _ExpenseDetails(
                                expense: pending[i],
                                outletNames: outletNames,
                              ),
                              actions: _DecisionActions(
                                expense: pending[i],
                                busy: _deciding.contains(pending[i].id),
                                onApprove: () => _decide(pending[i], true),
                                onReject: () => _decide(pending[i], false),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (history.isNotEmpty) const SizedBox(height: Space.lg),
                ],
                if (history.isNotEmpty)
                  AppPanel(
                    title: owner ? 'All expenses' : 'My expenses',
                    eyebrow: history.length == 1
                        ? '1 expense'
                        : '${history.length} expenses',
                    subtitle: 'Newest first.',
                    child: _ExpenseHistory(
                      expenses: history,
                      outletNames: outletNames,
                      owner: owner,
                      voiding: _voiding,
                      onVoid: (Expense expense) =>
                          _void(expense, _outletName(expense, outletNames)),
                    ),
                  )
                else if (owner && pending.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.lg),
                    child: Text(
                      'Decided expenses will appear here once you approve or '
                      'reject a claim.',
                      style: theme.tiny,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  static bool _matches(
    Expense expense,
    String query,
    Map<String, String> outletNames,
  ) {
    final String haystack = <String>[
      expense.category,
      expense.payee,
      expense.note,
      expense.paidFrom,
      paidFromLabel(expense.paidFrom),
      expense.status.label,
      expense.createdByName ?? '',
      _outletName(expense, outletNames),
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  static String _outletName(Expense expense, Map<String, String> outletNames) {
    if (expense.outletId == null) return 'Business-wide';
    return expense.resolvedOutletName(outletNames) ?? 'Outlet';
  }
}

class _ExpenseHistory extends StatelessWidget {
  const _ExpenseHistory({
    required this.expenses,
    required this.outletNames,
    required this.owner,
    required this.voiding,
    required this.onVoid,
  });

  final List<Expense> expenses;
  final Map<String, String> outletNames;
  final bool owner;
  final Set<String> voiding;
  final ValueChanged<Expense> onVoid;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<Widget> children = <Widget>[];
    int? monthYear;
    int? month;
    for (final Expense expense in expenses) {
      final int year = expense.incurredOn.year;
      final int monthValue = expense.incurredOn.month;
      if (monthYear != year || month != monthValue) {
        if (children.isNotEmpty) children.add(const SizedBox(height: Space.lg));
        children.add(
          Text(
            DateFormat('MMMM yyyy').format(expense.incurredOn),
            style: theme.eyebrow,
          ),
        );
        children.add(const SizedBox(height: Space.xs));
        monthYear = year;
        month = monthValue;
      } else {
        children.add(Container(height: 1, color: theme.colorScheme.border));
      }
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _ExpenseDetails(expense: expense, outletNames: outletNames),
              if (owner && expense.isApproved) ...<Widget>[
                const SizedBox(height: Space.sm),
                _VoidAction(
                  expense: expense,
                  busy: voiding.contains(expense.id),
                  onPressed: () => onVoid(expense),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _ExpenseDetails extends StatelessWidget {
  const _ExpenseDetails({required this.expense, required this.outletNames});

  final Expense expense;
  final Map<String, String> outletNames;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String payee = expense.payee.trim();
    final String note = expense.note.trim();
    final String outlet = expense.outletId == null
        ? 'Business-wide'
        : expense.resolvedOutletName(outletNames) ?? 'Outlet';
    final String addedBy = (expense.createdByName ?? '').trim().isEmpty
        ? 'Team member'
        : expense.createdByName!.trim();
    final bool problem =
        expense.status == ExpenseStatus.rejected ||
        expense.status == ExpenseStatus.voided;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(expense.category, style: theme.bodyStrong),
            FinanceStatusWord(
              label: expense.status.label,
              alert: problem,
              icon: problem ? LucideIcons.circleAlert : null,
            ),
          ],
        ),
        if (payee.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(payee, style: theme.body),
        ],
        if (note.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(note, style: theme.tiny),
        ],
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.xl,
          runSpacing: Space.sm,
          children: <Widget>[
            FinanceFigure(
              label: 'Amount',
              value: formatPaise(expense.amountPaise),
              emphasize: true,
            ),
            FinanceFigure(
              label: 'Paid from',
              value: paidFromLabel(expense.paidFrom),
            ),
            FinanceFigure(
              label: 'Date',
              value: formatShopDate(expense.incurredOn),
            ),
            FinanceFigure(label: 'Outlet', value: outlet),
            FinanceFigure(label: 'Added by', value: addedBy),
          ],
        ),
      ],
    );
  }
}

class _DecisionActions extends StatelessWidget {
  const _DecisionActions({
    required this.expense,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final Expense expense;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (busy)
          Semantics(
            liveRegion: true,
            label: 'Saving decision for ${expense.category}',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const BusyDots(size: 4),
                const SizedBox(width: Space.xs),
                Text('Saving…', style: theme.tiny),
              ],
            ),
          ),
        _LabelledAction(
          label: 'Approve ${expense.category}',
          verb: 'Approve',
          icon: LucideIcons.check,
          enabled: !busy,
          onPressed: onApprove,
        ),
        _LabelledAction(
          label: 'Reject ${expense.category}',
          verb: 'Reject',
          icon: LucideIcons.x,
          enabled: !busy,
          onPressed: onReject,
        ),
      ],
    );
  }
}

class _VoidAction extends StatelessWidget {
  const _VoidAction({
    required this.expense,
    required this.busy,
    required this.onPressed,
  });

  final Expense expense;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool enabled = !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Void expense ${expense.category}',
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: ShadButton.outline(
        height: AppTheme.controlHeight,
        enabled: enabled,
        foregroundColor: theme.dangerText,
        hoverForegroundColor: theme.dangerText,
        leading: Icon(LucideIcons.ban, size: 15, color: theme.dangerText),
        onPressed: enabled ? onPressed : null,
        child: ButtonLabel(busy ? 'Voiding…' : 'Void'),
      ),
    );
  }
}

class _LabelledAction extends StatelessWidget {
  const _LabelledAction({
    required this.label,
    required this.verb,
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final String verb;
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: ShadButton.outline(
        height: AppTheme.controlHeight,
        enabled: enabled,
        leading: Icon(icon, size: 15),
        onPressed: enabled ? onPressed : null,
        child: ButtonLabel(verb),
      ),
    );
  }
}
