import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ctos/main.dart' as app;

/// On-device tests: the real app, the real native libraries and the board.
///
/// Secrets come from `--dart-define` so nothing is stored in the source tree:
///   flutter test integration_test/ssh_device_test.dart -d <device> \
///     --dart-define=VAULT_PASSWORD=... --dart-define=SSH_PASSWORD=...
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSeconds(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<bool> waitFor(WidgetTester tester, Finder finder, {int seconds = 20}) async {
    for (var i = 0; i < seconds * 5; i++) {
      if (finder.evaluate().isNotEmpty) return true;
      await tester.pump(const Duration(milliseconds: 200));
    }
    return finder.evaluate().isNotEmpty;
  }

  String visibleTexts(WidgetTester tester) {
    final texts = <String>[];
    for (final element in find.byType(Text).evaluate()) {
      final data = (element.widget as Text).data;
      if (data != null && data.isNotEmpty) texts.add(data);
    }
    return texts.join(' | ');
  }

  Future<void> unlock(WidgetTester tester, String password) async {
    if (find.text('使用主口令').evaluate().isNotEmpty) {
      await tester.tap(find.text('使用主口令'));
      await pumpSeconds(tester, 2);
    }
    final field = find.byKey(const ValueKey('password'));
    if (field.evaluate().isEmpty) return;
    await tester.enterText(field, password);
    await tester.tap(find.widgetWithText(FilledButton, '解锁秘密库').last);
    await pumpSeconds(tester, 4);
  }

  Future<void> ensureUnlocked(WidgetTester tester, String password) async {
    if (find.text('重新读取连接信息').evaluate().isNotEmpty) {
      await tester.tap(find.text('重新读取连接信息'));
      await pumpSeconds(tester, 2);
    }
    await unlock(tester, password);
  }


  testWidgets('connects the fixture host through the real ui', (tester) async {
    const vaultPassword = String.fromEnvironment('VAULT_PASSWORD');
    const sshPassword = String.fromEnvironment('SSH_PASSWORD');
    expect(vaultPassword, isNotEmpty, reason: 'pass --dart-define=VAULT_PASSWORD');
    expect(sshPassword, isNotEmpty, reason: 'pass --dart-define=SSH_PASSWORD');
    app.main();
    await pumpSeconds(tester, 3);
    expect(find.textContaining('概览'), findsWidgets);
    await tester.tap(find.textContaining('终端').first);
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
    final trail = <String>[];
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      final screen = visibleTexts(tester);
      if (trail.isEmpty || trail.last != screen) trail.add(screen);
    }
    debugPrint('TRAIL: ${trail.join(' || ')}');
    await ensureUnlocked(tester, vaultPassword);
    expect(find.byKey(const Key('ssh-select-config-host')), findsOneWidget,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.byKey(const Key('ssh-select-config-host')));
    await pumpSeconds(tester, 2);
    expect(find.textContaining('ctosdev@192.168.9.5:22225'), findsWidgets,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.textContaining('ctosdev@192.168.9.5:22225').first);
    await pumpSeconds(tester, 2);
    await ensureUnlocked(tester, vaultPassword);
    expect(find.byKey(const Key('ssh-connect')), findsOneWidget,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.byKey(const Key('ssh-connect')));
    await pumpSeconds(tester, 3);
    if (await waitFor(tester, find.byKey(const Key('ssh-secret-input')), seconds: 30)) {
      await tester.enterText(find.byKey(const Key('ssh-secret-input')), sshPassword);
      await tester.tap(find.byKey(const Key('ssh-secret-submit')));
      await pumpSeconds(tester, 3);
    }
    if (find.text('继续').evaluate().isNotEmpty) {
      await tester.tap(find.text('继续').last);
      await pumpSeconds(tester, 3);
    }
    expect(await waitFor(tester, find.text('执行命令'), seconds: 60), isTrue,
        reason: 'the terminal did not become ready');
  });
}
