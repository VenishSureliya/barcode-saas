import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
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
import '../../widgets/ui/app_back_button.dart';
import '../../widgets/ui/app_dialog.dart';
import '../../widgets/ui/app_field.dart';
import '../../widgets/ui/app_icon_action.dart';
import '../../widgets/ui/app_text_field.dart';
import '../../widgets/ui/app_toast.dart';
import '../../widgets/ui/button_label.dart';
import '../../widgets/ui/choice_chips.dart';
import '../../widgets/ui/leave_guard.dart';
import '../../widgets/ui/loading_trace.dart';
import '../../widgets/ui/page_scaffold.dart';

/// Stable keys for the fields a test needs to find without depending on copy.
const Key expenseAmountKey = Key('expense-amount');
const Key expenseCategoryKey = Key('expense-category');
const Key expensePaidFromKey = Key('expense-paid-from');
const Key expenseOutletKey = Key('expense-outlet');
const Key expensePayeeKey = Key('expense-payee');
const Key expenseNoteKey = Key('expense-note');

/// The full page around [ExpenseForm].
class ExpenseFormPage extends StatefulWidget {
  const ExpenseFormPage({super.key});

  @override
  State<ExpenseFormPage> createState() => _ExpenseFormPageState();
}

class _ExpenseFormPageState extends State<ExpenseFormPage> {
  final GlobalKey<ExpenseFormState> _formKey = GlobalKey<ExpenseFormState>();
  late final Future<bool> Function() _leaveGuard = _confirmLeave;

  Future<bool> _confirmLeave() async {
    final ExpenseFormState? form = _formKey.currentState;
    return form == null || await form.confirmDiscard();
  }

  @override
  void initState() {
    super.initState();
    LeaveGuard.register(_leaveGuard);
  }

  @override
  void dispose() {
    LeaveGuard.unregister(_leaveGuard);
    super.dispose();
  }

  Future<void> _back() async {
    final ExpenseFormState? form = _formKey.currentState;
    if (form != null && !await form.confirmDiscard()) return;
    if (!mounted) return;
    goBack(context);
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      leading: _GuardedBackButton(onPressed: _back),
      gutter: Space.xl,
      children: <Widget>[ExpenseForm(key: _formKey)],
    );
  }
}

/// The page's Back control, held to the same discard question as Cancel.
class _GuardedBackButton extends StatelessWidget {
  const _GuardedBackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: ShadButton.ghost(
        height: AppTheme.controlHeight,
        crossAxisAlignment: CrossAxisAlignment.center,
        textStyle: theme.bodyStrong.copyWith(height: 1.15),
        leading: const Icon(LucideIcons.arrowLeft, size: 17),
        onPressed: onPressed,
        child: const ButtonLabel('Expenses'),
      ),
    );
  }
}

/// A shop expense, typed once and saved for the owner's books.
///
/// The money a person spent is a fact, so the fields read like the receipt in
/// their hand: amount, what it was for, how it was paid, where it belongs and
/// the day it happened. Nothing is saved until every required answer is there.
class ExpenseForm extends ConsumerStatefulWidget {
  const ExpenseForm({super.key});

  @override
  ConsumerState<ExpenseForm> createState() => ExpenseFormState();
}

class ExpenseFormState extends ConsumerState<ExpenseForm> {
  /// The choice that sends `outlet_id` as null: an owner's business-wide cost.
  static const String _businessWide = '__business__';

  final TextEditingController _amount = TextEditingController();
  final TextEditingController _payee = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final FocusNode _amountFocus = FocusNode();

  String? _category;
  String _paidFrom = paidFromOptions.first.value;
  String? _outletChoice;
  late DateTime _date = _today();
  bool _busy = false;
  bool _dirty = false;
  String? _amountError;
  String? _categoryError;
  String? _outletError;
  String? _error;
  String? _clientRequestId;

  static DateTime _today() {
    final DateTime now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    _amount.addListener(_markDirty);
    _payee.addListener(_markDirty);
    _note.addListener(_markDirty);
  }

  @override
  void dispose() {
    _amount.dispose();
    _payee.dispose();
    _note.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  void _markDirty() {
    _clientRequestId = null;
    if (_dirty) return;
    if (mounted) {
      setState(() => _dirty = true);
    } else {
      _dirty = true;
    }
  }

  /// True when the person may leave: nothing changed, or they chose Discard.
  /// A save in flight is never interrupted.
  Future<bool> confirmDiscard() async {
    if (_busy) return false;
    if (!_dirty) return true;
    return confirmDiscardChanges(
      context,
      title: 'Discard expense?',
      message: 'The expense you started has not been saved.',
    );
  }

  Future<void> _cancel() async {
    if (!await confirmDiscard()) return;
    if (!mounted) return;
    _dirty = false;
    _returnToExpenses();
  }

  void _returnToExpenses() {
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(AppPath.financeTab('expenses'));
    } else {
      final NavigatorState? navigator = Navigator.maybeOf(context);
      if (navigator != null && navigator.canPop()) {
        navigator.pop();
      }
    }
  }

  void _shiftDate(int days) {
    if (_busy) return;
    final DateTime next = DateTime(_date.year, _date.month, _date.day + days);
    if (next.isAfter(_today())) return;
    setState(() {
      _dirty = true;
      _clientRequestId = null;
      _date = next;
    });
  }

  List<Outlet> _active(AsyncValue<List<Outlet>> value) =>
      (value.value ?? const <Outlet>[])
          .where((Outlet outlet) => outlet.active)
          .toList();

  Future<void> _submit() async {
    if (_busy) return;
    final bool owner = ref.read(roleProvider) == BusinessRole.owner;

    final String rawAmount = _amount.text.trim();
    final int? amountPaise = parseRupeeInput(rawAmount);
    String? amountError;
    if (rawAmount.isEmpty) {
      amountError = 'Enter the amount.';
    } else if (amountPaise == null) {
      amountError = 'Enter an amount like 250 or 250.50.';
    } else if (amountPaise <= 0) {
      amountError = 'Enter an amount above zero.';
    }

    final String? category = _category;
    final String? categoryError = category == null || category.isEmpty
        ? 'Choose a category.'
        : null;

    final AsyncValue<List<Outlet>> outletValue = ref.read(outletsProvider);
    final List<Outlet> outlets = _active(outletValue);
    String? outletId;
    String? outletError;
    if (!outletValue.hasValue) {
      outletError = outletValue.hasError
          ? readFailureMessage(outletValue.error!)
          : 'Wait for the outlets to finish loading, then try again.';
    } else if (outlets.isEmpty) {
      if (owner) {
        outletId = null;
      } else {
        outletError = 'No outlet is open yet. Ask an owner to open one.';
      }
    } else if (outlets.length == 1) {
      outletId = outlets.first.id;
    } else if (_outletChoice == null) {
      outletError = owner
          ? 'Choose where this expense belongs.'
          : 'Choose the outlet this expense was for.';
    } else if (_outletChoice == _businessWide) {
      outletId = null;
    } else {
      outletId = _outletChoice;
    }

    if (amountError != null || categoryError != null || outletError != null) {
      setState(() {
        _amountError = amountError;
        _categoryError = categoryError;
        _outletError = outletError;
        _error = null;
      });
      if (amountError != null) _amountFocus.requestFocus();
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) {
      setState(() => _error = 'Could not find this shop. Try again.');
      return;
    }

    setState(() {
      _busy = true;
      _amountError = null;
      _categoryError = null;
      _outletError = null;
      _error = null;
    });

    final int paid = amountPaise!;
    final String chosenCategory = category!;
    final String payee = _payee.text.trim();
    final String note = _note.text.trim();
    final String requestId = _clientRequestId ??= newClientRequestId();
    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      await repo.createExpense(
        businessId: businessId,
        amountPaise: paid,
        category: chosenCategory,
        paidFrom: _paidFrom,
        outletId: outletId,
        payee: payee.isEmpty ? null : payee,
        note: note.isEmpty ? null : note,
        incurredOn: _date,
        clientRequestId: requestId,
      );
      _dirty = false;
      _clientRequestId = null;
      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: owner ? 'Expense saved' : 'Sent for approval',
        description: owner
            ? '${formatPaise(paid)} for $chosenCategory is recorded.'
            : 'An owner will decide on ${formatPaise(paid)} for $chosenCategory.',
        tone: AppToastTone.success,
      );
      _returnToExpenses();
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final AsyncValue<List<Outlet>> outletValue = ref.watch(outletsProvider);
    final List<Outlet> outlets = _active(outletValue);
    final bool canGoForward = _date.isBefore(_today());

    final Widget categoryField = Semantics(
      container: true,
      label: 'Category',
      explicitChildNodes: true,
      child: AppField(
        label: 'Category',
        error: _categoryError,
        child: Wrap(
          alignment: WrapAlignment.start,
          children: <Widget>[
            ChoiceChips<String>(
              key: expenseCategoryKey,
              values: expenseCategories,
              selected: _category ?? '',
              labelOf: (String value) => value,
              enabled: !_busy,
              onChoose: (String value) {
                if (_busy) return;
                setState(() {
                  _dirty = true;
                  _clientRequestId = null;
                  _category = value;
                  _categoryError = null;
                  _error = null;
                });
              },
            ),
          ],
        ),
      ),
    );

    final Widget paidFromField = Semantics(
      container: true,
      label: 'Paid from',
      explicitChildNodes: true,
      child: AppField(
        label: 'Paid from',
        child: Wrap(
          alignment: WrapAlignment.start,
          children: <Widget>[
            ChoiceChips<String>(
              key: expensePaidFromKey,
              values: <String>[
                for (final ({String value, String label}) option
                    in paidFromOptions)
                  option.value,
              ],
              selected: _paidFrom,
              labelOf: paidFromLabel,
              enabled: !_busy,
              onChoose: (String value) {
                if (_busy) return;
                setState(() {
                  _dirty = true;
                  _clientRequestId = null;
                  _paidFrom = value;
                  _error = null;
                });
              },
            ),
          ],
        ),
      ),
    );

    final Widget outletField = _OutletField(
      key: expenseOutletKey,
      outlets: outlets,
      outletsValue: outletValue,
      owner: owner,
      selectedChoice: _outletChoice,
      businessWideValue: _businessWide,
      error: _outletError,
      enabled: !_busy,
      onChoose: (String value) => setState(() {
        _dirty = true;
        _clientRequestId = null;
        _outletChoice = value;
        _outletError = null;
        _error = null;
      }),
      onRetry: () => ref.invalidate(outletsProvider),
    );

    final Widget payeeField = AppTextField(
      key: expensePayeeKey,
      label: 'Payee (optional)',
      controller: _payee,
      placeholder: 'e.g. City Power',
      enabled: !_busy,
      textInputAction: TextInputAction.next,
    );
    final Widget noteField = AppTextField(
      key: expenseNoteKey,
      label: 'Note (optional)',
      controller: _note,
      placeholder: 'e.g. December shop electricity',
      enabled: !_busy,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
    );

    final Widget dateField = AppField(
      label: 'Date',
      hint: 'Today or an earlier day.',
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.sm,
        runSpacing: Space.xs,
        children: <Widget>[
          AppIconAction(
            label: 'Previous day',
            tooltip: 'Previous day',
            icon: LucideIcons.chevronLeft,
            onPressed: _busy ? null : () => _shiftDate(-1),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xs),
            child: Text(
              DateFormat('EEE, d MMM yyyy').format(_date),
              style: theme.bodyStrong.copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
          AppIconAction(
            label: 'Next day',
            tooltip: 'Next day',
            icon: LucideIcons.chevronRight,
            onPressed: _busy || !canGoForward ? null : () => _shiftDate(1),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop || _busy || !_dirty || RouteLeaveGuard.isManaged(context)) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final ModalRoute<dynamic>? route = ModalRoute.of(context);
          if (route != null && !route.isCurrent) return;
          if (!await confirmDiscard()) return;
          if (!context.mounted) return;
          _dirty = false;
          _returnToExpenses();
        });
      },
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                owner
                    ? 'Record what you paid for the shop.'
                    : 'Submit what you paid for the shop.',
                style: theme.lead,
              ),
              const SizedBox(height: Space.xs),
              Text(
                owner
                    ? 'Expenses you add are approved straight away.'
                    : 'An owner will approve or reject it.',
                style: theme.tiny,
              ),
              const SizedBox(height: Space.xs),
              Text(
                'Bought stock to sell? Use Add stock instead.',
                style: theme.tiny,
              ),
              const SizedBox(height: Space.xl),
              AppTextField(
                key: expenseAmountKey,
                label: 'Amount',
                controller: _amount,
                focusNode: _amountFocus,
                prefix: '₹',
                placeholder: 'e.g. 250',
                hint: 'The full amount you paid.',
                error: _amountError,
                enabled: !_busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_amountError != null || _error != null) {
                    setState(() {
                      _amountError = null;
                      _error = null;
                    });
                  }
                },
              ),
              const SizedBox(height: Space.xl),
              categoryField,
              const SizedBox(height: Space.xl),
              paidFromField,
              const SizedBox(height: Space.xl),
              outletField,
              const SizedBox(height: Space.xl),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  if (constraints.maxWidth < 560) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        payeeField,
                        const SizedBox(height: Space.lg),
                        noteField,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: payeeField),
                      const SizedBox(width: Space.lg),
                      Expanded(child: noteField),
                    ],
                  );
                },
              ),
              const SizedBox(height: Space.xl),
              dateField,
              if (_error != null) ...<Widget>[
                const SizedBox(height: Space.lg),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: theme.body.copyWith(color: theme.dangerText),
                  ),
                ),
              ],
              const SizedBox(height: Space.xl),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  ShadButton.outline(
                    height: AppTheme.controlHeight,
                    enabled: !_busy,
                    onPressed: _busy ? null : _cancel,
                    child: const ButtonLabel('Cancel'),
                  ),
                  ShadButton(
                    height: AppTheme.controlHeight,
                    enabled: !_busy,
                    onPressed: _busy ? null : _submit,
                    child: ButtonLabel(
                      _busy
                          ? (owner ? 'Saving…' : 'Submitting…')
                          : (owner ? 'Save expense' : 'Submit expense'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the expense belongs: one outlet is shown as a fact, two or more ask
/// for a choice, and an owner can mark a cost as business-wide.
class _OutletField extends StatelessWidget {
  const _OutletField({
    required this.outlets,
    required this.outletsValue,
    required this.owner,
    required this.selectedChoice,
    required this.businessWideValue,
    required this.error,
    required this.enabled,
    required this.onChoose,
    required this.onRetry,
    super.key,
  });

  final List<Outlet> outlets;
  final AsyncValue<List<Outlet>> outletsValue;
  final bool owner;
  final String? selectedChoice;
  final String businessWideValue;
  final String? error;
  final bool enabled;
  final ValueChanged<String> onChoose;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    if (!outletsValue.hasValue) {
      if (outletsValue.hasError) {
        return AppField(
          label: 'Outlet',
          error: error ?? readFailureMessage(outletsValue.error!),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ShadButton.outline(
              height: AppTheme.controlHeight,
              onPressed: onRetry,
              child: const ButtonLabel('Try again'),
            ),
          ),
        );
      }
      return AppField(
        label: 'Outlet',
        child: LoadingTrace(
          label: 'Reading outlets',
          minHeight: MediaQuery.textScalerOf(context).scale(14) > 19 ? 140 : 64,
        ),
      );
    }
    if (outlets.isEmpty) {
      if (owner) {
        return AppField(
          label: 'Outlet',
          error: error,
          hint: 'No outlet is open yet, so this expense is business-wide.',
          child: Text('Business-wide', style: theme.bodyStrong),
        );
      }
      return AppField(
        label: 'Outlet',
        error: error ?? 'No outlet is open yet. Ask an owner to open one.',
        child: Text(
          'An outlet is needed before you can submit an expense.',
          style: theme.body,
        ),
      );
    }
    if (outlets.length == 1) {
      return AppField(
        label: 'Outlet',
        error: error,
        hint: 'Only one outlet is open, so this expense belongs here.',
        child: Text(outlets.first.name, style: theme.bodyStrong),
      );
    }
    final List<String> values = <String>[
      if (owner) businessWideValue,
      for (final Outlet outlet in outlets) outlet.id,
    ];
    return Semantics(
      container: true,
      label: 'Outlet',
      explicitChildNodes: true,
      child: AppField(
        label: 'Outlet',
        error: error,
        child: Wrap(
          alignment: WrapAlignment.start,
          children: <Widget>[
            ChoiceChips<String>(
              values: values,
              selected: selectedChoice ?? '',
              labelOf: (String value) {
                if (value == businessWideValue) return 'Business-wide';
                for (final Outlet outlet in outlets) {
                  if (outlet.id == value) return outlet.name;
                }
                return value;
              },
              enabled: enabled,
              onChoose: (String value) {
                if (!enabled) return;
                onChoose(value);
              },
            ),
          ],
        ),
      ),
    );
  }
}
