import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thanox_bridge/main.dart';
import 'package:thanox_bridge/permission_profiles.dart';

const permissions = MethodChannel('im.majo.thanox_bridge/permissions');
const profiles = MethodChannel('im.majo.thanox_bridge/profiles');
const selectedPackage = 'dev.fixture.newapp';
const originalToken = 'selected-installation';

Map<String, Object?> selectedApp({int uid = 10103, int userId = 0}) => {
  'label': '新应用',
  'packageName': selectedPackage,
  'userId': userId,
  'uid': uid,
  'sources': ['Android'],
};

String savedDocument() => jsonEncode({
  'version': 1,
  'profiles': [
    PermissionProfile(
      name: '常用权限',
      targets: const [
        ProfileTarget('dev.fixture.a', 0),
        ProfileTarget('dev.fixture.b', 0),
      ],
      rules: const [
        ProfileRule(
          code: 26,
          name: 'CAMERA',
          permission: 'android.permission.CAMERA',
          runtime: true,
          mode: 'ALLOW_ALWAYS',
        ),
        ProfileRule(
          code: 3,
          name: 'VIBRATE',
          permission: 'android.permission.VIBRATE',
          runtime: false,
          mode: 'IGNORE',
        ),
      ],
    ).toJson(),
  ],
});

Map<String, Object?> appDetails({
  String state = 'DENY',
  String token = originalToken,
}) => {
  ...selectedApp(),
  'identityToken': token,
  'permissions': <Object>[],
  'ops': [
    {
      'code': 26,
      'name': 'CAMERA',
      'permission': 'android.permission.CAMERA',
      'runtime': true,
      'state': state,
      'allowedStates': ['DENY', 'ALLOW_ALWAYS'],
    },
  ],
  'serviceError': null,
  'coverageNote': null,
};

Future<void> openChooser(WidgetTester tester, {double textScale = 1}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: AppDetailsPage(app: InstalledApp.fromMap(selectedApp())),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('应用已保存配置'));
  await tester.tap(find.text('应用已保存配置'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(permissions, null);
    messenger.setMockMethodCallHandler(profiles, null);
  });

  testWidgets('applies only to selected app without changing saved group', (
    tester,
  ) async {
    final document = savedDocument();
    final writes = <Map<Object?, Object?>>[];
    final resolvedPackages = <String>[];
    var saves = 0;
    var cameraState = 'DENY';
    messenger.setMockMethodCallHandler(profiles, (call) async {
      if (call.method == 'load') {
        return {'document': document, 'durabilityUncertain': false};
      }
      if (call.method == 'save') saves++;
      throw MissingPluginException();
    });
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'findApp') {
        resolvedPackages.add(call.arguments['packageName'] as String);
        return selectedApp();
      }
      if (call.method == 'getAppDetails') return appDetails(state: cameraState);
      if (call.method == 'setOpMode') {
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        writes.add(args);
        cameraState = args['mode'] as String;
        return {
          'requestedState': cameraState,
          'observedState': cameraState,
          'matched': true,
        };
      }
      throw MissingPluginException();
    });

    await openChooser(tester, textScale: 1.5);
    expect(find.textContaining('不会更改配置中保存的应用组'), findsOneWidget);
    expect(writes, isEmpty);
    await tester.tap(find.text('常用权限'));
    await tester.pumpAndSettle();
    expect(resolvedPackages, [selectedPackage]);
    expect(find.textContaining('不支持，将跳过'), findsOneWidget);
    expect(find.textContaining('dev.fixture.a'), findsNothing);
    expect(find.textContaining('dev.fixture.b'), findsNothing);
    expect(writes, isEmpty);
    await tester.ensureVisible(find.text('应用配置'));
    await tester.tap(find.text('应用配置'));
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    expect(writes.single['packageName'], selectedPackage);
    expect(writes.single['uid'], 10103);
    expect(writes.single['identityToken'], originalToken);
    expect(writes.single['code'], 26);
    expect(writes.single['mode'], 'ALLOW_ALWAYS');
    expect(saves, 0);
    expect(document, savedDocument());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'leaving the chooser while a lookup is pending does not open preview',
    (tester) async {
      final pending = Completer<Map<String, Object?>>();
      var writes = 0;
      messenger.setMockMethodCallHandler(
        profiles,
        (call) async => {
          'document': savedDocument(),
          'durabilityUncertain': false,
        },
      );
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'findApp') return pending.future;
        if (call.method == 'getAppDetails') return appDetails();
        if (call.method == 'setOpMode') writes++;
        throw MissingPluginException();
      });
      await openChooser(tester);
      await tester.tap(find.text('常用权限'));
      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      pending.complete(selectedApp());
      await tester.pumpAndSettle();
      expect(find.text('预览：常用权限'), findsNothing);
      expect(find.text('应用已保存配置'), findsOneWidget);
      expect(writes, 0);
    },
  );

  testWidgets('replacement after preview is rejected before writing', (
    tester,
  ) async {
    var token = originalToken;
    var writes = 0;
    messenger.setMockMethodCallHandler(
      profiles,
      (call) async => {
        'document': savedDocument(),
        'durabilityUncertain': false,
      },
    );
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'findApp') return selectedApp();
      if (call.method == 'getAppDetails') return appDetails(token: token);
      if (call.method == 'setOpMode') writes++;
      throw MissingPluginException();
    });
    await openChooser(tester);
    await tester.tap(find.text('常用权限'));
    await tester.pumpAndSettle();
    token = 'replacement-installation';
    await tester.ensureVisible(find.text('应用配置'));
    await tester.tap(find.text('应用配置'));
    await tester.pumpAndSettle();
    expect(writes, 0);
    await tester.ensureVisible(find.textContaining('应用身份已变化'));
    expect(find.textContaining('应用身份已变化'), findsWidgets);
  });

  testWidgets('preview with no supported rules cannot submit writes', (
    tester,
  ) async {
    var writes = 0;
    final readOnlyDetails = appDetails();
    final operation = (readOnlyDetails['ops'] as List).single as Map;
    operation['allowedStates'] = <String>[];
    messenger.setMockMethodCallHandler(
      profiles,
      (call) async => {
        'document': savedDocument(),
        'durabilityUncertain': false,
      },
    );
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'findApp') return selectedApp();
      if (call.method == 'getAppDetails') return readOnlyDetails;
      if (call.method == 'setOpMode') writes++;
      throw MissingPluginException();
    });
    await openChooser(tester);
    await tester.tap(find.text('常用权限'));
    await tester.pumpAndSettle();
    expect(find.textContaining('不支持，将跳过'), findsNWidgets(2));
    final apply = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '应用配置'),
    );
    expect(apply.onPressed, isNull);
    expect(writes, 0);
  });

  for (final change in ['identity', 'uid', 'user']) {
    testWidgets('changed $change rejects preview without writing', (
      tester,
    ) async {
      var detailsReads = 0;
      var writes = 0;
      messenger.setMockMethodCallHandler(
        profiles,
        (call) async => {
          'document': savedDocument(),
          'durabilityUncertain': false,
        },
      );
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'findApp') {
          return selectedApp(
            uid: change == 'uid' ? 10104 : (change == 'user' ? 110103 : 10103),
            userId: change == 'user' ? 1 : 0,
          );
        }
        if (call.method == 'getAppDetails') {
          detailsReads++;
          return appDetails(
            token: change == 'identity' && detailsReads > 1
                ? 'replacement-installation'
                : originalToken,
          );
        }
        if (call.method == 'setOpMode') writes++;
        throw MissingPluginException();
      });
      await openChooser(tester);
      await tester.tap(find.text('常用权限'));
      await tester.pumpAndSettle();
      expect(find.textContaining('应用身份已变化'), findsOneWidget);
      expect(find.text('应用配置'), findsNothing);
      expect(writes, 0);
    });
  }

  for (final storage in ['empty', 'corrupt', 'uncertain']) {
    testWidgets('profile chooser handles $storage storage without writing', (
      tester,
    ) async {
      var writes = 0;
      messenger.setMockMethodCallHandler(profiles, (call) async {
        if (call.method != 'load') {
          writes++;
          throw MissingPluginException();
        }
        return {
          'document': storage == 'empty'
              ? null
              : (storage == 'corrupt' ? '{broken' : savedDocument()),
          'durabilityUncertain': storage == 'uncertain',
        };
      });
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'getAppDetails') return appDetails();
        if (call.method == 'setOpMode') writes++;
        throw MissingPluginException();
      });
      await openChooser(tester);
      if (storage == 'empty') {
        expect(find.textContaining('尚无配置'), findsOneWidget);
      } else if (storage == 'corrupt') {
        expect(find.textContaining('配置读取失败'), findsOneWidget);
        expect(find.text('重新读取'), findsOneWidget);
      } else {
        expect(find.textContaining('持久化状态未确认'), findsOneWidget);
      }
      expect(writes, 0);
    });
  }
}
