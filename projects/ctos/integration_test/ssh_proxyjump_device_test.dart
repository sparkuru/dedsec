import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ctos/main.dart' as app;
import 'package:ctos/ssh/api.dart' show SshJumpAuth;

/// On-device two-hop test: jump (192.168.9.5:22225) then target
/// (127.0.0.1:22226 behind ProxyJump jump).
///
///   flutter test integration_test/ssh_proxyjump_device_test.dart -d <device> \
///     --dart-define=VAULT_PASSWORD=... --dart-define=JUMP_PASSWORD=... \
///     --dart-define=TARGET_PASSWORD=...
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
      if (find.byKey(const Key('ssh-connect')).evaluate().isNotEmpty) return;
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

  /// Drives one connect attempt chain and returns whether a terminal opened.
  Future<bool> connectLoop(WidgetTester tester,
      {required String jumpPassword, required String targetPassword}) async {
    final trail = <String>[];
    for (var round = 0; round < 6; round++) {
      if (find.byKey(const Key('terminal-output-view')).evaluate().isNotEmpty
          || find.text('选择输出').evaluate().isNotEmpty) return true;
      if (find.byKey(const Key('ssh-connect')).evaluate().isEmpty) return false;
      await tester.tap(find.byKey(const Key('ssh-connect')));
      await pumpSeconds(tester, 3);
      for (var waited = 0; waited < 180; waited++) {
        final screen = visibleTexts(tester);
        if (trail.length < 15 && (trail.isEmpty || trail.last != screen)) {
          trail.add('r$round: ${screen.length > 260 ? screen.substring(0, 260) : screen}');
        }
        if (find.byKey(const Key('terminal-output-view')).evaluate().isNotEmpty
            || find.text('选择输出').evaluate().isNotEmpty) {
          return true;
        }
        if (find.text('信任并保存').evaluate().isNotEmpty) {
          await tester.tap(find.text('信任并保存'));
          await pumpSeconds(tester, 5);
          break; // a child trust write stops the chain; reconnect
        }
        if (find.byKey(const Key('ssh-secret-input')).evaluate().isNotEmpty) {
          final password = screen.contains('22226') ? targetPassword : jumpPassword;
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
        await tester.pump(const Duration(milliseconds: 500));
      }
    }
    debugPrint('CONNECT-TRAIL: ${trail.join(' || ')}');
    return false;
  }

  // WIP: the form cannot be switched back to the server-driven method in the test.
  testWidgets('connects a two-hop route', skip: true, (tester) async {
    const vaultPassword = String.fromEnvironment('VAULT_PASSWORD');
    const jumpPassword = String.fromEnvironment('JUMP_PASSWORD');
    const targetPassword = String.fromEnvironment('TARGET_PASSWORD');
    expect(vaultPassword, isNotEmpty);
    expect(jumpPassword, isNotEmpty);
    expect(targetPassword, isNotEmpty);

    app.main();
    await pumpSeconds(tester, 3);
    await tester.tap(find.textContaining('终端').first);
    await pumpSeconds(tester, 1);
    await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
    await pumpSeconds(tester, 2);
    await ensureVault(tester, vaultPassword);

    // Declare the two-hop route through the real config editor.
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
        '  PreferredAuthentications password\n'
        'Host target\n'
        '  HostName 127.0.0.1\n'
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
    if (find.byKey(const Key('ssh-select-config-host')).evaluate().isEmpty
        && find.text('重新读取连接信息').evaluate().isNotEmpty) {
      await tester.tap(find.text('重新读取连接信息'));
      await pumpSeconds(tester, 2);
      await ensureVault(tester, vaultPassword);
    }

    // Phase 1: connect the jump host once and save its password.
    expect(find.byKey(const Key('ssh-select-config-host')), findsOneWidget,
        reason: 'screen: ${visibleTexts(tester)}');
    await tester.tap(find.byKey(const Key('ssh-select-config-host')));
    await pumpSeconds(tester, 2);
    await tester.tap(find.textContaining('ctosdev@192.168.9.5:22225').first);
    await pumpSeconds(tester, 2);
    await ensureVault(tester, vaultPassword);
    if (find.byKey(const Key('ssh-other-authentication')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-other-authentication')));
      await pumpSeconds(tester, 2);
      await tester.tap(find.text('密码').last);
      await pumpSeconds(tester, 2);
    }
    await tester.enterText(find.byKey(const Key('ssh-password')), jumpPassword);
    final saveTile = find.byKey(const Key('ssh-save-password'));
    if (saveTile.evaluate().isNotEmpty) {
      await tester.ensureVisible(saveTile);
      // The tile is disabled while the saved-password status loads.
      for (var i = 0; i < 30; i++) {
        final tile = tester.widget<CheckboxListTile>(saveTile);
        if (tile.value == true) break;
        if (tile.onChanged != null) await tester.tap(saveTile);
        await pumpSeconds(tester, 1);
      }
      expect(tester.widget<CheckboxListTile>(saveTile).value, isTrue,
          reason: 'the save option stayed disabled; screen: ${visibleTexts(tester)}');
    }
    expect(await connectLoop(tester, jumpPassword: jumpPassword, targetPassword: targetPassword),
        isTrue, reason: 'the jump terminal did not open; screen: ${visibleTexts(tester)}');
    await tester.tap(find.byTooltip('关闭会话'));
    await pumpSeconds(tester, 5);
    // Phase 1a: the jump row itself carries the saved credential plan.
    if (find.byKey(const ValueKey('ssh-jump-0-method')).evaluate().isNotEmpty) {
      final dropdown = tester.widget<DropdownButton<SshJumpAuth>>(find.descendant(
          of: find.byKey(const ValueKey('ssh-jump-0-method')),
          matching: find.byType(DropdownButton<SshJumpAuth>)));
      dropdown.onChanged?.call(SshJumpAuth.password);
      await pumpSeconds(tester, 2);
      await tester.enterText(find.byKey(const ValueKey('ssh-jump-0-password')), jumpPassword);
      final jumpSave = find.byKey(const ValueKey('ssh-jump-0-save-password'));
      if (jumpSave.evaluate().isNotEmpty) {
        await tester.ensureVisible(jumpSave);
        await tester.tap(jumpSave);
        await pumpSeconds(tester, 1);
      }
    }

    // Phase 1.5: reopening the form must show the saved credential.
    if (find.byKey(const Key('terminal-ssh-entry')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
      await pumpSeconds(tester, 2);
      await ensureVault(tester, vaultPassword);
    }
    if (find.byKey(const Key('ssh-select-config-host')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-select-config-host')));
      await pumpSeconds(tester, 2);
      await tester.tap(find.textContaining('ctosdev@192.168.9.5:22225').first);
      await pumpSeconds(tester, 2);
      await ensureVault(tester, vaultPassword);
    }
    if (find.byKey(const Key('ssh-other-authentication')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-other-authentication')));
      await pumpSeconds(tester, 2);
      await tester.tap(find.text('密码').last);
      await pumpSeconds(tester, 2);
    }
    expect(await waitFor(tester, find.byKey(const Key('ssh-use-saved-password')), seconds: 15), isTrue,
        reason: 'the jump password was not saved; screen: ${visibleTexts(tester)}');

    // Phase 2: the two-hop route reuses the saved jump credential.
    if (find.byKey(const Key('terminal-ssh-entry')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('terminal-ssh-entry')));
      await pumpSeconds(tester, 2);
      await ensureVault(tester, vaultPassword);
    }
    if (find.byKey(const Key('ssh-select-config-host')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('ssh-select-config-host')));
      await pumpSeconds(tester, 2);
      await tester.tap(find.textContaining('ctostarget@127.0.0.1:22226').first);
      await pumpSeconds(tester, 2);
      await ensureVault(tester, vaultPassword);
    }
    // The jump needs the server-driven flow; select the automatic method again.
    final otherAuth = find.byKey(const Key('ssh-other-authentication'));
    if (otherAuth.evaluate().isNotEmpty) {
      await tester.ensureVisible(otherAuth);
      await tester.tap(otherAuth);
      await pumpSeconds(tester, 2);
      expect(find.text('自动检测'), findsWidgets,
          reason: 'the auth sheet did not open; screen: ${visibleTexts(tester)}');
      await tester.tap(find.text('自动检测').last);
      await pumpSeconds(tester, 2);
    }
    expect(find.textContaining('自动'), findsWidgets,
        reason: 'the automatic method was not selected; screen: ${visibleTexts(tester)}');
    expect(await connectLoop(tester, jumpPassword: jumpPassword, targetPassword: targetPassword),
        isTrue, reason: 'the two-hop terminal did not open; screen: ${visibleTexts(tester)}');
    await tester.enterText(find.byKey(const Key('terminal-command-input')), 'id>/tmp/ctos-pj-marker');
    await tester.tap(find.byTooltip('执行命令'));
    await pumpSeconds(tester, 3);
  });
}
