import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_dialog.dart';
import '../ui/app_row_button.dart';
import '../ui/app_text_field.dart';
import '../ui/async_content.dart';
import '../ui/button_label.dart';
import '../ui/initials_avatar.dart';
import '../ui/loading_trace.dart';

/// Picks a supplier for a purchase, or lets the shopkeeper add one inline.
///
/// The list only shows active suppliers, newest balances and phone numbers
/// included from `supplier_balances`. Searching matches a name or a phone
/// number, including the digits alone when someone types a number without
/// spaces. Adding a supplier happens in one dialog and returns the new row
/// straight to the caller, so the bill form never loses what was already
/// typed while a supplier was missing from the list.
Future<Supplier?> showSupplierPicker(
  BuildContext context, {
  Supplier? selected,
}) {
  return showAppDialog<Supplier>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) => PopScope(
      canPop: false,
      child: _SupplierPickerDialog(selectedId: selected?.id),
    ),
  );
}

class _SupplierPickerDialog extends ConsumerStatefulWidget {
  const _SupplierPickerDialog({this.selectedId});

  final String? selectedId;

  @override
  ConsumerState<_SupplierPickerDialog> createState() =>
      _SupplierPickerDialogState();
}

class _SupplierPickerDialogState extends ConsumerState<_SupplierPickerDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _adding = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _addSupplier() async {
    if (_adding) return;
    // Hide the row that opened the dialog while it is up, so the dialog's own
    // "Add supplier" submit is the only control with that name on screen.
    setState(() => _adding = true);
    final Supplier? created = await showAddSupplierDialog(context);
    if (!mounted) return;
    setState(() => _adding = false);
    if (created == null) return;
    Navigator.of(context).pop(created);
  }

  void _choose(Supplier supplier) {
    Navigator.of(context).pop(supplier);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<SupplierBalance>> suppliers = ref.watch(
      supplierBalancesProvider,
    );

    return AppDialog(
      title: Semantics(header: true, child: const Text('Choose a supplier')),
      description: const Text(
        'Pick the shop this bill came from, or add a new one.',
      ),
      maxWidth: 520,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            key: const Key('supplier-search'),
            label: 'Search suppliers',
            controller: _search,
            placeholder: 'e.g. Sharma Traders or phone',
            enabled: true,
            onChanged: (String value) {
              setState(() => _query = value.trim().toLowerCase());
            },
          ),
          const SizedBox(height: Space.md),
          if (!_adding)
            AppRowButton(
              key: const Key('supplier-add'),
              onPressed: _addSupplier,
              label: 'Add supplier',
              excludeSemantics: true,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.sm,
                vertical: Space.sm,
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    LucideIcons.circlePlus,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text('Add supplier', style: theme.bodyStrong),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Space.sm),
          AsyncContent<List<SupplierBalance>>(
            value: suppliers,
            loading: 'Reading suppliers',
            height: 120,
            onRetry: () => ref.invalidate(supplierBalancesProvider),
            builder: (List<SupplierBalance> all) => _supplierList(all),
          ),
        ],
      ),
    );
  }

  Widget _supplierList(List<SupplierBalance> all) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<SupplierBalance> active = all
        .where((SupplierBalance supplier) => supplier.active)
        .toList();

    if (active.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: Space.sm),
          EmptyState(
            key: const Key('supplier-empty'),
            title: 'No suppliers yet',
            body:
                'Add the shop you buy from, then record this bill against it.',
            icon: LucideIcons.store,
          ),
        ],
      );
    }

    final String query = _query;
    final String compactQuery = query.replaceAll(RegExp(r'[\s-]+'), '');
    final List<SupplierBalance> visible = query.isEmpty
        ? active
        : active.where((SupplierBalance supplier) {
            final String name = supplier.name.toLowerCase();
            final String phone = (supplier.phone ?? '').toLowerCase();
            final String compactPhone = phone.replaceAll(RegExp(r'[\s-]+'), '');
            return name.contains(query) ||
                phone.contains(query) ||
                (compactQuery.isNotEmpty &&
                    compactPhone.contains(compactQuery));
          }).toList();

    if (visible.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: Space.lg),
          Semantics(
            liveRegion: true,
            child: Text('No suppliers match "$query".', style: theme.muted),
          ),
          const SizedBox(height: Space.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: ShadButton.outline(
              height: 48,
              onPressed: () {
                _search.clear();
                setState(() => _query = '');
              },
              child: const ButtonLabel('Clear search'),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < visible.length; i++) ...<Widget>[
          if (i > 0) Container(height: 1, color: theme.colorScheme.border),
          _SupplierRow(
            key: Key('supplier-option-${visible[i].id}'),
            supplier: visible[i],
            selected: visible[i].id == widget.selectedId,
            onPressed: () => _choose(visible[i]),
          ),
        ],
      ],
    );
  }
}

class _SupplierRow extends StatelessWidget {
  const _SupplierRow({
    required this.supplier,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final SupplierBalance supplier;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String? phone = supplier.phone?.trim();
    final String phoneLabel = phone == null || phone.isEmpty ? '' : phone;
    final String label =
        '${supplier.name}${phoneLabel.isEmpty ? '' : ', $phoneLabel'}'
        '${selected ? ', selected' : ''}';

    return AppRowButton(
      onPressed: onPressed,
      selected: selected,
      label: label,
      excludeSemantics: true,
      minHeight: 48,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: Space.xxs),
            child: InitialsAvatar(initials: supplier.initials),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(supplier.name, style: theme.bodyStrong),
                if (phoneLabel.isNotEmpty) ...<Widget>[
                  const SizedBox(height: Space.xxs),
                  Text(phoneLabel, style: theme.tiny),
                ],
              ],
            ),
          ),
          if (selected) ...<Widget>[
            const SizedBox(width: Space.sm),
            Icon(LucideIcons.check, size: 16, color: scheme.primary),
          ],
        ],
      ),
    );
  }
}

/// Creates a supplier without leaving the bill, and returns it for selection.
Future<Supplier?> showAddSupplierDialog(BuildContext context) {
  return showAppDialog<Supplier>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) =>
        PopScope(canPop: false, child: const _AddSupplierDialog()),
  );
}

class _AddSupplierDialog extends ConsumerStatefulWidget {
  const _AddSupplierDialog();

  @override
  ConsumerState<_AddSupplierDialog> createState() => _AddSupplierDialogState();
}

class _AddSupplierDialogState extends ConsumerState<_AddSupplierDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _phoneFocus = FocusNode();
  bool _busy = false;
  String? _nameError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() {
        _nameError = 'Enter the supplier name.';
        _error = null;
      });
      _nameFocus.requestFocus();
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    final String phone = _phone.text.trim();
    final String email = _email.text.trim();
    final String address = _address.text.trim();
    setState(() {
      _busy = true;
      _nameError = null;
      _error = null;
    });

    try {
      final String id = await ref
          .read(tenancyRepositoryProvider)
          .createSupplier(
            businessId: businessId,
            name: name,
            phone: phone.isEmpty ? null : phone,
            email: email.isEmpty ? null : email,
            address: address.isEmpty ? null : address,
          );
      ref.invalidate(supplierBalancesProvider);
      if (!mounted) return;
      Navigator.of(context).pop<Supplier>(
        SupplierBalance(
          id: id,
          businessId: businessId,
          name: name,
          phone: phone.isEmpty ? null : phone,
          active: true,
          outstandingPaise: 0,
          billCount: 0,
        ),
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppDialog(
      title: Semantics(header: true, child: const Text('New supplier')),
      description: const Text(
        'Save the shop you buy from. You can pick it on the next bill too.',
      ),
      maxWidth: 440,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          enabled: !_busy,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          key: const Key('supplier-create-submit'),
          height: 48,
          enabled: !_busy,
          leading: _busy
              ? BusyDots(size: 3, color: theme.colorScheme.primaryForeground)
              : null,
          onPressed: _busy ? null : _submit,
          child: ButtonLabel(_busy ? 'Saving…' : 'Add supplier'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            key: const Key('supplier-name'),
            label: 'Name (required)',
            controller: _name,
            focusNode: _nameFocus,
            error: _nameError,
            placeholder: 'e.g. Sharma Traders',
            enabled: !_busy,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_nameError != null || _error != null) {
                setState(() {
                  _nameError = null;
                  _error = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            key: const Key('supplier-phone'),
            label: 'Phone (optional)',
            controller: _phone,
            focusNode: _phoneFocus,
            placeholder: 'e.g. 98200 11223',
            enabled: !_busy,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s]')),
            ],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            key: const Key('supplier-email'),
            label: 'Email (optional)',
            controller: _email,
            placeholder: 'e.g. orders@sharma.in',
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            key: const Key('supplier-address'),
            label: 'Address (optional)',
            controller: _address,
            placeholder: 'e.g. 12 Market Road',
            enabled: !_busy,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: Space.md),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
