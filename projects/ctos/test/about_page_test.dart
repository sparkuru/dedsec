import 'dart:async';
import 'dart:io';
import 'package:ctos/about_page.dart';
import 'package:ctos/app_version.dart';
import 'package:ctos/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stable batches select only uploaded ctOS APKs by build number', () {
    Map<String, Object> batch(
      String tag,
      List<String> names, {
      bool draft = false,
      bool pre = false,
    }) => {
      'tag_name': tag,
      'draft': draft,
      'prerelease': pre,
      'assets': [
        for (final name in names) {'state': 'uploaded', 'name': name},
        {'state': 'starter', 'name': 'ctos-v8.0.0-8000.apk'},
      ],
    };
    expect(latestStable([]), isNull);
    expect(
      latestStable([
        batch('dedsec/20261225', [
          'other-v9.9.9-9099.apk',
          'ctos-v2.0.0-2000.apk.sha256',
          'ctos-v1.0.0-9999.apk',
        ]),
        batch('dedsec/20261224-2', ['ctos-v2.0.0-2000.apk'], draft: true),
        batch('dedsec/20261226', ['ctos-v3.0.0-3000.apk'], pre: true),
        batch('other/20261226', ['other-v3.0.0-3000.apk']),
        batch('dedsec/20261224', [
          'ctos-v1.0.0-1000.apk',
          'other-v9.0.0-9000.apk',
        ]),
        batch('dedsec/20261223', ['ctos-v0.99.9-999.apk']),
      ]),
      (version: '1.0.0-1000', code: 1000),
    );
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  bool opened = false;
  setUp(() {
    opened = false;
    messenger.setMockMethodCallHandler(appChannel, (call) async {
      if (call.method == 'app.version') return {'name': '0.1.0', 'code': 10};
      if (call.method == 'app.openRelease') opened = true;
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(appChannel, null));
  testWidgets('settings opens About with installed version', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SettingsPage(onExport: null))),
    );
    await tester.ensureVisible(find.text('关于'));
    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.text('ctOS 0.1.0 (10)'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
  });
  testWidgets(
    'manual checks distinguish empty, offline, current and new releases',
    (tester) async {
      final pending = Completer<CtosRelease?>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AboutCtosPage(
            check: () async {
              calls++;
              return switch (calls) {
                1 => pending.future,
                2 => throw const SocketException('offline'),
                3 => (version: '0.1.0-10', code: 10),
                _ => (version: '0.1.1-11', code: 11),
              };
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      await tester.tap(find.text('检查更新'));
      await tester.pump();
      await tester.tap(find.text('正在检查…'));
      await tester.pump();
      expect(calls, 1);
      pending.complete(null);
      await tester.pumpAndSettle();
      expect(find.textContaining('暂无 ctOS'), findsOneWidget);
      for (final text in ['无法连接 GitHub', '当前已是最新版本', '发现新版本 0.1.1-11']) {
        await tester.tap(find.text('检查更新'));
        await tester.pumpAndSettle();
        expect(find.textContaining(text), findsOneWidget);
      }
      expect(opened, isFalse);
      await tester.tap(find.text('查看发布页'));
      await tester.pumpAndSettle();
      expect(opened, isTrue);
    },
  );
}
