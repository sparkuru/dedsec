import 'dart:async';
import 'dart:io';
import 'package:ctos/about_page.dart';
import 'package:ctos/app_version.dart';
import 'package:ctos/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only stable ctOS releases compete in numeric order', () {
    Map<String, Object> item(
      String tag, {
      bool draft = false,
      bool pre = false,
    }) => {'tag_name': tag, 'draft': draft, 'prerelease': pre};
    expect(latestStable([]), isNull);
    expect(
      latestStable([
        item('other/v9.9.9-9099'),
        item('ctos/v1.0.0-9999'),
        item('ctos/v1.0.0-1000'),
        item('ctos/v2.0.0-2000', draft: true),
        item('ctos/v3.0.0-3000', pre: true),
        item('ctos/v3.0.0-3000-beta'),
        item('ctos/v1.10.0-1100'),
        item('ctos/v1.9.1-1091'),
      ]),
      '1.10.0-1100',
    );
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? opened;
  setUp(() {
    opened = null;
    messenger.setMockMethodCallHandler(appChannel, (call) async {
      if (call.method == 'app.version') return {'name': '0.1.0', 'code': 10};
      if (call.method == 'app.openRelease') opened = call.arguments as String;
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
      final pending = Completer<String?>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AboutCtosPage(
            check: () async {
              calls++;
              return switch (calls) {
                1 => pending.future,
                2 => throw const SocketException('offline'),
                3 => '0.1.0-10',
                _ => '0.1.1-11',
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
      expect(opened, isNull);
      await tester.tap(find.text('查看发布页'));
      await tester.pumpAndSettle();
      expect(opened, 'ctos/v0.1.1-11');
    },
  );
}
