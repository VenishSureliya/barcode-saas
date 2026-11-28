import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  trimIconFonts();
  runApp(const ProviderScope(child: MobileApp()));
}

class MobileApp extends ConsumerWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ref.watch(darkModeProvider)
        ? AppTheme.dark()
        : AppTheme.light();

    return ShadApp(
      title: 'Stockly',
      theme: theme,
      darkTheme: theme,
      home: const AppShell(),
    );
  }
}
