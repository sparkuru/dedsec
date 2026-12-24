import 'dart:convert';

import 'package:ctos/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/overview_navigation.dart';

void main() {
  testWidgets('traffic chooser filters interfaces and rejects stale picks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const terminal = MethodChannel('ctos/terminal');
    var hasVpn = true;
    messenger.setMockMethodCallHandler(terminal, (_) async => null);
    messenger.setMockMethodCallHandler(native, (call) async {
      return switch (call.method) {
        'rootAuto' => jsonEncode({'root': true, 'attempted': true}),
        'deviceSnapshot' => '{}',
        'snapshot' => jsonEncode({
          'root': true,
          'networks': [],
          'kernel': {
            'source': 'test',
            'elapsed': 1000,
            'routes': '',
            'interfaces': [
              for (final name in [
                'lo',
                for (var i = 0; i < 40; i++) 'ccmni$i',
                'wlan0',
                if (hasVpn) 'tun0',
              ])
                {
                  'name': name,
                  'rx': 10,
                  'tx': 10,
                  'addresses': [],
                  'state': 'UP',
                },
            ],
          },
        }),
        _ => null,
      };
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(native, null);
      messenger.setMockMethodCallHandler(terminal, null);
    });
    await tester.pumpWidget(const CtosApp());
    await tester.pumpAndSettle();
    await selectOverviewCategory(tester, '网络');
    await revealOverviewContent(tester, find.text('lo'));
    await tester.tap(find.text('lo'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);
    final search = find.widgetWithText(TextField, '搜索网络接口');
    await tester.enterText(search, 'WLAN');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('wlan0'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    await tester.tap(find.text('wlan0'));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'tun');
    hasVpn = false;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tun0'));
    await tester.pumpAndSettle();
    expect(find.text('该接口已不可用，请重新选择'), findsOneWidget);
    expect(find.text('wlan0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
