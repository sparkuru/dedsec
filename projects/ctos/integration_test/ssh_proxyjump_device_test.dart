import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ctos/main.dart' as app;
import '../test/helpers/root_navigation.dart';

/// On-device two-hop test in one session (integration runs uninstall the app):
/// create the vault, write the config, directly save both hop passwords, then
/// connect target through ProxyJump jump and run a marker command.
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
      if (find.byKey(const Key('ssh-host')).evaluate().isNotEmpty
          || find.byKey(const Key('ssh-connect')).evaluate().isNotEmpty) return;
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

  /// Answers trust and continuation prompts until the terminal appears.
  Future<bool> finishConnect(WidgetTester tester, String password) async {
    final trail = <String>[];
    for (var waited = 0; waited < 240; waited++) {
      final current = visibleTexts(tester);
      if (trail.isEmpty || trail.last != current) {
        trail.add(current.length > 200 ? current.substring(0, 200) : current);
      }
      if (find.byKey(const Key('terminal-output-view')).evaluate().isNotEmpty
          || find.text('选择输出').evaluate().isNotEmpty) return true;
      if (find.text('信任并保存').evaluate().isNotEmpty) {
        await tester.tap(find.text('信任并保存'));
        await pumpSeconds(tester, 5);
        continue;
      }
      if (find.text('信任新指纹并继续').evaluate().isNotEmpty) {
        await tester.tap(find.text('信任新指纹并继续'));
        await pumpSeconds(tester, 5);
        continue;
      }
      if (find.byKey(const Key('ssh-secret-input')).evaluate().isNotEmpty) {
        await tester.enterText(find.byKey(const Key('ssh-secret-input')), password);
        await tester.tap(find.byKey(const Key('ssh-secret-submit')));
        await pumpSeconds(tester, 3);
        continue;
      }
      if (find.text('继续').evaluate().isNotEmpty) {
        await tester.tap(find.text('继续').last);
        await pumpSeconds(tester, 3);
        continue;
      }
      // A child trust write stops the chain on purpose; reconnect to continue.
      if (find.textContaining('已有终端或连接请求').evaluate().isNotEmpty) {
        await pumpSeconds(tester, 4);
        continue;
      }
      final reconnect = find.byKey(const Key('ssh-connect'));
      if (find.textContaining('已中止').evaluate().isNotEmpty
          && reconnect.evaluate().isNotEmpty) {
        await pumpSeconds(tester, 3);
        await tester.ensureVisible(reconnect);
        await tester.tap(reconnect);
        await pumpSeconds(tester, 5);
        continue;
      }
      await tester.pump(const Duration(milliseconds: 500));
    }
    debugPrint('FINISH-TRAIL: ${trail.join(' || ')}');
    return false;
  }

  Future<void> closeSession(WidgetTester tester) async {
    if (find.byTooltip('关闭会话').evaluate().isEmpty) return;
    await tester.tap(find.byTooltip('关闭会话'));
    await pumpSeconds(tester, 5);
  }

  /// Directly connects to one endpoint and saves its password.
  Future<void> savePassword(WidgetTester tester,
      {required String vaultPassword,
      required String host,
      required int port,
      required String user,
      required String password}) async {
    await ensureVault(tester, vaultPassword);
    if (find.text('切换到手动连接').evaluate().isNotEmpty) {
      await tester.tap(find.text('切换到手动连接'));
      await pumpSeconds(tester, 2);
    }
    expect(find.byKey(const Key('ssh-host')), findsOneWidget,
        reason: 'manual fields missing; screen: ${visibleTexts(tester)}');
    await tester.enterText(find.byKey(const Key('ssh-host')), host);
    await tester.enterText(find.byKey(const Key('ssh-port')), '$port');
    await tester.enterText(find.byKey(const Key('ssh-username')), user);
    final auth = find.byKey(const Key('ssh-other-authentication'));
    if (auth.evaluate().isNotEmpty) {
      await tester.tap(auth);
      await pumpSeconds(tester, 2);
      await tester.tap(find.text('密码').last);
      await pumpSeconds(tester, 2);
    }
    if (find.byKey(const Key('ssh-password')).evaluate().isNotEmpty) {
      await tester.enterText(find.byKey(const Key('ssh-password')), password);
    }
    final saveTile = find.byKey(const Key('ssh-save-password'));
    if (saveTile.evaluate().isNotEmpty) {
      await tester.ensureVisible(saveTile);
      for (var i = 0; i < 30; i++) {
        final tile = tester.widget<CheckboxListTile>(saveTile);
        if (tile.value == true) break;
        if (tile.onChanged != null) await tester.tap(saveTile);
        await pumpSeconds(tester, 1);
      }
      expect(tester.widget<CheckboxListTile>(saveTile).value, isTrue,
          reason: 'the save option stayed disabled; screen: ${visibleTexts(tester)}');
    }
    final connect = find.byKey(const Key('ssh-connect'));
    await tester.ensureVisible(connect);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(connect);
    await pumpSeconds(tester, 3);
    expect(await finishConnect(tester, password), isTrue,
        reason: 'direct terminal did not open; screen: ${visibleTexts(tester)}');
    await closeSession(tester);
  }

  // WIP: the post-trust reconnect never reaches a two-hop terminal.
  testWidgets('connects a two-hop route in one session', skip: true, (tester) async {
    const vaultPassword = String.fromEnvironment('VAULT_PASSWORD');
    const jumpPassword = String.fromEnvironment('JUMP_PASSWORD');
    const targetPassword = String.fromEnvironment('TARGET_PASSWORD');
    expect(vaultPassword, isNotEmpty);
    expect(jumpPassword, isNotEmpty);
    expect(targetPassword, isNotEmpty);

    app.main();
    await pumpSeconds(tester, 3);
    await tester.tap(rootDestination('终端'));
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
    await pumpSeconds(tester, 2);
    await ensureVault(tester, vaultPassword);

    // Write the two-hop config; the target is directly reachable so its
    // password can be saved before the route needs it.
    await tester.scrollUntilVisible(find.byKey(const Key('ssh-connection-management')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('ssh-connection-management')));
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('ssh-manage-identities')));
    await pumpSeconds(tester, 3);
    await tester.tap(find.byKey(const Key('ssh-edit-config')));
    await pumpSeconds(tester, 3);
    await tester.enterText(find.byKey(const Key('ssh-config-content')),
        'Host jump\n'
        '  HostName 192.168.9.5\n'
        '  Port 22225\n'
        '  User ctosdev\n'
        'Host target\n'
        '  HostName 192.168.9.5\n'
        '  Port 22226\n'
        '  User ctostarget\n'
        '  ProxyJump jump\n');
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('ssh-config-preview')));
    await pumpSeconds(tester, 4);
    if (find.byKey(const Key('ssh-import-confirm')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-import-confirm')));
      await pumpSeconds(tester, 4);
    }
    if (await waitFor(tester, find.byKey(const Key('ssh-import-acknowledge')), seconds: 30)) {
      await tester.tap(find.byKey(const Key('ssh-import-acknowledge')));
      await pumpSeconds(tester, 2);
    }
    await tester.binding.handlePopRoute();
    await pumpSeconds(tester, 5);
    await ensureVault(tester, vaultPassword);

    // Save both hop passwords through direct connections.
    await savePassword(tester,
        vaultPassword: vaultPassword, host: '192.168.9.5', port: 22225,
        user: 'ctosdev', password: jumpPassword);
    await savePassword(tester,
        vaultPassword: vaultPassword, host: '192.168.9.5', port: 22226,
        user: 'ctostarget', password: targetPassword);

    // Connect the configured two-hop route in the default automatic mode.
    await ensureVault(tester, vaultPassword);
    final picker = find.text('选择配置主机').evaluate().isNotEmpty
        ? find.text('选择配置主机') : find.text('更换配置主机');
    expect(picker, findsWidgets, reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(picker.first);
    await pumpSeconds(tester, 2);
    await tester.tap(find.textContaining('ctostarget@192.168.9.5:22226').first);
    await pumpSeconds(tester, 2);
    await ensureVault(tester, vaultPassword);
    final connect = find.byKey(const Key('ssh-connect'));
    await tester.ensureVisible(connect);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(connect);
    await pumpSeconds(tester, 3);
    expect(await finishConnect(tester, targetPassword), isTrue,
        reason: 'the two-hop terminal did not open; screen: ${visibleTexts(tester)}');
    await tester.enterText(find.byKey(const Key('terminal-command-input')), 'id>/tmp/ctos-pj-marker');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 3);
  });
}
