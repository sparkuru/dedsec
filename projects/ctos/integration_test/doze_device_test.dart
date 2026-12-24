import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ctos/main.dart' as app;
import '../test/helpers/root_navigation.dart';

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
    if (find.text('创建秘密库').evaluate().isNotEmpty) {
      await tester.tap(find.text('创建秘密库').last);
      await pumpSeconds(tester, 2);
    }
    final field = find.byKey(const ValueKey('password'));
    if (field.evaluate().isEmpty) return;
    await tester.enterText(field, password);
    final confirmation = find.byKey(const ValueKey('confirmation'));
    if (confirmation.evaluate().isNotEmpty) {
      await tester.enterText(confirmation, password);
    }
    final submit = find.widgetWithText(FilledButton, '创建秘密库').evaluate().isNotEmpty
        ? find.widgetWithText(FilledButton, '创建秘密库')
        : find.widgetWithText(FilledButton, '解锁秘密库');
    await tester.tap(submit.last);
    // The PBKDF2 key derivation runs on the board and can take tens of seconds.
    final after = <String>[];
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      final screen = visibleTexts(tester);
      if (after.isEmpty || after.last != screen) after.add(screen);
      if (find.byKey(const ValueKey('password')).evaluate().isEmpty) break;
    }
    debugPrint('UNLOCK_TRAIL: ${after.join(' || ')}');
  }

  Future<void> ensureUnlocked(WidgetTester tester, String password) async {
    if (find.text('重新读取连接信息').evaluate().isNotEmpty) {
      await tester.tap(find.text('重新读取连接信息'));
      await pumpSeconds(tester, 2);
    }
    await unlock(tester, password);
  }


  // WIP: needs integration_test/doze_host_driver.sh running alongside the test;
  // the device is offline, so this scenario has not run yet.
  testWidgets('keeps the ssh session across device doze', skip: true, (tester) async {
    const vaultPassword = String.fromEnvironment('VAULT_PASSWORD');
    const sshPassword = String.fromEnvironment('SSH_PASSWORD');
    expect(vaultPassword, isNotEmpty, reason: 'pass --dart-define=VAULT_PASSWORD');
    expect(sshPassword, isNotEmpty, reason: 'pass --dart-define=SSH_PASSWORD');
    app.main();
    await pumpSeconds(tester, 3);
    expect(rootDestination('概览'), findsOneWidget);
    await tester.tap(rootDestination('终端'));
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
    if (find.byKey(const Key('ssh-config-manual')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-config-manual')));
      await pumpSeconds(tester, 2);
    }
    if (!await waitFor(tester, find.byKey(const Key('ssh-host')), seconds: 60)) {
      // Re-enter once: distinguishes a first-navigation race from a blocked page.
      if (find.byKey(const Key('terminal-ssh-entry')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
        await pumpSeconds(tester, 2);
        await ensureUnlocked(tester, vaultPassword);
      }
    }
    await waitFor(tester, find.byKey(const Key('ssh-host')), seconds: 60);
    expect(find.byKey(const Key('ssh-host')), findsOneWidget,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.enterText(find.byKey(const Key('ssh-host')), '192.168.9.5');
    await tester.enterText(find.byKey(const Key('ssh-port')), '22225');
    await tester.enterText(find.byKey(const Key('ssh-username')), 'ctosdev');
    await tester.tap(find.byKey(const Key('ssh-other-authentication')));
    await pumpSeconds(tester, 2);
    await tester.tap(find.text('密码').last);
    await pumpSeconds(tester, 2);
    if (find.byKey(const Key('ssh-password')).evaluate().isNotEmpty) {
      await tester.enterText(find.byKey(const Key('ssh-password')), sshPassword);
    }
    await tester.tap(find.byKey(const Key('ssh-connect')));
    await pumpSeconds(tester, 3);
    if (await waitFor(tester, find.text('信任并保存'), seconds: 30)) {
      // A fresh vault has no known host yet; the root hop continues after saving.
      await tester.tap(find.text('信任并保存'));
      await pumpSeconds(tester, 5);
    }
    if (await waitFor(tester, find.byKey(const Key('ssh-secret-input')), seconds: 40)) {
      await tester.enterText(find.byKey(const Key('ssh-secret-input')), sshPassword);
      await tester.tap(find.byKey(const Key('ssh-secret-submit')));
      await pumpSeconds(tester, 3);
    }
    if (find.text('继续').evaluate().isNotEmpty) {
      await tester.tap(find.text('继续').last);
      await pumpSeconds(tester, 3);
    }
    expect(await waitFor(tester, find.byKey(const Key('terminal-output-view')), seconds: 60), isTrue,
        reason: 'the terminal did not become ready; screen: ${visibleTexts(tester)}');
    // A real command round trip and a UTF-8 check through the output snapshot.
    await tester.enterText(find.byKey(const Key('terminal-command-input')),
        'id>/tmp/ctos-it-marker');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 3);
    await tester.enterText(find.byKey(const Key('terminal-command-input')),
        'cat /tmp/ctos-utf8');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 3);
    await tester.tap(find.text('选择输出'));
    await pumpSeconds(tester, 2);
    await tester.tap(find.byTooltip('复制全部输出'));
    await pumpSeconds(tester, 1);
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final copied = clipboard?.text ?? '';
    expect(copied.contains('中文测试'), isTrue,
        reason: 'utf8 output missing from ${copied.length} copied chars');

    // The host drives device idle through adb root; the app only exposes a file
    // handshake in its files directory. Run integration_test/doze_host_driver.sh
    // in another shell while this test runs. The driver uses the same directory:
    // pass --dart-define=DOZE_SIGNAL_DIR to pin it, otherwise systemTemp is used.
    const signalDir = String.fromEnvironment('DOZE_SIGNAL_DIR');
    final cachePath = signalDir.isEmpty ? Directory.systemTemp.path : signalDir;
    debugPrint('DOZE-SIGNAL-DIR $cachePath');
    File signal(String name) => File('$cachePath/$name');
    const signals = [
      'doze-ready',
      'doze-idle-entered',
      'doze-idle-sent',
      'doze-unforce-entered',
      'doze-after-sent',
    ];
    for (final name in signals) {
      if (signal(name).existsSync()) signal(name).deleteSync();
    }

    Future<bool> waitForSignal(WidgetTester tester, String name, int seconds) async {
      for (var i = 0; i < seconds * 5; i++) {
        if (signal(name).existsSync()) return true;
        await tester.pump(const Duration(milliseconds: 200));
      }
      return signal(name).existsSync();
    }

    signal('doze-ready').writeAsStringSync('ready');
    final enteredIdle = await waitForSignal(tester, 'doze-idle-entered', 180);
    debugPrint('DOZE-IDLE-ENTERED $enteredIdle');
    expect(enteredIdle, isTrue, reason: 'the host driver did not report device idle');

    // One command inside idle: it only lands if the socket survived the freeze.
    await tester.enterText(
        find.byKey(const Key('terminal-command-input')), 'echo idle-marker>/tmp/doze-idle');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 5);
    signal('doze-idle-sent').writeAsStringSync('sent');

    final leftIdle = await waitForSignal(tester, 'doze-unforce-entered', 180);
    debugPrint('DOZE-LEFT-IDLE $leftIdle');
    expect(leftIdle, isTrue, reason: 'the host driver did not report leaving device idle');
    await pumpSeconds(tester, 5);

    await tester.enterText(
        find.byKey(const Key('terminal-command-input')), 'echo after-marker>/tmp/doze-after');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 5);
    signal('doze-after-sent').writeAsStringSync('sent');

    await tester.enterText(find.byKey(const Key('terminal-command-input')),
        'cat /tmp/doze-idle /tmp/doze-after');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 5);
    await tester.tap(find.text('选择输出'));
    await pumpSeconds(tester, 2);
    await tester.tap(find.byTooltip('复制全部输出'));
    await pumpSeconds(tester, 1);
    final afterDoze = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    debugPrint('DOZE-OUTPUT ${afterDoze.replaceAll('\n', ' <NL> ')}');
    expect(afterDoze.contains('idle-marker'), isTrue,
        reason: 'the session did not survive device idle; output: $afterDoze');
    expect(afterDoze.contains('after-marker'), isTrue,
        reason: 'the session did not work after device idle; output: $afterDoze');
  });
}
