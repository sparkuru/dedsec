import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thanox_bridge/permission_batch.dart';
import 'package:thanox_bridge/permission_profiles.dart';
import 'package:thanox_bridge/permission_profiles_page.dart';

const camera = 26;
const vibration = 3;
const foreground = 'ALLOW_FOREGROUND_ONLY';
const deny = 'DENY';
const allow = 'ALLOW_ALWAYS';
const ignore = 'IGNORE';
const a = ProfileApp(
  label: 'A',
  packageName: 'dev.fixture.a',
  userId: 0,
  uid: 10101,
);
const b = ProfileApp(
  label: 'B',
  packageName: 'dev.fixture.b',
  userId: 0,
  uid: 10102,
);
const cameraRule = ProfileRule(
  code: camera,
  name: 'CAMERA',
  permission: 'android.permission.CAMERA',
  runtime: true,
  mode: foreground,
);
const vibrationRule = ProfileRule(
  code: vibration,
  name: 'VIBRATE',
  permission: 'android.permission.VIBRATE',
  runtime: false,
  mode: ignore,
);

PermissionProfile profile({
  List<ProfileRule> rules = const [cameraRule, vibrationRule],
}) => PermissionProfile(
  name: 'Example',
  targets: const [
    ProfileTarget('dev.fixture.a', 0),
    ProfileTarget('dev.fixture.b', 0),
  ],
  rules: rules,
);

class Fixture {
  final states = <String, Map<int, String>>{
    a.packageName: {camera: deny, vibration: allow},
    b.packageName: {camera: deny},
  };
  final writes = <String>[];
  bool stale = false;

  Future<ProfileApp?> resolve(String name) async => switch (name) {
    'dev.fixture.a' => a,
    'dev.fixture.b' => b,
    _ => null,
  };

  Future<BatchSnapshot> read(ProfileApp app) async => BatchSnapshot(
    target: BatchTarget(
      packageName: app.packageName,
      userId: app.userId,
      uid: app.uid,
      identityToken: stale && app == a ? 'changed' : 'install-${app.uid}',
    ),
    serviceError: null,
    operations: [
      for (final entry in states[app.packageName]!.entries)
        BatchOperation(
          code: entry.key,
          name: entry.key == camera ? 'CAMERA' : 'VIBRATE',
          permission: entry.key == camera
              ? 'android.permission.CAMERA'
              : 'android.permission.VIBRATE',
          runtime: entry.key == camera,
          state: entry.value,
          allowedStates: entry.key == camera
              ? [deny, foreground]
              : [allow, ignore],
        ),
    ],
  );

  Future<BatchWriteResult> write(
    ProfileApp app,
    String identity,
    int code,
    String mode,
  ) async {
    writes.add('${app.packageName}:$code:$mode:$identity');
    states[app.packageName]![code] = mode;
    return BatchWriteResult(
      requestedState: mode,
      observedState: mode,
      matched: true,
    );
  }

  Future<ProfilePreview> preview([PermissionProfile? value]) =>
      prepareProfilePreview(value ?? profile(), resolve, read);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'profiles persist and corrupted documents are rejected without being saved',
    () async {
      const channel = MethodChannel('test/profiles');
      String? document;
      var saves = 0;
      var invalidStatus = false;
      var omitDocument = false;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'load') {
          return {
            if (!omitDocument) 'document': document,
            'durabilityUncertain': invalidStatus ? null : false,
          };
        }
        if (call.method == 'save') {
          saves++;
          document = call.arguments['data'] as String;
          return null;
        }
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final store = ProfileStore(channel: channel);
      expect(await store.load(), isEmpty);
      await store.save([profile()]);
      final restored = (await store.load()).single;
      expect(restored.targets.map((t) => t.packageName), [
        a.packageName,
        b.packageName,
      ]);
      expect(restored.rules.map((r) => r.mode), [foreground, ignore]);
      document = '{"version":2,"profiles":[]}';
      await expectLater(store.load(), throwsFormatException);
      document = '{"version":1,"profiles":[{}]}';
      await expectLater(store.load(), throwsFormatException);
      document = null;
      invalidStatus = true;
      await expectLater(store.load(), throwsFormatException);
      invalidStatus = false;
      omitDocument = true;
      await expectLater(store.load(), throwsFormatException);
      expect(saves, 1);
    },
  );

  test('profile storage rejects duplicate entries without writing', () async {
    const channel = MethodChannel('test/profile-duplicate-validation');
    String? document;
    var writes = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'load') {
        return {'document': document, 'durabilityUncertain': false};
      }
      if (call.method == 'save') {
        writes++;
        document = call.arguments['data'] as String;
        return null;
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = ProfileStore(channel: channel);
    await store.save([profile()]);
    final original = document;

    final invalid = <List<PermissionProfile>>[
      [profile(), profile()],
      [
        PermissionProfile(
          name: 'Repeated target',
          targets: const [
            ProfileTarget('dev.fixture.a', 0),
            ProfileTarget('dev.fixture.a', 0),
          ],
          rules: const [cameraRule],
        ),
      ],
      [
        PermissionProfile(
          name: 'Repeated operation',
          targets: const [ProfileTarget('dev.fixture.a', 0)],
          rules: const [
            cameraRule,
            ProfileRule(
              code: camera,
              name: 'CAMERA',
              permission: 'android.permission.CAMERA',
              runtime: true,
              mode: deny,
            ),
          ],
        ),
      ],
    ];
    for (final profiles in invalid) {
      await expectLater(store.save(profiles), throwsFormatException);
      expect(writes, 1);
      expect(document, original);
    }

    for (final profiles in invalid) {
      document = jsonEncode({
        'version': 1,
        'profiles': profiles.map((item) => item.toJson()).toList(),
      });
      final corrupted = document;
      await expectLater(store.load(), throwsFormatException);
      expect(document, corrupted);
      expect(writes, 1);
    }
  });

  test(
    'profile storage enforces list and UTF-8 byte limits before writing',
    () async {
      const channel = MethodChannel('test/profile-bounds-validation');
      String? document;
      var writes = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'load') {
          return {'document': document, 'durabilityUncertain': false};
        }
        if (call.method == 'save') {
          writes++;
          document = call.arguments['data'] as String;
          return null;
        }
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final store = ProfileStore(channel: channel);
      final targets = [
        for (var index = 0; index < 201; index++)
          ProfileTarget('dev.fixture.target$index', 0),
      ];
      final rules = [
        for (var index = 0; index < 201; index++)
          ProfileRule(
            code: index,
            name: 'OP_$index',
            permission: null,
            runtime: false,
            mode: deny,
          ),
      ];
      PermissionProfile withSelections(int targetCount, int ruleCount) =>
          PermissionProfile(
            name: 'Bounds',
            targets: targets.take(targetCount).toList(),
            rules: rules.take(ruleCount).toList(),
          );
      List<PermissionProfile> groups(int count) => [
        for (var index = 0; index < count; index++)
          PermissionProfile(
            name: 'Group $index',
            targets: const [ProfileTarget('dev.fixture.a', 0)],
            rules: const [cameraRule],
          ),
      ];

      await store.save([withSelections(200, 200)]);
      await store.save(groups(200));
      expect(writes, 2);
      final original = document;
      for (final profiles in [
        [withSelections(201, 1)],
        [withSelections(1, 201)],
        groups(201),
      ]) {
        await expectLater(store.save(profiles), throwsFormatException);
        expect(writes, 2);
        expect(document, original);
      }

      final oversized = [
        for (var index = 0; index < 40; index++)
          PermissionProfile(
            name: 'Large $index',
            targets: targets.take(200).toList(),
            rules: const [cameraRule],
          ),
      ];
      final encoded = jsonEncode({
        'version': 1,
        'profiles': oversized.map((item) => item.toJson()).toList(),
      });
      expect(utf8.encode(encoded).length, greaterThan(262144));
      await expectLater(store.save(oversized), throwsFormatException);
      expect(writes, 2);
      expect(document, original);

      document = jsonEncode({
        'version': 1,
        'profiles': [],
        'note': List.filled(87382, '界').join(),
      });
      expect(document!.length, lessThan(262144));
      expect(utf8.encode(document!).length, greaterThan(262144));
      final oversizedDocument = document;
      await expectLater(store.load(), throwsFormatException);
      expect(document, oversizedDocument);
      expect(writes, 2);
    },
  );

  test(
    'mixed profile previews unsupported operations and applies available choices sequentially',
    () async {
      final fixture = Fixture();
      final preview = await fixture.preview();
      expect(preview.targets[0].available(vibrationRule), isTrue);
      expect(preview.targets[1].available(vibrationRule), isFalse);
      final result = await ProfileBatchRunner(
        preview: preview,
        read: fixture.read,
        write: fixture.write,
        canContinue: () => true,
        onProgress: (_) {},
      ).run();
      expect(fixture.writes, [
        '${a.packageName}:$camera:$foreground:install-${a.uid}',
        '${a.packageName}:$vibration:$ignore:install-${a.uid}',
        '${b.packageName}:$camera:$foreground:install-${b.uid}',
      ]);
      expect(result.map((r) => r.outcome), [
        BatchOutcome.confirmed,
        BatchOutcome.confirmed,
        BatchOutcome.confirmed,
        BatchOutcome.skipped,
      ]);
      expect(result.last.submitted, isFalse);
    },
  );

  test(
    'a preview read failure is visible and does not block other targets',
    () async {
      final fixture = Fixture();
      final preview = await prepareProfilePreview(profile(), fixture.resolve, (
        app,
      ) async {
        if (app.packageName == a.packageName) throw StateError('read failed');
        return fixture.read(app);
      });
      expect(preview.targets.first.error, '读取应用失败');
      final result = await ProfileBatchRunner(
        preview: preview,
        read: fixture.read,
        write: fixture.write,
        canContinue: () => true,
        onProgress: (_) {},
      ).run();
      expect(result.map((item) => item.outcome), [
        BatchOutcome.skipped,
        BatchOutcome.skipped,
        BatchOutcome.confirmed,
        BatchOutcome.skipped,
      ]);
      expect(fixture.writes, [
        '${b.packageName}:$camera:$foreground:install-${b.uid}',
      ]);
    },
  );

  test('deny-only profile leaves already denied targets unchanged', () async {
    final fixture = Fixture();
    const rule = ProfileRule(
      code: camera,
      name: 'CAMERA',
      permission: 'android.permission.CAMERA',
      runtime: true,
      mode: deny,
    );
    final preview = await fixture.preview(profile(rules: const [rule]));
    final result = await ProfileBatchRunner(
      preview: preview,
      read: fixture.read,
      write: fixture.write,
      canContinue: () => true,
      onProgress: (_) {},
    ).run();
    expect(result.map((r) => r.outcome), [
      BatchOutcome.unchanged,
      BatchOutcome.unchanged,
    ]);
    expect(fixture.writes, isEmpty);
  });

  test(
    'changed installation stops all later applications before a write',
    () async {
      final fixture = Fixture();
      final preview = await fixture.preview();
      fixture.stale = true;
      final result = await ProfileBatchRunner(
        preview: preview,
        read: fixture.read,
        write: fixture.write,
        canContinue: () => true,
        onProgress: (_) {},
      ).run();
      expect(fixture.writes, isEmpty);
      expect(result.every((r) => r.outcome == BatchOutcome.skipped), isTrue);
    },
  );

  test('uncertain write stops the other operation and target', () async {
    final fixture = Fixture();
    final preview = await fixture.preview();
    var submitted = 0;
    final result = await ProfileBatchRunner(
      preview: preview,
      read: fixture.read,
      write: (app, identity, code, mode) async {
        submitted++;
        throw TimeoutException('pending');
      },
      canContinue: () => true,
      onProgress: (_) {},
    ).run();
    expect(submitted, 1);
    expect(result.first.outcome, BatchOutcome.uncertain);
    expect(result.first.reason, '写入未确认，请核对当前状态');
    expect(
      result.skip(1).every((r) => r.outcome == BatchOutcome.skipped),
      isTrue,
    );
  });

  test(
    'a mismatch after one write preserves partial results and stops later targets',
    () async {
      final fixture = Fixture();
      final preview = await fixture.preview();
      final result = await ProfileBatchRunner(
        preview: preview,
        read: fixture.read,
        write: (app, identity, code, mode) async {
          if (code == vibration) {
            fixture.writes.add('vibration-mismatch');
            return BatchWriteResult(
              requestedState: mode,
              observedState: allow,
              matched: false,
            );
          }
          return fixture.write(app, identity, code, mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      ).run();
      expect(fixture.writes.length, 2);
      expect(result[0].outcome, BatchOutcome.provisional);
      expect(result[1].outcome, BatchOutcome.mismatch);
      expect(result[2].outcome, BatchOutcome.skipped);
      expect(result[2].submitted, isFalse);
    },
  );

  test(
    'interruption during a write and duplicate submission never start later writes',
    () async {
      final fixture = Fixture();
      final preview = await fixture.preview();
      final pending = Completer<BatchWriteResult>();
      var keepGoing = true;
      var submitted = 0;
      final runner = ProfileBatchRunner(
        preview: preview,
        read: fixture.read,
        write: (app, identity, code, mode) {
          submitted++;
          return pending.future;
        },
        canContinue: () => keepGoing,
        onProgress: (_) {},
      );
      final first = runner.run();
      await Future<void>.delayed(Duration.zero);
      await expectLater(runner.run(), throwsStateError);
      keepGoing = false;
      pending.complete(
        const BatchWriteResult(
          requestedState: foreground,
          observedState: foreground,
          matched: true,
        ),
      );
      final result = await first;
      expect(submitted, 1);
      expect(result.first.outcome, BatchOutcome.uncertain);
      expect(
        result.skip(1).every((r) => r.outcome == BatchOutcome.skipped),
        isTrue,
      );
    },
  );

  testWidgets(
    'exact package selection survives save and previews an unsupported rule',
    (tester) async {
      const channel = MethodChannel('test/profile-ui');
      String? document;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'load') {
          return {'document': document, 'durabilityUncertain': false};
        }
        if (call.method == 'save') {
          document = call.arguments['data'] as String;
          return null;
        }
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final fixture = Fixture();
      await tester.pumpWidget(
        MaterialApp(
          home: PermissionProfilesPage(
            store: ProfileStore(channel: channel),
            listApps: () async => [],
            resolve: fixture.resolve,
            read: fixture.read,
            write: fixture.write,
            stateLabel: (state) => state,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('创建配置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '配置名称'), 'Demo');
      for (final app in [a, b]) {
        await tester.enterText(
          find.byKey(const Key('profile-package')),
          app.packageName,
        );
        await tester.tap(find.text('按完整包名添加'));
        await tester.pumpAndSettle();
      }
      expect(find.text('已选择 2 个应用'), findsOneWidget);
      await tester.ensureVisible(find.text('读取可选操作'));
      await tester.tap(find.text('读取可选操作'));
      await tester.pumpAndSettle();
      for (final selection in [(camera, foreground), (vibration, ignore)]) {
        final dropdown = find.byKey(ValueKey('profile-rule-${selection.$1}'));
        await tester.ensureVisible(dropdown);
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text(selection.$2).last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('保存配置'));
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();
      expect(document, isNotNull);
      expect(fixture.writes, isEmpty);
      await tester.tap(find.text('预览并应用'));
      await tester.pumpAndSettle();
      expect(find.textContaining('不支持，将跳过'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('应用配置'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('应用配置'));
      await tester.pumpAndSettle();
      expect(fixture.writes.length, 3);
      final skipped = find.byKey(
        ValueKey('profile-result-${b.packageName}-$vibration'),
      );
      await tester.scrollUntilVisible(
        skipped,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(skipped, findsOneWidget);
    },
  );

  testWidgets(
    'backgrounding while a write is pending prevents later submissions',
    (tester) async {
      final fixture = Fixture();
      final preview = await fixture.preview();
      final pending = Completer<BatchWriteResult>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ProfilePreviewPage(
            preview: preview,
            read: fixture.read,
            write: (app, identity, code, mode) {
              calls++;
              return pending.future;
            },
            stateLabel: (state) => state,
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('应用配置'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('应用配置'));
      await tester.pump();
      expect(calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      pending.complete(
        const BatchWriteResult(
          requestedState: foreground,
          observedState: foreground,
          matched: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('profile-result-${a.packageName}-$camera')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('结果未确认'), findsWidgets);
    },
  );

  testWidgets(
    'an uncertain save blocks actions until the saved state is reloaded',
    (tester) async {
      const channel = MethodChannel('test/profile-uncertain-save');
      String? document;
      var saves = 0;
      var failSaveAfterWriting = false;
      var corruptLoad = false;
      var durabilityUncertain = false;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'load') {
          return {
            'document': corruptLoad ? '{invalid' : document,
            'durabilityUncertain': durabilityUncertain,
          };
        }
        if (call.method == 'save') {
          saves++;
          document = call.arguments['data'] as String;
          durabilityUncertain = true;
          if (failSaveAfterWriting) {
            throw PlatformException(code: 'profile_storage');
          }
          durabilityUncertain = false;
          return null;
        }
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final store = ProfileStore(channel: channel);
      await store.save([profile()]);
      final fixture = Fixture();
      Widget page() => MaterialApp(
        home: PermissionProfilesPage(
          store: store,
          listApps: () async => [],
          resolve: fixture.resolve,
          read: fixture.read,
          write: fixture.write,
          stateLabel: (state) => state,
        ),
      );
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '配置名称'), 'Changed');
      failSaveAfterWriting = true;
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('保存配置'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();

      expect(find.textContaining('存储状态未确认'), findsOneWidget);
      expect((await store.load()).single.name, 'Changed');
      expect(find.text('Example'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '预览并应用'))
            .onPressed,
        isNull,
      );
      for (final label in ['编辑', '删除']) {
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, label))
              .onPressed,
          isNull,
        );
      }
      expect(
        tester
            .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '创建配置'))
            .onPressed,
        isNull,
      );

      corruptLoad = true;
      await tester.tap(find.text('重新读取'));
      await tester.pumpAndSettle();
      expect(find.textContaining('配置读取失败'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '编辑'))
            .onPressed,
        isNull,
      );
      expect(saves, 2);

      corruptLoad = false;
      await tester.tap(find.text('重新读取'));
      await tester.pumpAndSettle();
      expect(find.text('Changed'), findsOneWidget);
      expect(find.text('Example'), findsNothing);
      expect(find.textContaining('当前读取可能来自进程缓存'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '编辑'))
            .onPressed,
        isNotNull,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('Changed'), findsOneWidget);
      expect(find.textContaining('当前读取可能来自进程缓存'), findsOneWidget);
      failSaveAfterWriting = false;
      await tester.tap(find.text('重试保存当前配置'));
      await tester.pumpAndSettle();
      expect(find.textContaining('当前读取可能来自进程缓存'), findsNothing);
      expect((await store.loadState()).durabilityUncertain, isFalse);
      expect(saves, 3);
      expect(fixture.writes, isEmpty);
    },
  );

  testWidgets(
    'editing an operation with changed metadata requires an explicit choice',
    (tester) async {
      const channel = MethodChannel('test/profile-conflict');
      String? document;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'load') {
          return {'document': document, 'durabilityUncertain': false};
        }
        if (call.method == 'save') {
          document = call.arguments['data'] as String;
          return null;
        }
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final store = ProfileStore(channel: channel);
      const oldRule = ProfileRule(
        code: camera,
        name: 'OLD_CAMERA',
        permission: 'android.permission.CAMERA',
        runtime: true,
        mode: foreground,
      );
      await store.save([
        profile(rules: const [oldRule]),
      ]);
      final fixture = Fixture();
      await tester.pumpWidget(
        MaterialApp(
          home: PermissionProfilesPage(
            store: store,
            listApps: () async => [],
            resolve: fixture.resolve,
            read: fixture.read,
            write: fixture.write,
            stateLabel: (state) => state,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('读取可选操作'));
      await tester.tap(find.text('读取可选操作'));
      await tester.pumpAndSettle();
      final remove = find.text('移除冲突的旧规则');
      await tester.scrollUntilVisible(
        remove,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('已保存：OLD_CAMERA'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, '保存配置');
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect((await store.load()).single.rules.single.name, 'OLD_CAMERA');
      await tester.scrollUntilVisible(
        remove,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(remove);
      await tester.pumpAndSettle();
      final dropdown = find.byKey(const ValueKey('profile-rule-26'));
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text(foreground).last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final saved = (await store.load()).single.rules.single;
      expect(saved.name, 'CAMERA');
      expect(saved.mode, foreground);
      expect(fixture.writes, isEmpty);
    },
  );
}
