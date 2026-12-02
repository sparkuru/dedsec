import 'dart:convert';

import 'package:flutter/services.dart';

import 'permission_batch.dart';

const _profileChannel = MethodChannel('im.majo.thanox_bridge/profiles');
const _maxDocumentBytes = 262144;
const _maxEntries = 200;

class ProfileTarget {
  const ProfileTarget(this.packageName, this.userId);

  final String packageName;
  final int userId;

  Map<String, Object?> toJson() => {'package': packageName, 'user': userId};

  static ProfileTarget fromJson(Object? value) {
    final map = _object(value);
    final packageName = _text(map['package'], 255);
    final user = map['user'];
    if (!RegExp(
          r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
        ).hasMatch(packageName) ||
        user is! int ||
        user < 0) {
      throw const FormatException('Invalid profile target');
    }
    return ProfileTarget(packageName, user);
  }
}

class ProfileRule {
  const ProfileRule({
    required this.code,
    required this.name,
    required this.permission,
    required this.runtime,
    required this.mode,
  });

  final int code;
  final String name;
  final String? permission;
  final bool runtime;
  final String mode;

  bool matches(BatchOperation operation) =>
      code == operation.code &&
      name == operation.name &&
      permission == operation.permission &&
      runtime == operation.runtime;

  Map<String, Object?> toJson() => {
    'code': code,
    'name': name,
    'permission': permission,
    'runtime': runtime,
    'mode': mode,
  };

  static ProfileRule fromJson(Object? value) {
    final map = _object(value);
    final code = map['code'];
    final permission = map['permission'];
    final runtime = map['runtime'];
    if (code is! int ||
        code < 0 ||
        code > 10000 ||
        runtime is! bool ||
        (permission != null && permission is! String)) {
      throw const FormatException('Invalid profile rule');
    }
    return ProfileRule(
      code: code,
      name: _text(map['name'], 255),
      permission: permission == null ? null : _text(permission, 255),
      runtime: runtime,
      mode: _text(map['mode'], 100),
    );
  }
}

class PermissionProfile {
  PermissionProfile({
    required this.name,
    required List<ProfileTarget> targets,
    required List<ProfileRule> rules,
  }) : targets = List.unmodifiable(targets),
       rules = List.unmodifiable(rules);

  final String name;
  final List<ProfileTarget> targets;
  final List<ProfileRule> rules;

  Map<String, Object?> toJson() => {
    'name': name,
    'targets': targets.map((item) => item.toJson()).toList(),
    'rules': rules.map((item) => item.toJson()).toList(),
  };

  static PermissionProfile fromJson(Object? value) {
    final map = _object(value);
    final targets = _list(map['targets']).map(ProfileTarget.fromJson).toList();
    final rules = _list(map['rules']).map(ProfileRule.fromJson).toList();
    if (targets.isEmpty ||
        rules.isEmpty ||
        targets.map((t) => '${t.userId}:${t.packageName}').toSet().length !=
            targets.length ||
        rules.map((r) => r.code).toSet().length != rules.length) {
      throw const FormatException('Duplicate or empty profile selections');
    }
    return PermissionProfile(
      name: _text(map['name'], 100),
      targets: targets,
      rules: rules,
    );
  }
}

Map<Object?, Object?> _object(Object? value) {
  if (value is! Map) throw const FormatException('Expected object');
  return Map<Object?, Object?>.from(value);
}

List<Object?> _list(Object? value) {
  if (value is! List || value.length > _maxEntries) {
    throw const FormatException('Invalid list');
  }
  return List<Object?>.from(value);
}

String _text(Object? value, int maximum) {
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > maximum ||
      value != value.trim()) {
    throw const FormatException('Invalid text');
  }
  return value;
}

class ProfileStoreState {
  ProfileStoreState(List<PermissionProfile> profiles, this.durabilityUncertain)
    : profiles = List.unmodifiable(profiles);

  final List<PermissionProfile> profiles;
  final bool durabilityUncertain;
}

class ProfileStore {
  ProfileStore({MethodChannel channel = _profileChannel}) : _channel = channel;
  final MethodChannel _channel;

  Future<List<PermissionProfile>> load() async => (await loadState()).profiles;

  Future<ProfileStoreState> loadState() async {
    final result = _object(await _channel.invokeMethod<Object?>('load'));
    if (!result.containsKey('document') ||
        !result.containsKey('durabilityUncertain')) {
      throw const FormatException('Invalid profile storage response');
    }
    final raw = result['document'];
    final uncertain = result['durabilityUncertain'];
    if (uncertain is! bool) {
      throw const FormatException('Invalid profile storage response');
    }
    if (raw == null) return ProfileStoreState([], uncertain);
    if (raw is! String) {
      throw const FormatException('Invalid profile storage response');
    }
    if (utf8.encode(raw).length > _maxDocumentBytes)
      throw const FormatException('Profile data too large');
    final document = _object(jsonDecode(raw));
    if (document['version'] != 1)
      throw const FormatException('Unsupported profile version');
    final profiles = _list(
      document['profiles'],
    ).map(PermissionProfile.fromJson).toList();
    if (profiles.map((profile) => profile.name).toSet().length !=
        profiles.length) {
      throw const FormatException('Duplicate profile names');
    }
    return ProfileStoreState(profiles, uncertain);
  }

  Future<void> save(List<PermissionProfile> profiles) async {
    final document = {
      'version': 1,
      'profiles': profiles.map((item) => item.toJson()).toList(),
    };
    final raw = jsonEncode(document);
    // Validate exactly what will be persisted, including bounds and duplicate names.
    final checked = _object(jsonDecode(raw));
    final decoded = _list(
      checked['profiles'],
    ).map(PermissionProfile.fromJson).toList();
    if (decoded.map((item) => item.name).toSet().length != decoded.length ||
        utf8.encode(raw).length > _maxDocumentBytes) {
      throw const FormatException('Invalid or oversized profile data');
    }
    await _channel.invokeMethod<void>('save', {'data': raw});
  }
}

class ProfileApp {
  const ProfileApp({
    required this.label,
    required this.packageName,
    required this.userId,
    required this.uid,
  });
  final String label;
  final String packageName;
  final int userId;
  final int uid;
}

class ProfilePreviewTarget {
  ProfilePreviewTarget({
    required this.target,
    required this.app,
    required this.snapshot,
    required this.error,
  });
  final ProfileTarget target;
  final ProfileApp? app;
  final BatchSnapshot? snapshot;
  final String? error;

  BatchOperation? operation(ProfileRule rule) {
    final matches =
        snapshot?.operations.where((op) => op.code == rule.code).toList() ?? [];
    if (error != null || matches.length != 1 || !rule.matches(matches.single))
      return null;
    return matches.single;
  }

  bool available(ProfileRule rule) =>
      operation(rule)?.allowedStates.contains(rule.mode) ?? false;
}

class ProfilePreview {
  ProfilePreview(this.profile, List<ProfilePreviewTarget> targets)
    : targets = List.unmodifiable(targets);
  final PermissionProfile profile;
  final List<ProfilePreviewTarget> targets;
}

typedef ResolveProfileApp = Future<ProfileApp?> Function(String packageName);
typedef ReadProfileApp = Future<BatchSnapshot> Function(ProfileApp app);
typedef WriteProfileApp =
    Future<BatchWriteResult> Function(
      ProfileApp app,
      String identity,
      int code,
      String mode,
    );

Future<ProfilePreview> prepareProfilePreview(
  PermissionProfile profile,
  ResolveProfileApp resolve,
  ReadProfileApp read,
) async {
  // Revalidate even objects created in memory before using them for a preview.
  final frozen = PermissionProfile.fromJson(profile.toJson());
  final targets = <ProfilePreviewTarget>[];
  for (final target in frozen.targets) {
    ProfileApp? app;
    BatchSnapshot? snapshot;
    String? error;
    try {
      app = await resolve(target.packageName);
      if (app == null ||
          app.packageName != target.packageName ||
          app.userId != target.userId ||
          app.uid < 0 ||
          app.uid ~/ 100000 != app.userId) {
        error = '应用不存在、不可见或用户不匹配';
      } else {
        snapshot = await read(app);
        final identity = snapshot.target;
        if (identity.packageName != app.packageName ||
            identity.userId != app.userId ||
            identity.uid != app.uid ||
            identity.identityToken == null ||
            identity.identityToken!.trim().isEmpty ||
            snapshot.serviceError != null ||
            snapshot.operations.map((op) => op.code).toSet().length !=
                snapshot.operations.length) {
          error = '应用身份或 Thanox 状态不可核验';
        }
      }
    } catch (_) {
      error = '读取应用失败';
    }
    targets.add(
      ProfilePreviewTarget(
        target: target,
        app: app,
        snapshot: snapshot,
        error: error,
      ),
    );
  }
  return ProfilePreview(frozen, targets);
}

/// The application selected on the detail page no longer matches its snapshot.
class SelectedProfileAppChanged implements Exception {
  const SelectedProfileAppChanged();
}

/// Previews saved rules for one selected app without changing the saved group.
Future<ProfilePreview> prepareSelectedAppProfilePreview(
  PermissionProfile profile,
  BatchTarget selected,
  ResolveProfileApp resolve,
  ReadProfileApp read,
) async {
  final token = selected.identityToken;
  if (selected.packageName.trim().isEmpty ||
      selected.userId < 0 ||
      selected.uid < 0 ||
      selected.uid ~/ 100000 != selected.userId ||
      token == null ||
      token.trim().isEmpty) {
    throw const SelectedProfileAppChanged();
  }
  final singleAppProfile = PermissionProfile(
    name: profile.name,
    targets: [ProfileTarget(selected.packageName, selected.userId)],
    rules: profile.rules,
  );
  final preview = await prepareProfilePreview(singleAppProfile, resolve, (app) {
    if (app.packageName != selected.packageName ||
        app.userId != selected.userId ||
        app.uid != selected.uid) {
      throw const SelectedProfileAppChanged();
    }
    return read(app);
  });
  final target = preview.targets.single;
  final resolved = target.app;
  final current = target.snapshot?.target;
  if ((resolved != null &&
          (resolved.packageName != selected.packageName ||
              resolved.userId != selected.userId ||
              resolved.uid != selected.uid)) ||
      (current != null &&
          (current.packageName != selected.packageName ||
              current.userId != selected.userId ||
              current.uid != selected.uid ||
              current.identityToken != token))) {
    throw const SelectedProfileAppChanged();
  }
  return preview;
}

class ProfileItemResult {
  const ProfileItemResult({
    required this.target,
    required this.rule,
    required this.outcome,
    required this.submitted,
    this.observedState,
    this.reason,
  });
  final ProfileTarget target;
  final ProfileRule rule;
  final BatchOutcome outcome;
  final bool submitted;
  final String? observedState;
  final String? reason;
}

String? _reasonLabel(BatchReason? reason) => switch (reason) {
  BatchReason.interrupted => '操作已中断',
  BatchReason.targetChanged => '应用身份已变化',
  BatchReason.serviceUnavailable => 'Thanox 服务不可用',
  BatchReason.operationChanged => '操作信息或可用状态已变化',
  BatchReason.stateChanged => '读取状态与请求不一致',
  BatchReason.readFailed => '读取失败，请核对当前状态',
  BatchReason.writeFailed => '写入未确认，请核对当前状态',
  BatchReason.invalidResponse => '响应无效，请核对当前状态',
  BatchReason.finalReadFailed => '最终读取失败，请核对当前状态',
  null => null,
};

class ProfileBatchRunner {
  ProfileBatchRunner({
    required this.preview,
    required this.read,
    required this.write,
    required this.canContinue,
    required this.onProgress,
  });
  final ProfilePreview preview;
  final ReadProfileApp read;
  final WriteProfileApp write;
  final bool Function() canContinue;
  final void Function(List<ProfileItemResult>) onProgress;
  bool _running = false;
  bool _interrupted = false;

  bool _mayContinue() {
    if (_interrupted) return false;
    try {
      if (!canContinue()) _interrupted = true;
    } catch (_) {
      _interrupted = true;
    }
    return !_interrupted;
  }

  Future<List<ProfileItemResult>> run() async {
    if (_running) throw StateError('A profile batch is already running');
    _running = true;
    try {
      return await _run();
    } finally {
      _running = false;
    }
  }

  Future<List<ProfileItemResult>> _run() async {
    final rules = preview.profile.rules;
    final result = <ProfileItemResult>[
      for (final item in preview.targets)
        for (final rule in rules)
          ProfileItemResult(
            target: item.target,
            rule: rule,
            outcome: item.available(rule)
                ? BatchOutcome.pending
                : BatchOutcome.skipped,
            submitted: false,
            observedState: item.operation(rule)?.state,
            reason: item.available(rule) ? null : item.error ?? '操作或状态不支持',
          ),
    ];
    void publish() => onProgress(List.unmodifiable(result));
    void skipRemaining(String reason) {
      for (var i = 0; i < result.length; i++) {
        final old = result[i];
        if (old.outcome == BatchOutcome.pending) {
          result[i] = ProfileItemResult(
            target: old.target,
            rule: old.rule,
            outcome: BatchOutcome.skipped,
            submitted: false,
            observedState: old.observedState,
            reason: reason,
          );
        }
      }
      publish();
    }

    publish();
    for (
      var targetIndex = 0;
      targetIndex < preview.targets.length;
      targetIndex++
    ) {
      if (!_mayContinue()) {
        skipRemaining('操作已中断');
        return List.unmodifiable(result);
      }
      final target = preview.targets[targetIndex];
      final applicable = <int>[
        for (var j = 0; j < rules.length; j++)
          if (target.available(rules[j])) j,
      ];
      if (applicable.isEmpty) continue;
      final app = target.app!;
      final snapshot = target.snapshot!;
      void progress(List<BatchItemResult> values) {
        for (var j = 0; j < values.length; j++) {
          final index = targetIndex * rules.length + applicable[j];
          final item = values[j];
          result[index] = ProfileItemResult(
            target: target.target,
            rule: rules[applicable[j]],
            outcome: item.outcome,
            submitted: item.submitted,
            observedState: item.observedState,
            reason: _reasonLabel(item.reason),
          );
        }
        publish();
      }

      final batch = PermissionBatchRunner(
        initial: snapshot,
        read: () => read(app),
        write: (code, mode) =>
            write(app, snapshot.target.identityToken!, code, mode),
        canContinue: _mayContinue,
        onProgress: progress,
      );
      try {
        final values = await batch.run([
          for (final index in applicable)
            BatchChoice(code: rules[index].code, mode: rules[index].mode),
        ]);
        if (!_mayContinue() ||
            values.any(
              (v) =>
                  v.outcome != BatchOutcome.confirmed &&
                  v.outcome != BatchOutcome.unchanged,
            )) {
          skipRemaining('前一应用未确认，已停止提交');
          return List.unmodifiable(result);
        }
      } catch (_) {
        for (final index in applicable) {
          final position = targetIndex * rules.length + index;
          final old = result[position];
          if (old.outcome == BatchOutcome.inFlight) {
            result[position] = ProfileItemResult(
              target: old.target,
              rule: old.rule,
              outcome: BatchOutcome.uncertain,
              submitted: old.submitted,
              observedState: old.observedState,
              reason: '操作结果不确定',
            );
          }
        }
        skipRemaining('执行失败，已停止提交');
        return List.unmodifiable(result);
      }
    }
    return List.unmodifiable(result);
  }
}
