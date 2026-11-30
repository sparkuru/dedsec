import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thanox_bridge/permission_batch.dart';
import 'package:thanox_bridge/permission_batch_page.dart';

const _target = BatchTarget(
  packageName: 'dev.test.camera',
  userId: 0,
  uid: 10123,
  identityToken: 'installation-token',
);

const _snapshotCaution = '读取结果只是当时的快照；未确认的操作请稍后刷新核对，已提交的请求可能继续。';
const _oldSnapshotClaim = '最终状态以最近一次读取为准，之后仍可能变化。';

String _label(String state) => switch (state) {
  'ALLOW_ALWAYS' => '始终允许',
  'DENY' => '拒绝',
  'IGNORE' => '忽略',
  _ => state,
};

String _error(Object error) =>
    error is PlatformException ? error.message ?? '请求失败' : '无法读取应用信息';

class _Fixture {
  final Map<int, String> states = {26: 'DENY', 3: 'ALLOW_ALWAYS'};
  final List<String> writes = [];
  List<BatchItemResult> results = [];
  int reads = 0;

  BatchSnapshot snapshot({String? serviceError}) => BatchSnapshot(
    target: _target,
    serviceError: serviceError,
    operations: [
      BatchOperation(
        code: 26,
        name: 'CAMERA',
        permission: 'android.permission.CAMERA',
        runtime: true,
        state: states[26]!,
        allowedStates: ['ALLOW_ALWAYS', 'DENY'],
      ),
      BatchOperation(
        code: 3,
        name: 'VIBRATE',
        permission: 'android.permission.VIBRATE',
        runtime: false,
        state: states[3]!,
        allowedStates: ['ALLOW_ALWAYS', 'IGNORE'],
      ),
      BatchOperation(
        code: 0,
        name: 'COARSE_LOCATION',
        permission: 'android.permission.ACCESS_COARSE_LOCATION',
        runtime: true,
        state: 'DENY',
        allowedStates: [],
      ),
    ],
  );

  Future<BatchSnapshot> read() async {
    reads++;
    return snapshot();
  }

  Future<BatchWriteResult> write(int code, String mode) async {
    writes.add('$code:$mode');
    states[code] = mode;
    return BatchWriteResult(
      requestedState: mode,
      observedState: mode,
      matched: true,
    );
  }

  Widget page({
    Future<BatchWriteResult> Function(int, String)? write,
    BatchSnapshot? initial,
  }) => PermissionBatchPage(
    initial: initial ?? snapshot(),
    targetLabel: '相机测试',
    read: read,
    write: write ?? this.write,
    stateLabel: _label,
    errorLabel: _error,
    onResults: (value) => results = value,
  );
}

Future<void> _select(WidgetTester tester, int code, String label) async {
  final dropdown = find.byKey(ValueKey('batch-choice-$code'));
  await tester.scrollUntilVisible(
    dropdown,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _selectBoth(WidgetTester tester) async {
  await _select(tester, 26, '始终允许');
  await _select(tester, 3, '忽略');
}

Future<void> _apply(WidgetTester tester) async {
  final button = find.text('应用 2 项修改');
  await tester.scrollUntilVisible(
    button,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mixed choices apply once and report final observations', (
    tester,
  ) async {
    final fixture = _Fixture();
    final first = Completer<BatchWriteResult>();
    Future<BatchWriteResult> write(int code, String mode) {
      fixture.writes.add('$code:$mode');
      if (code == 26) return first.future;
      fixture.states[code] = mode;
      return Future.value(
        BatchWriteResult(
          requestedState: mode,
          observedState: mode,
          matched: true,
        ),
      );
    }

    await tester.pumpWidget(MaterialApp(home: fixture.page(write: write)));
    expect(find.text('dev.test.camera\n用户 0 · UID 10123'), findsOneWidget);
    expect(find.byKey(const ValueKey('batch-choice-0')), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await _selectBoth(tester);
    final button = find.text('应用 2 项修改');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final apply = tester.widget<FilledButton>(find.byType(FilledButton));
    apply.onPressed!();
    apply.onPressed!();
    await tester.pump();
    expect(fixture.writes, ['26:ALLOW_ALWAYS']);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(fixture.results.first.outcome, BatchOutcome.inFlight);

    fixture.states[26] = 'ALLOW_ALWAYS';
    first.complete(
      const BatchWriteResult(
        requestedState: 'ALLOW_ALWAYS',
        observedState: 'ALLOW_ALWAYS',
        matched: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(fixture.writes, ['26:ALLOW_ALWAYS', '3:IGNORE']);
    expect(fixture.reads, 4);
    expect(fixture.results.map((result) => result.outcome), [
      BatchOutcome.confirmed,
      BatchOutcome.confirmed,
    ]);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('batch-result-3')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('已在最终读取中确认'), findsNWidgets(2));
    await tester.scrollUntilVisible(
      find.text('返回详情并刷新后，可再次选择修改。'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('返回详情并刷新后，可再次选择修改。'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('timeout shows uncertain result and skips remaining item', (
    tester,
  ) async {
    final fixture = _Fixture();
    Future<BatchWriteResult> write(int code, String mode) {
      fixture.writes.add('$code:$mode');
      throw PlatformException(
        code: 'operation_timeout',
        message: '请求超时，可能仍会执行',
      );
    }

    await tester.pumpWidget(MaterialApp(home: fixture.page(write: write)));
    await _selectBoth(tester);
    await _apply(tester);
    await tester.pumpAndSettle();
    expect(fixture.writes, ['26:ALLOW_ALWAYS']);
    expect(fixture.results.map((result) => result.outcome), [
      BatchOutcome.uncertain,
      BatchOutcome.skipped,
    ]);
    await tester.scrollUntilVisible(
      find.text(_snapshotCaution),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(_snapshotCaution), findsOneWidget);
    expect(find.text(_oldSnapshotClaim), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('batch-result-3')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('结果未确认'), findsOneWidget);
    expect(find.text('未执行'), findsOneWidget);
    expect(find.text('请求超时，可能仍会执行'), findsOneWidget);
    expect(find.text('已在最终读取中确认'), findsNothing);
  });

  testWidgets('failed final read keeps earlier readbacks provisional', (
    tester,
  ) async {
    final fixture = _Fixture();
    Future<BatchSnapshot> read() async {
      fixture.reads++;
      if (fixture.reads == 4) {
        throw PlatformException(code: 'operation_failed', message: '最终读取失败');
      }
      return fixture.snapshot();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: PermissionBatchPage(
          initial: fixture.snapshot(),
          targetLabel: '相机测试',
          read: read,
          write: fixture.write,
          stateLabel: _label,
          errorLabel: _error,
          onResults: (value) => fixture.results = value,
        ),
      ),
    );
    await _selectBoth(tester);
    await _apply(tester);
    await tester.pumpAndSettle();
    expect(fixture.writes, ['26:ALLOW_ALWAYS', '3:IGNORE']);
    expect(fixture.results.map((result) => result.outcome), [
      BatchOutcome.provisional,
      BatchOutcome.provisional,
    ]);
    await tester.scrollUntilVisible(
      find.text(_snapshotCaution),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(_snapshotCaution), findsOneWidget);
    expect(find.text(_oldSnapshotClaim), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('batch-result-3')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('已回读，但最终状态未确认'), findsNWidgets(2));
    expect(find.text('已在最终读取中确认'), findsNothing);
    expect(find.text('最终读取失败'), findsNWidgets(2));
  });

  testWidgets('choosing the current state does not issue a write', (
    tester,
  ) async {
    final fixture = _Fixture();
    await tester.pumpWidget(MaterialApp(home: fixture.page()));
    await _select(tester, 26, '拒绝');
    final apply = find.text('应用 1 项修改');
    await tester.scrollUntilVisible(
      apply,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(fixture.writes, isEmpty);
    expect(fixture.results.single.outcome, BatchOutcome.unchanged);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('batch-result-26')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('无需更改，已核对'), findsOneWidget);
  });

  testWidgets('stop during a submitted write never starts the next item', (
    tester,
  ) async {
    final fixture = _Fixture();
    final first = Completer<BatchWriteResult>();
    Future<BatchWriteResult> write(int code, String mode) {
      fixture.writes.add('$code:$mode');
      return first.future;
    }

    await tester.pumpWidget(MaterialApp(home: fixture.page(write: write)));
    await _selectBoth(tester);
    await _apply(tester);
    await tester.ensureVisible(find.text('停止后续修改'));
    await tester.tap(find.text('停止后续修改'));
    await tester.pump();
    expect(find.textContaining('已提交的请求仍可能开始或完成'), findsWidgets);
    first.complete(
      const BatchWriteResult(
        requestedState: 'ALLOW_ALWAYS',
        observedState: 'ALLOW_ALWAYS',
        matched: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(fixture.writes, ['26:ALLOW_ALWAYS']);
    expect(fixture.results.map((result) => result.outcome), [
      BatchOutcome.uncertain,
      BatchOutcome.skipped,
    ]);
    expect(fixture.results.first.submitted, isTrue);
    expect(fixture.results.last.submitted, isFalse);
  });

  testWidgets('background interruption stays latched after resuming', (
    tester,
  ) async {
    final fixture = _Fixture();
    final first = Completer<BatchWriteResult>();
    Future<BatchWriteResult> write(int code, String mode) {
      fixture.writes.add('$code:$mode');
      return first.future;
    }

    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    await tester.pumpWidget(MaterialApp(home: fixture.page(write: write)));
    await _selectBoth(tester);
    await _apply(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    first.complete(
      const BatchWriteResult(
        requestedState: 'ALLOW_ALWAYS',
        observedState: 'ALLOW_ALWAYS',
        matched: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(fixture.writes, ['26:ALLOW_ALWAYS']);
    expect(fixture.results.map((result) => result.outcome), [
      BatchOutcome.uncertain,
      BatchOutcome.skipped,
    ]);
  });

  testWidgets('back while running stops later writes and keeps results open', (
    tester,
  ) async {
    final fixture = _Fixture();
    final first = Completer<BatchWriteResult>();
    Future<BatchWriteResult> write(int code, String mode) {
      fixture.writes.add('$code:$mode');
      return first.future;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => fixture.page(write: write),
                ),
              ),
              child: const Text('打开批量页'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开批量页'));
    await tester.pumpAndSettle();
    await _selectBoth(tester);
    await _apply(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(PermissionBatchPage), findsOneWidget);
    expect(find.textContaining('已提交的请求仍可能开始或完成'), findsWidgets);
    first.complete(
      const BatchWriteResult(
        requestedState: 'ALLOW_ALWAYS',
        observedState: 'ALLOW_ALWAYS',
        matched: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(fixture.writes, ['26:ALLOW_ALWAYS']);
    expect(fixture.results.last.outcome, BatchOutcome.skipped);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PermissionBatchPage), findsNothing);
  });

  testWidgets('unavailable identity and service disable batch choices', (
    tester,
  ) async {
    final fixture = _Fixture();
    await tester.pumpWidget(
      MaterialApp(
        home: fixture.page(initial: fixture.snapshot(serviceError: '服务断开')),
      ),
    );
    expect(find.text('无法确认应用身份或可用操作，请返回详情并刷新。'), findsOneWidget);
    expect(find.byKey(const ValueKey('batch-choice-26')), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(fixture.writes, isEmpty);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('narrow screen and larger text remain usable in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final semantics = tester.ensureSemantics();
      final fixture = _Fixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: fixture.page(),
        ),
      );
      await _selectBoth(tester);
      expect(find.bySemanticsLabel(RegExp('为 VIBRATE 选择状态')), findsOneWidget);
      await _apply(tester);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('batch-result-3')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(fixture.results.map((result) => result.outcome), [
        BatchOutcome.confirmed,
        BatchOutcome.confirmed,
      ]);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
