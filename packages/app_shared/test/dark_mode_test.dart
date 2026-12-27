import 'dart:async';

import 'package:app_shared/app_shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A store whose first read can be held open, so the test can change the theme
/// before the saved value arrives.
class _ControlledStore extends DarkModeStore {
  final Completer<bool> readGate = Completer<bool>();
  bool? written;

  @override
  Future<bool> read() => readGate.future;

  @override
  Future<void> write(bool dark) async => written = dark;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('it starts light when nothing is stored', () async {
    expect(DarkModeStore.key, 'gstock.darkMode');
    expect(await DarkModeStore().read(), isFalse);

    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(darkModeProvider), isFalse);
  });

  test('a broken stored value falls back to light', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      DarkModeStore.key: 'not-a-bool',
    });
    expect(await DarkModeStore().read(), isFalse);
  });

  test('set and toggle remember the choice on the device', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final ProviderSubscription<bool> sub = container.listen(
      darkModeProvider,
      (_, _) {},
    );
    addTearDown(sub.close);

    expect(container.read(darkModeProvider), isFalse);

    container.read(darkModeProvider.notifier).set(true);
    expect(container.read(darkModeProvider), isTrue);
    await Future<void>.delayed(Duration.zero);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(DarkModeStore.key), isTrue);

    container.read(darkModeProvider.notifier).toggle();
    expect(container.read(darkModeProvider), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getBool(DarkModeStore.key), isFalse);
  });

  test('a saved dark choice is restored on startup', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      DarkModeStore.key: true,
    });

    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final ProviderSubscription<bool> sub = container.listen(
      darkModeProvider,
      (_, _) {},
    );
    addTearDown(sub.close);

    // The provider is synchronous, so it starts light and then catches up
    // from device storage.
    expect(container.read(darkModeProvider), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(darkModeProvider), isTrue);
  });

  test(
    'a choice made before the saved read lands is not overwritten',
    () async {
      final _ControlledStore store = _ControlledStore();
      final ProviderContainer container = ProviderContainer(
        overrides: [darkModeStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      final ProviderSubscription<bool> sub = container.listen(
        darkModeProvider,
        (_, _) {},
      );
      addTearDown(sub.close);

      expect(container.read(darkModeProvider), isFalse);
      // The person explicitly picks light before storage answers "dark".
      container.read(darkModeProvider.notifier).set(false);
      store.readGate.complete(true);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(darkModeProvider), isFalse);
      expect(store.written, isFalse);
    },
  );

  test(
    'a seeded notifier starts on the stored value without a flash',
    () async {
      final ProviderContainer container = ProviderContainer(
        overrides: [
          darkModeProvider.overrideWith(() => DarkModeNotifier.seeded(true)),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(darkModeProvider), isTrue);

      container.read(darkModeProvider.notifier).set(false);
      await Future<void>.delayed(Duration.zero);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(DarkModeStore.key), isFalse);
    },
  );
}
