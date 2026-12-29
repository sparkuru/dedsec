import 'dart:async';

import 'package:ctos/app_manager/api.dart';
import 'package:ctos/app_manager/import_flow.dart';
import 'package:ctos/app_manager/page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _appMap({String label = '示例应用'}) => {
  'package': 'com.example.demo',
  'label': label,
  'version': '2.0.0',
  'versionCode': 20,
  'uid': 10001,
  'system': false,
  'source': '文件选择',
  'certs': ['AA:BB'],
  'permissions': <String>[],
  'granted': <String>[],
};

Map<String, dynamic> _previewMap({
  String token = 'tok-1',
  String label = '示例应用',
}) => {
  ..._appMap(label: label),
  'token': token,
  'installed': null,
  'signature': '签名有效',
  'compatibility': '与当前系统兼容',
  'signatureValid': true,
  'signatureCompatible': true,
  'compatible': true,
  'rootAvailable': true,
  'minSdk': 26,
  'abis': ['arm64-v8a'],
  'size': 1024,
};

Map<String, dynamic> _progress({String stage = 'copy', bool pick = true}) => {
  'id': 'import-17',
  'pick': pick,
  'bytes': 1024,
  'total': -1,
  'stage': stage,
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, null);
  });

  testWidgets('shows delayed progress and cancels the matching request', (
    tester,
  ) async {
    final pickResult = Completer<Object?>();
    final calls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      calls.add(call);
      switch (call.method) {
        case 'list':
          return [_appMap()];
        case 'pick':
          return pickResult.future;
        case 'importProgress':
          return _progress();
        case 'cancelImport':
          if (!pickResult.isCompleted) pickResult.complete(null);
          return true;
        default:
          return null;
      }
    });

    await tester.pumpWidget(
      const MaterialApp(home: AppManagerPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('apk-import-progress')), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(const Key('apk-import-progress')), findsOneWidget);
    await tester.tap(find.byKey(const Key('apk-import-cancel')));
    await tester.pumpAndSettle();

    expect(
      calls.where((call) => call.method == 'cancelImport').single.arguments,
      {'id': 'import-17'},
    );
    expect(find.text('已取消选择 APK。'), findsOneWidget);
    expect(find.byKey(const Key('apk-import-progress')), findsNothing);
    expect(find.text('APK 预览'), findsNothing);
  });

  testWidgets('continues a low-space request and opens its preview', (
    tester,
  ) async {
    final pickResult = Completer<Object?>();
    final calls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      calls.add(call);
      switch (call.method) {
        case 'list':
          return [_appMap()];
        case 'pick':
          return pickResult.future;
        case 'importProgress':
          return _progress(stage: 'confirm');
        case 'continueImport':
          if (!pickResult.isCompleted) {
            pickResult.complete(_previewMap(token: 'continued-token'));
          }
          return true;
        default:
          return null;
      }
    });

    await tester.pumpWidget(
      const MaterialApp(home: AppManagerPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const Key('apk-import-continue')), findsOneWidget);
    expect(find.textContaining('一半'), findsOneWidget);

    await tester.tap(find.byKey(const Key('apk-import-continue')));
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsOneWidget);
    expect(find.textContaining('已发送继续'), findsNothing);
    expect(
      calls.where((call) => call.method == 'continueImport').single.arguments,
      {'id': 'import-17'},
    );
    expect(calls.where((call) => call.method == 'cancelImport'), isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });

  testWidgets('external pending imports use the shared progress flow', (
    tester,
  ) async {
    late BuildContext flowContext;
    final pendingResult = Completer<Object?>();
    final calls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      calls.add(call);
      switch (call.method) {
        case 'pending':
          return pendingResult.future;
        case 'importProgress':
          return _progress(pick: false);
        case 'cancelImport':
          if (!pendingResult.isCompleted) pendingResult.complete(null);
          return true;
        default:
          return null;
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            flowContext = context;
            return const SizedBox();
          },
        ),
      ),
    );

    final pending = ApkImportFlow.of(flowContext).pending(
      flowContext,
      const AppManagerApi(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const Key('apk-import-progress')), findsOneWidget);
    expect(find.text('正在导入 APK'), findsOneWidget);
    await tester.tap(find.byKey(const Key('apk-import-cancel')));
    await tester.pumpAndSettle();

    expect(await pending, ApkImportOutcome.noPending);
    expect(
      calls.where((call) => call.method == 'cancelImport').single.arguments,
      {'id': 'import-17'},
    );
    expect(find.text('APK 预览'), findsNothing);
  });

  testWidgets('a stale cancel acknowledgement does not hide a completed APK', (
    tester,
  ) async {
    final pickResult = Completer<Object?>();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      switch (call.method) {
        case 'list':
          return [_appMap()];
        case 'pick':
          return pickResult.future;
        case 'importProgress':
          return _progress();
        case 'cancelImport':
          if (!pickResult.isCompleted) {
            pickResult.complete(_previewMap(token: 'finished-token'));
          }
          return false;
        default:
          return null;
      }
    });

    await tester.pumpWidget(
      const MaterialApp(home: AppManagerPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(find.byKey(const Key('apk-import-cancel')));
    await tester.pumpAndSettle();

    expect(find.text('APK 预览'), findsOneWidget);
    expect(find.text('已取消选择 APK。'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });

  testWidgets('back asks the host to cancel instead of dismissing progress', (
    tester,
  ) async {
    final pickResult = Completer<Object?>();
    final cancellations = <Object?>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      switch (call.method) {
        case 'list':
          return [_appMap()];
        case 'pick':
          return pickResult.future;
        case 'importProgress':
          return _progress();
        case 'cancelImport':
          cancellations.add(call.arguments);
          if (!pickResult.isCompleted) pickResult.complete(null);
          return true;
        default:
          return null;
      }
    });

    await tester.pumpWidget(
      const MaterialApp(home: AppManagerPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const Key('apk-import-progress')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(cancellations, [
      {'id': 'import-17'},
    ]);
    expect(find.byKey(const Key('apk-import-progress')), findsNothing);
  });

  testWidgets('serializes picker and pending previews across entry points', (
    tester,
  ) async {
    late BuildContext flowContext;
    var pickCalls = 0;
    var pendingCalls = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      switch (call.method) {
        case 'pick':
          pickCalls++;
          return _previewMap(token: 'first-token');
        case 'pending':
          pendingCalls++;
          return null;
        case 'importProgress':
          return null;
        default:
          return null;
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            flowContext = context;
            return const SizedBox();
          },
        ),
      ),
    );

    final first = ApkImportFlow.of(flowContext).pick(
      flowContext,
      const AppManagerApi(),
    );
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsOneWidget);
    expect(pickCalls, 1);

    final second = ApkImportFlow.of(flowContext).pending(
      flowContext,
      const AppManagerApi(),
    );
    await tester.pump();
    expect(pendingCalls, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await first, ApkImportOutcome.previewOpened);
    expect(await second, ApkImportOutcome.noPending);
    expect(pendingCalls, 1);
    expect(find.text('APK 预览'), findsNothing);
  });

  testWidgets('can replace a preview opened from the app list', (tester) async {
    var pickCalls = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      switch (call.method) {
        case 'list':
          return [_appMap()];
        case 'pick':
          pickCalls++;
          return _previewMap(
            token: 'token-$pickCalls',
            label: pickCalls == 1 ? '首次选包' : '再次选包',
          );
        case 'importProgress':
          return null;
        default:
          return null;
      }
    });

    await tester.pumpWidget(
      const MaterialApp(home: AppManagerPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pumpAndSettle();
    expect(find.text('首次选包'), findsOneWidget);
    expect(pickCalls, 1);

    final reselect = find.byKey(const Key('apk-pick-another'));
    final scrollable = find
        .descendant(
          of: find.byKey(const PageStorageKey('apk-preview-scroll')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(reselect, 200, scrollable: scrollable);
    await tester.ensureVisible(reselect);
    await tester.pumpAndSettle();
    await tester.tap(reselect);
    await tester.pumpAndSettle();

    expect(find.text('再次选包'), findsOneWidget);
    expect(find.text('首次选包'), findsNothing);
    expect(pickCalls, 2);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });

  testWidgets('does not start a duplicate preview replacement', (tester) async {
    late BuildContext flowContext;
    final pickResult = Completer<Object?>();
    var pickCalls = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      if (call.method == 'pick') {
        pickCalls++;
        return pickResult.future;
      }
      if (call.method == 'importProgress') return null;
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            flowContext = context;
            return const SizedBox();
          },
        ),
      ),
    );

    final first = ApkImportFlow.of(flowContext).pick(
      flowContext,
      const AppManagerApi(),
      replacePreview: true,
    );
    await tester.pump();
    expect(
      await ApkImportFlow.of(flowContext).pick(
        flowContext,
        const AppManagerApi(),
        replacePreview: true,
      ),
      ApkImportOutcome.busy,
    );
    expect(pickCalls, 1);

    pickResult.complete(null);
    await tester.pump();
    expect(await first, ApkImportOutcome.cancelled);
  });

  testWidgets('disposing the picker cancels its active host request', (
    tester,
  ) async {
    final pickResult = Completer<Object?>();
    final cancellations = <Object?>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(appsChannel, (
      call,
    ) async {
      switch (call.method) {
        case 'list':
          return [_appMap()];
        case 'pick':
          return pickResult.future;
        case 'importProgress':
          return _progress();
        case 'cancelImport':
          cancellations.add(call.arguments);
          if (!pickResult.isCompleted) pickResult.complete(null);
          return true;
        default:
          return null;
      }
    });

    await tester.pumpWidget(
      const MaterialApp(home: AppManagerPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const Key('apk-import-progress')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(cancellations, [
      {'id': 'import-17'},
    ]);
    expect(tester.takeException(), isNull);
  });
}
