import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_row_button.dart';
import '../ui/app_surface.dart';
import '../ui/app_text_field.dart';
import '../ui/initials_avatar.dart';
import '../ui/wrapping_button.dart';
import 'customer_quick_add_dialog.dart';

/// Picks the customer for a udhaar sale, or adds a new one without leaving
/// checkout.
///
/// The list comes from [customersProvider] and is filtered by name or phone.
/// Each row names the customer, shows their phone or "No phone added", and
/// states what they already owe (`₹750 due`). Selecting a customer shows the
/// chosen summary with the same facts and a Change action.
class CustomerPicker extends ConsumerStatefulWidget {
  const CustomerPicker({
    required this.businessId,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final String businessId;
  final Customer? selected;
  final ValueChanged<Customer?> onChanged;
  final bool enabled;

  @override
  ConsumerState<CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends ConsumerState<CustomerPicker> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  Future<void> _addCustomer() async {
    if (!widget.enabled) return;
    final QuickAddedCustomer? added = await showQuickAddCustomerDialog(
      context,
      create: (String name, String? phone) => ref
          .read(tenancyRepositoryProvider)
          .createCustomer(
            businessId: widget.businessId,
            name: name,
            phone: phone,
          ),
    );
    if (added == null || !mounted) return;
    ref.invalidate(customersProvider);
    widget.onChanged(
      Customer(
        id: added.id,
        businessId: widget.businessId,
        name: added.name,
        phone: added.phone,
        active: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);

    if (widget.selected case final Customer selected) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Customer', style: theme.bodyStrong),
          const SizedBox(height: Space.sm),
          _SelectedCustomer(
            customer: selected,
            enabled: widget.enabled,
            onChange: () => widget.onChanged(null),
          ),
          const SizedBox(height: Space.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: WrappingButton(
              label: 'Add customer',
              variant: AppButtonVariant.outline,
              enabled: widget.enabled,
              onPressed: _addCustomer,
              leading: const Icon(LucideIcons.userPlus, size: 16),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppTextField(
          label: 'Customer',
          controller: _search,
          enabled: widget.enabled,
          placeholder: 'Search by name or phone',
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.search,
          onChanged: (String value) => setState(() => _query = value),
        ),
        const SizedBox(height: Space.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: WrappingButton(
            label: 'Add customer',
            variant: AppButtonVariant.outline,
            enabled: widget.enabled,
            onPressed: _addCustomer,
            leading: const Icon(LucideIcons.userPlus, size: 16),
          ),
        ),
        const SizedBox(height: Space.sm),
        switch (customers) {
          AsyncValue<List<Customer>>(hasError: true, isLoading: false) =>
            _CustomerReadError(
              message: readFailureMessage(
                customers.error!,
                fallback:
                    'The customer list could not be read. Check your '
                    'connection and try again.',
              ),
              onRetry: () => ref.invalidate(customersProvider),
            ),
          AsyncValue<List<Customer>>(hasValue: true) => _CustomerResults(
            customers: customers.value!,
            query: _query,
            enabled: widget.enabled,
            onSelected: widget.onChanged,
            onClearSearch: _clearSearch,
          ),
          _ => SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                liveRegion: true,
                child: Text('Reading customers…', style: theme.tiny),
              ),
            ),
          ),
        },
      ],
    );
  }
}

class _CustomerReadError extends StatelessWidget {
  const _CustomerReadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: theme.body.copyWith(color: theme.dangerText),
          ),
        ),
        const SizedBox(height: Space.sm),
        WrappingButton(
          label: 'Try again',
          variant: AppButtonVariant.outline,
          onPressed: onRetry,
        ),
      ],
    );
  }
}

class _CustomerResults extends StatelessWidget {
  const _CustomerResults({
    required this.customers,
    required this.query,
    required this.enabled,
    required this.onSelected,
    required this.onClearSearch,
  });

  final List<Customer> customers;
  final String query;
  final bool enabled;
  final ValueChanged<Customer?> onSelected;
  final VoidCallback onClearSearch;

  static const int _initialLimit = 8;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String needle = query.trim().toLowerCase();
    final String needleDigits = needle.replaceAll(RegExp(r'[^0-9]'), '');
    final bool hasActive = customers.any(
      (Customer customer) => customer.active,
    );
    final List<Customer> matches = <Customer>[
      for (final Customer customer in customers)
        if (customer.active &&
            (needle.isEmpty ||
                customer.name.toLowerCase().contains(needle) ||
                (customer.phone?.toLowerCase().contains(needle) ?? false) ||
                (needleDigits.isNotEmpty &&
                    (customer.phone ?? '')
                        .replaceAll(RegExp(r'[^0-9]'), '')
                        .contains(needleDigits))))
          customer,
    ];
    if (matches.isEmpty) {
      final bool filtered = query.trim().isNotEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Semantics(
              liveRegion: true,
              child: Text(
                hasActive
                    ? 'No customers match “${query.trim()}”.'
                    : 'No customers yet. Add the first one.',
                style: theme.muted,
              ),
            ),
          ),
          if (filtered)
            Align(
              alignment: Alignment.centerLeft,
              child: WrappingButton(
                label: 'Clear search',
                variant: AppButtonVariant.outline,
                enabled: enabled,
                onPressed: onClearSearch,
              ),
            ),
        ],
      );
    }

    final bool showAll = needle.isNotEmpty || matches.length <= _initialLimit;
    final List<Customer> shown = showAll
        ? matches
        : matches.take(_initialLimit).toList();
    final int hidden = matches.length - shown.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < shown.length; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          _CustomerRow(
            customer: shown[i],
            enabled: enabled,
            onTap: () => onSelected(shown[i]),
          ),
        ],
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(
              'Showing $_initialLimit of ${matches.length} customers. Type a '
              'name or phone number to find someone else.',
              style: theme.tiny,
            ),
          ),
      ],
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({
    required this.customer,
    required this.enabled,
    required this.onTap,
  });

  final Customer customer;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final String phone = customer.phone?.trim().isNotEmpty == true
        ? customer.phone!.trim()
        : 'No phone added';
    final String due = customer.hasOutstanding
        ? '${formatPaise(customer.outstandingPaise)} due'
        : 'Clear';
    final Widget info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(customer.name, style: theme.bodyStrong),
        const SizedBox(height: Space.xxs),
        Text(phone, style: theme.tiny),
      ],
    );
    final Widget dueText = Text(
      due,
      style: theme.tiny.copyWith(
        color: customer.hasOutstanding ? theme.fg : scheme.mutedForeground,
        fontWeight: customer.hasOutstanding ? FontWeight.w600 : FontWeight.w400,
      ),
    );

    return AppRowButton(
      minHeight: 48,
      onPressed: enabled ? onTap : null,
      label: 'Select ${customer.name}, $phone, $due',
      excludeSemantics: true,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InitialsAvatar(initials: customer.initials),
          const SizedBox(width: Space.sm),
          Expanded(
            child: largeText
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      info,
                      const SizedBox(height: Space.xs),
                      dueText,
                    ],
                  )
                : info,
          ),
          if (!largeText) ...<Widget>[const SizedBox(width: Space.sm), dueText],
        ],
      ),
    );
  }
}

class _SelectedCustomer extends StatelessWidget {
  const _SelectedCustomer({
    required this.customer,
    required this.enabled,
    required this.onChange,
  });

  final Customer customer;
  final bool enabled;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final String phone = customer.phone?.trim().isNotEmpty == true
        ? customer.phone!.trim()
        : 'No phone added';
    final String due = customer.hasOutstanding
        ? '${formatPaise(customer.outstandingPaise)} due'
        : 'Clear';
    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(customer.name, style: theme.bodyStrong),
        const SizedBox(height: Space.xxs),
        Text(phone, style: theme.tiny),
        const SizedBox(height: Space.xxs),
        Text(
          due,
          style: theme.tiny.copyWith(
            color: customer.hasOutstanding
                ? theme.fg
                : theme.colorScheme.mutedForeground,
            fontWeight: customer.hasOutstanding
                ? FontWeight.w600
                : FontWeight.w400,
          ),
        ),
      ],
    );
    final Widget change = WrappingButton(
      label: 'Change',
      variant: AppButtonVariant.outline,
      enabled: enabled,
      onPressed: onChange,
    );

    return AppSurface(
      color: theme.quiet,
      borderColor: theme.colorScheme.border,
      radius: AppTheme.radius,
      padding: const EdgeInsets.all(Space.md),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool stacked = largeText || constraints.maxWidth < 360;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                details,
                const SizedBox(height: Space.sm),
                Align(alignment: Alignment.centerLeft, child: change),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              InitialsAvatar(initials: customer.initials),
              const SizedBox(width: Space.sm),
              Expanded(child: details),
              const SizedBox(width: Space.sm),
              change,
            ],
          );
        },
      ),
    );
  }
}
