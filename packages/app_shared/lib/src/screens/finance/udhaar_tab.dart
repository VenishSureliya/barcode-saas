import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui/app_panel.dart';
import '../../widgets/ui/app_row_button.dart';
import '../../widgets/ui/app_text_field.dart';
import '../../widgets/ui/async_content.dart';
import '../../widgets/ui/button_label.dart';
import '../../widgets/ui/initials_avatar.dart';

/// Customers who owe the shop money, in plain shop words: "₹750 due" or
/// "Clear". Tapping a row opens that customer's khata.
class UdhaarTab extends ConsumerStatefulWidget {
  const UdhaarTab({super.key});

  @override
  ConsumerState<UdhaarTab> createState() => _UdhaarTabState();
}

class _UdhaarTabState extends ConsumerState<UdhaarTab> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    setState(() {});
  }

  void _open(Customer customer) {
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router == null) return;
    router.go(
      AppPath.customerKhata(customer.id),
      extra: AppPath.financeTab('udhaar'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);
    final String query = _search.text.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppTextField(
          label: 'Search customers',
          controller: _search,
          placeholder: 'Name or phone number',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.lg),
        AsyncContent<List<Customer>>(
          value: customers,
          height: 300,
          loading: 'Reading customer khatas',
          onRetry: () => ref.invalidate(customersProvider),
          builder: (List<Customer> all) {
            if (all.isEmpty) {
              return const EmptyState(
                title: 'No customers yet — sell on udhaar to add a khata',
                body:
                    'When you sell on udhaar, the customer and their balance '
                    'appear here.',
                icon: LucideIcons.handCoins,
              );
            }
            final List<Customer> shown = query.isEmpty
                ? all
                : all.where((Customer customer) {
                    final String name = customer.name.toLowerCase();
                    final String phone = (customer.phone ?? '').toLowerCase();
                    return name.contains(query) || phone.contains(query);
                  }).toList();
            if (shown.isEmpty) {
              return EmptyState(
                title: 'No dues in this search',
                body: 'Try another name or phone number.',
                icon: LucideIcons.searchX,
                action: ShadButton.outline(
                  height: AppTheme.controlHeight,
                  leading: const Icon(LucideIcons.x, size: 15),
                  onPressed: _clearSearch,
                  child: const ButtonLabel('Clear search'),
                ),
              );
            }

            final int due = shown.fold<int>(
              0,
              (int sum, Customer customer) => sum + customer.outstandingPaise,
            );
            final int dueCount = shown
                .where((Customer customer) => customer.hasOutstanding)
                .length;
            final List<Customer> sorted = <Customer>[...shown]
              ..sort((Customer a, Customer b) {
                final int byDue = b.outstandingPaise.compareTo(
                  a.outstandingPaise,
                );
                return byDue != 0 ? byDue : a.name.compareTo(b.name);
              });

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (dueCount == 0)
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          LucideIcons.circleCheck,
                          size: 17,
                          color: theme.link,
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Text(
                            'Nothing due — all khatas are clear',
                            style: theme.bodyStrong,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    dueCount == 1
                        ? '${formatPaise(due)} due from 1 customer'
                        : '${formatPaise(due)} due from $dueCount customers',
                    style: theme.bodyStrong,
                  ),
                const SizedBox(height: Space.md),
                AppPanel(
                  title: 'Customer khatas',
                  eyebrow: shown.length == 1
                      ? '1 customer'
                      : '${shown.length} customers',
                  subtitle: 'Tap a customer to see their bills and collect a payment.',
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int i = 0; i < sorted.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _CustomerRow(
                          customer: sorted[i],
                          onPressed: () => _open(sorted[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({required this.customer, required this.onPressed});

  final Customer customer;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String phone = (customer.phone ?? '').trim();
    final String phoneLine = phone.isEmpty ? 'No phone added' : phone;
    final String billLine =
        '${customer.openBillCount} ${customer.openBillCount == 1 ? 'bill' : 'bills'}';
    final bool due = customer.hasOutstanding;
    final String dueLine = due
        ? '${formatPaise(customer.outstandingPaise)} due'
        : 'Clear';
    final String label =
        '${customer.name}, $phoneLine, $dueLine, $billLine. Open khata';

    final Widget who = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InitialsAvatar(initials: customer.initials, size: 36),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(customer.name, style: theme.bodyStrong),
              const SizedBox(height: 2),
              Text(phoneLine, style: theme.tiny),
              const SizedBox(height: 2),
              Text(billLine, style: theme.tiny),
            ],
          ),
        ),
      ],
    );
    final Widget amount = Text(
      dueLine,
      style: theme.figure.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: due ? theme.link : theme.fg,
      ),
    );

    return AppRowButton(
      onPressed: onPressed,
      label: label,
      excludeSemantics: true,
      minHeight: 64,
      padding: const EdgeInsets.symmetric(
        vertical: Space.md,
        horizontal: Space.xs,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool stacked =
              constraints.maxWidth < 420 ||
              MediaQuery.textScalerOf(context).scale(14) > 19;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                who,
                const SizedBox(height: Space.sm),
                amount,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: who),
              const SizedBox(width: Space.md),
              amount,
            ],
          );
        },
      ),
    );
  }
}
