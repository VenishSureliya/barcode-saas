import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Throwaway entry point: the real app, signed in as the demo owner so the
/// dashboard can be looked at without Supabase credentials.
void main() {
  trimIconFonts();
  runApp(signedInApp(const _Preview()));
}

class _Preview extends ConsumerWidget {
  const _Preview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ref.watch(darkModeProvider)
        ? AppTheme.dark()
        : AppTheme.light();

    return ShadApp(
      title: 'Stockly preview',
      theme: theme,
      darkTheme: theme,
      home: const AuthGate(),
    );
  }
}
