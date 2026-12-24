import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ctos/main.dart' as app;
import '../test/helpers/root_navigation.dart';

/// On-device forwarding test: a config-declared LocalForward and
/// DynamicForward must carry real bytes and close on Stop.
///
///   flutter test integration_test/ssh_forward_device_test.dart -d <device> \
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

  Future<void> ensureVault(WidgetTester tester, String password) async {
    for (var attempt = 0; attempt < 5; attempt++) {
      if (find.text('暂不开启').evaluate().isNotEmpty) {
        await tester.tap(find.text('暂不开启'));
        await pumpSeconds(tester, 2);
        continue;
      }
      if (find.text('使用主口令').evaluate().isNotEmpty) {
        await tester.tap(find.text('使用主口令'));
        await pumpSeconds(tester, 2);
        continue;
      }
      final field = find.byKey(const ValueKey('password'));
      if (field.evaluate().isEmpty) {
        final createButton = find.widgetWithText(FilledButton, '创建秘密库');
        final sshEntry = find.byKey(const Key('terminal-ssh-entry'));
        if (createButton.evaluate().isNotEmpty) {
          await tester.tap(createButton.last);
        } else if (sshEntry.evaluate().isNotEmpty) {
          await tester.tap(sshEntry);
        }
        await pumpSeconds(tester, 3);
        continue;
      }
      await tester.enterText(field, password);
      final confirmation = find.byKey(const ValueKey('confirmation'));
      if (confirmation.evaluate().isNotEmpty) {
        await tester.enterText(confirmation, password);
      }
      final submit = find.widgetWithText(FilledButton, '创建秘密库').evaluate().isNotEmpty
          ? find.widgetWithText(FilledButton, '创建秘密库')
          : find.widgetWithText(FilledButton, '解锁秘密库');
      await tester.ensureVisible(submit.last);
      await tester.tap(submit.last);
      for (var i = 0; i < 240 && find.byKey(const ValueKey('password')).evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }
    expect(find.byKey(const Key('ssh-connect')), findsOneWidget,
        reason: 'the ssh page was not ready; screen: ${visibleTexts(tester)}');
  }

  // WIP: the config-host re-entry after saving the config is not stable yet.
  // WIP: leaving the config library and re-reading the managed host is not stable yet.
  testWidgets('forwards bytes and closes them on Stop', (tester) async {
    const vaultPassword = String.fromEnvironment('VAULT_PASSWORD');
    const sshPassword = String.fromEnvironment('SSH_PASSWORD');
    expect(vaultPassword, isNotEmpty);

    app.main();
    await pumpSeconds(tester, 3);
    await tester.tap(rootDestination('终端'));
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
    await pumpSeconds(tester, 2);
    await ensureVault(tester, vaultPassword);

    // Declare a forwarding host through the real config editor.
    await tester.scrollUntilVisible(find.byKey(const Key('ssh-connection-management')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('ssh-connection-management')));
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('ssh-manage-identities')));
    await pumpSeconds(tester, 3);
    await tester.tap(find.byKey(const Key('ssh-edit-config')));
    await pumpSeconds(tester, 3);
    await tester.enterText(find.byKey(const Key('ssh-config-content')),
        'Host fwd\n'
        '  HostName 192.168.9.5\n'
        '  Port 22225\n'
        '  User ctosdev\n'
        '  LocalForward 127.0.0.1:18080 127.0.0.1:22225\n'
        '  DynamicForward 127.0.0.1:11080\n');
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('ssh-config-preview')));
    await pumpSeconds(tester, 4);
    if (find.byKey(const Key('ssh-import-confirm')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-import-confirm')));
      await pumpSeconds(tester, 4);
    }
    // The saved-config receipt must be acknowledged before the page can leave.
    if (await waitFor(tester, find.byKey(const Key('ssh-import-acknowledge')), seconds: 30)) {
      await tester.tap(find.byKey(const Key('ssh-import-acknowledge')));
      await pumpSeconds(tester, 2);
    }
    await tester.binding.handlePopRoute();
    await pumpSeconds(tester, 5);
    // The page re-reads the managed config after the vault prompt is settled.
    await ensureVault(tester, vaultPassword);
    if (find.byKey(const Key('ssh-select-config-host')).evaluate().isEmpty
        && find.text('重新读取连接信息').evaluate().isNotEmpty) {
      await tester.tap(find.text('重新读取连接信息'));
      await pumpSeconds(tester, 2);
      await ensureVault(tester, vaultPassword);
    }
    expect(find.byKey(const Key('ssh-select-config-host')), findsOneWidget,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.byKey(const Key('ssh-select-config-host')));
    await pumpSeconds(tester, 2);
    expect(find.textContaining('ctosdev@192.168.9.5:22225'), findsWidgets,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.textContaining('ctosdev@192.168.9.5:22225').first);
    await pumpSeconds(tester, 2);
    await ensureVault(tester, vaultPassword);
    if (find.byKey(const Key('ssh-other-authentication')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-other-authentication')));
      await pumpSeconds(tester, 2);
      await tester.tap(find.text('密码').last);
      await pumpSeconds(tester, 2);
    }
    if (find.byKey(const Key('ssh-password')).evaluate().isNotEmpty) {
      await tester.enterText(find.byKey(const Key('ssh-password')), sshPassword);
    }
    if (find.byKey(const Key('ssh-save-password')).evaluate().isNotEmpty) {
      await tester.ensureVisible(find.byKey(const Key('ssh-save-password')));
      await tester.tap(find.byKey(const Key('ssh-save-password')));
    }
    expect(find.byKey(const Key('ssh-connect')), findsOneWidget,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.byKey(const Key('ssh-connect')));
    await pumpSeconds(tester, 3);
    if (await waitFor(tester, find.text('信任并保存'), seconds: 30)) {
      await tester.tap(find.text('信任并保存'));
      await pumpSeconds(tester, 5);
    }
    expect(await waitFor(tester, find.byKey(const Key('terminal-output-view')), seconds: 90), isTrue,
        reason: 'the terminal did not become ready; screen: ${visibleTexts(tester)}');

    // Real byte transfer through both listeners.
    final local = await Socket.connect('127.0.0.1', 18080);
    final localText = utf8.decode(await local.first.timeout(const Duration(seconds: 10)),
        allowMalformed: true);
    expect(localText.contains('SSH-'), isTrue, reason: 'local forward banner: $localText');
    await local.close();

    // SOCKS5 through the dynamic listener on a free port (1080 is taken by another app).
    final socks = await Socket.connect('127.0.0.1', 11080);
    final socksBuffer = <int>[];
    final socksCompleter = Completer<String>();
    late StreamSubscription<List<int>> socksSubscription;
    socksSubscription = socks.listen((data) {
      socksBuffer.addAll(data);
      final text = utf8.decode(socksBuffer, allowMalformed: true);
      if (!socksCompleter.isCompleted && text.contains('SSH-')) socksCompleter.complete(text);
    });
    socks.add(const [5, 1, 0]);
    final greetingDeadline = DateTime.now().add(const Duration(seconds: 5));
    while (socksBuffer.length < 2 && DateTime.now().isBefore(greetingDeadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(socksBuffer.length >= 2 && socksBuffer[1] == 0, isTrue,
        reason: 'socks greeting: $socksBuffer');
    socks.add(const [5, 1, 0, 1, 127, 0, 0, 1, 0x56, 0xD1]);
    final socksText = await socksCompleter.future.timeout(const Duration(seconds: 10));
    expect(socksText.contains('SSH-'), isTrue, reason: 'socks banner: $socksText');
    await socksSubscription.cancel();
    await socks.close();

    // Stop must close both forwarding listeners.
    await tester.tap(find.byTooltip('关闭会话'));
    await pumpSeconds(tester, 4);
    for (final port in [18080, 11080]) {
      await expectLater(Socket.connect('127.0.0.1', port), throwsA(isA<SocketException>()),
          reason: 'listener $port survived Stop');
    }
  });
}
