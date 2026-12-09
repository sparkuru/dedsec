part of 'api.dart';

class SshIdentity {
  const SshIdentity({
    required this.id,
    required this.label,
    required this.path,
    required this.algorithm,
    required this.fingerprint,
    this.encrypted = false,
    this.hasSavedPassphrase = false,
  });
  factory SshIdentity.parse(Object? raw) {
    final value = _map(raw);
    _keys(
      value,
      {'id', 'label', 'path', 'algorithm', 'fingerprint'},
      {'encrypted', 'hasSavedPassphrase'},
    );
    final encrypted = _sshOptionalBoolean(value, 'encrypted');
    final saved = _sshOptionalBoolean(value, 'hasSavedPassphrase');
    if (saved && !encrypted) throw _invalid();
    return SshIdentity(
      id: _identifier(value['id']),
      label: _sshPublicText(value['label'], 512),
      path: _sshManagedPath(value['path']),
      algorithm: _sshAlgorithm(value['algorithm']),
      fingerprint: _sshFingerprint(value['fingerprint']),
      encrypted: encrypted,
      hasSavedPassphrase: saved,
    );
  }
  final String id, label, path, algorithm, fingerprint;
  final bool encrypted, hasSavedPassphrase;
}

class SshConfigJump {
  const SshConfigJump({
    required this.host,
    required this.port,
    required this.username,
  });
  factory SshConfigJump.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {'host', 'port', 'username'});
    final host = _sshPublicText(value['host'], 253);
    final username = _sshPublicText(value['username'], 255);
    if (sshHostError(host) != null || sshUsernameError(username) != null)
      throw _invalid();
    return SshConfigJump(
      host: host,
      port: _port(value['port']),
      username: username,
    );
  }
  final String host, username;
  final int port;

  bool sameEndpoint(SshConfigJump other) =>
      host == other.host && port == other.port && username == other.username;
}

class SshConfigHost {
  const SshConfigHost({
    required this.alias,
    required this.binding,
    required this.host,
    required this.port,
    required this.username,
    required this.keyIds,
    this.jumps = const [],
    this.identityHints = const [],
    this.forwards = const [],
    this.forwardExposure = '',
    this.exitOnForwardFailure = false,
    this.gatewayPorts = 0,
    this.clearForwardings = false,
    this.error,
    this.missingIdentityPaths = const [],
  });
  factory SshConfigHost.parse(Object? raw) {
    final value = _map(raw);
    _keys(
      value,
      {'alias', 'binding', 'host', 'port', 'username', 'keyIds'},
      {
        'error',
        'missingIdentityPaths',
        'identityHints',
        'jumps',
        'forwards',
        'forwardExposure',
        'exitOnForwardFailure',
        'gatewayPorts',
        'clearForwardings',
      },
    );
    final error = value.containsKey('error')
        ? _sshErrorCode(value['error'])
        : null;
    final host = _sshPublicText(value['host'], 253, empty: error != null);
    final user = _sshPublicText(value['username'], 255, empty: true);
    if ((host.isNotEmpty && sshHostError(host) != null) ||
        (user.isNotEmpty && sshUsernameError(user) != null))
      throw _invalid();
    final keyIds = _sshRows(
      value['keyIds'],
      128,
    ).map(_identifier).toList(growable: false);
    if (keyIds.toSet().length != keyIds.length) throw _invalid();
    final jumps = value.containsKey('jumps')
        ? _sshRows(
            value['jumps'],
            8,
          ).map(SshConfigJump.parse).toList(growable: false)
        : const <SshConfigJump>[];
    if (error != null && jumps.isNotEmpty) throw _invalid();
    final missingIdentityPaths = value.containsKey('missingIdentityPaths')
        ? _sshManagedPaths(value['missingIdentityPaths'])
        : const <String>[];
    if (missingIdentityPaths.isNotEmpty && error != 'SSH_KEY_MISSING')
      throw _invalid();
    final identityHints = value.containsKey('identityHints')
        ? _sshRows(
            value['identityHints'],
            256,
          ).map((hint) => _sshPublicText(hint, 512)).toList(growable: false)
        : const <String>[];
    final forwards = value.containsKey('forwards')
        ? _sshRows(
            value['forwards'],
            32,
          ).map(SshConfigForward.parse).toList(growable: false)
        : const <SshConfigForward>[];
    if (error != null && forwards.isNotEmpty) throw _invalid();
    final exposure = value.containsKey('forwardExposure')
        ? _sshPublicText(value['forwardExposure'], 64, empty: true)
        : '';
    if (exposure.isNotEmpty && !RegExp(r'^[0-9a-f]{64}$').hasMatch(exposure))
      throw _invalid();
    if (exposure.isNotEmpty && forwards.isEmpty) throw _invalid();
    final exitOnFailure = _sshOptionalBoolean(value, 'exitOnForwardFailure');
    final gatewayPorts = value.containsKey('gatewayPorts')
        ? _portOrZero(value['gatewayPorts'])
        : 0;
    if (gatewayPorts > 2) throw _invalid();
    final clearForwardings = _sshOptionalBoolean(value, 'clearForwardings');
    return SshConfigHost(
      alias: _sshAlias(value['alias']),
      binding: _sshBinding(value['binding']),
      host: host,
      port: _port(value['port']),
      username: user,
      keyIds: List.unmodifiable(keyIds),
      jumps: List.unmodifiable(jumps),
      identityHints: List.unmodifiable(identityHints),
      forwards: List.unmodifiable(forwards),
      forwardExposure: exposure,
      exitOnForwardFailure: exitOnFailure,
      gatewayPorts: gatewayPorts,
      clearForwardings: clearForwardings,
      error: error,
      missingIdentityPaths: missingIdentityPaths,
    );
  }
  final String alias, binding, host, username;
  final int port;
  final List<String> keyIds;
  final List<SshConfigJump> jumps;
  final List<String> identityHints;
  final List<SshConfigForward> forwards;
  final String forwardExposure;
  final bool exitOnForwardFailure;
  final int gatewayPorts;
  final bool clearForwardings;
  final List<String> missingIdentityPaths;
  final String? error;
}

/// One evaluated forward declaration; metadata only until the connection starts.
class SshConfigForward {
  const SshConfigForward({
    required this.type,
    required this.bindHost,
    required this.bindPort,
    required this.bindHostExplicit,
    required this.connectHost,
    required this.connectPort,
    required this.exposure,
    required this.serverDecided,
    required this.requiresConfirmation,
  });
  factory SshConfigForward.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {
      'type',
      'bindHost',
      'bindPort',
      'bindHostExplicit',
      'connectHost',
      'connectPort',
      'exposure',
      'serverDecided',
      'requiresConfirmation',
    });
    final type = value['type'];
    if (type != 'local' && type != 'dynamic' && type != 'remote')
      throw _invalid();
    final bindHost = _sshPublicText(value['bindHost'], 255);
    final bindPort = _portOrZero(value['bindPort']);
    final connectHost = _sshPublicText(value['connectHost'], 255, empty: true);
    final connectPort = _portOrZero(value['connectPort']);
    if (type == 'remote' ? bindPort < 0 : bindPort < 1) throw _invalid();
    if (type == 'dynamic' ? connectPort != 0 : connectPort < 1) throw _invalid();
    if (type == 'dynamic' && connectHost.isNotEmpty) throw _invalid();
    final explicit = _sshOptionalBoolean(value, 'bindHostExplicit');
    if (!explicit && bindHost != '127.0.0.1' && bindHost != 'localhost')
      throw _invalid();
    final exposure = value['exposure'];
    if (exposure != 'loopback' &&
        exposure != 'wildcard' &&
        exposure != 'external' &&
        exposure != 'remote')
      throw _invalid();
    final serverDecided = _sshOptionalBoolean(value, 'serverDecided');
    final requiresConfirmation = _sshOptionalBoolean(value, 'requiresConfirmation');
    if (serverDecided != (type == 'remote')) throw _invalid();
    if (requiresConfirmation != (exposure != 'loopback')) throw _invalid();
    return SshConfigForward(
      type: type as String,
      bindHost: bindHost,
      bindPort: bindPort,
      bindHostExplicit: explicit,
      connectHost: connectHost,
      connectPort: connectPort,
      exposure: exposure as String,
      serverDecided: serverDecided,
      requiresConfirmation: requiresConfirmation,
    );
  }
  final String type, bindHost, connectHost, exposure;
  final int bindPort, connectPort;
  final bool bindHostExplicit, serverDecided, requiresConfirmation;
  String get direction => switch (type) {
    'local' => '本地',
    'dynamic' => '动态代理',
    _ => '远端',
  };

  String get endpoint => type == 'dynamic'
      ? '$bindHost:$bindPort'
      : '$bindHost:$bindPort → $connectHost:$connectPort';

  String get exposureText => switch (exposure) {
    'loopback' => '仅本机',
    'wildcard' => '所有网络接口',
    'external' => '指定外部地址',
    _ => '由服务器决定',
  };
}

enum SshJumpAuth { saved, password, privateKey, keyboardInteractive }

/// Strict per-hop credential choice for one jump host, excluding the target.
class SshJumpCredential {
  const SshJumpCredential.saved()
    : auth = SshJumpAuth.saved,
      password = '',
      keyId = null,
      passphrase = '',
      useSavedPassphrase = false,
      save = false;
  const SshJumpCredential.password(this.password, {this.save = false})
    : auth = SshJumpAuth.password,
      keyId = null,
      passphrase = '',
      useSavedPassphrase = false;
  const SshJumpCredential.privateKey({
    required String this.keyId,
    this.passphrase = '',
    this.useSavedPassphrase = false,
    this.save = false,
  }) : auth = SshJumpAuth.privateKey,
       password = '';
  const SshJumpCredential.keyboardInteractive()
    : auth = SshJumpAuth.keyboardInteractive,
      password = '',
      keyId = null,
      passphrase = '',
      useSavedPassphrase = false,
      save = false;

  final SshJumpAuth auth;
  final String password;
  final String? keyId;
  final String passphrase;
  final bool useSavedPassphrase;
  final bool save;

  Map<String, Object> toWire() => switch (auth) {
    SshJumpAuth.saved => {'method': 'saved'},
    SshJumpAuth.password => {
      'method': 'password',
      'password': sshPasswordError(password) == null
          ? password
          : throw _invalid(),
      if (save) 'save': true,
    },
    SshJumpAuth.privateKey => {
      'method': 'key',
      'keyId': _identifier(keyId!),
      'passphrase': useSavedPassphrase ? '' : passphrase,
      'useSavedPassphrase': useSavedPassphrase,
      if (save) 'save': true,
    },
    SshJumpAuth.keyboardInteractive => {'method': 'keyboard'},
  };
}

Map<String, Object> _sshJumpArguments(List<SshJumpCredential>? jumps) =>
    jumps == null
    ? const {}
    : {
        'jumps': [for (final jump in jumps) jump.toWire()],
      };

class SshKeyDeletePreview {
  const SshKeyDeletePreview({
    required this.ticketId,
    required this.binding,
    required this.keyId,
    required this.label,
    required this.path,
    required this.algorithm,
    required this.fingerprint,
    required this.publicPath,
    required this.hasSavedPassphrase,
    required this.accountCount,
    required this.configPaths,
    required this.removesManualConfig,
  });
  factory SshKeyDeletePreview.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {
      'ticketId',
      'binding',
      'keyId',
      'label',
      'path',
      'algorithm',
      'fingerprint',
      'publicPath',
      'hasSavedPassphrase',
      'accountCount',
      'configPaths',
      'removesManualConfig',
    });
    final path = _sshManagedPath(value['path']);
    final publicPath = _sshManagedPath(value['publicPath']);
    final accountCount = value['accountCount'];
    if (publicPath != '$path.pub' ||
        value['hasSavedPassphrase'] is! bool ||
        value['removesManualConfig'] is! bool ||
        accountCount is! int ||
        accountCount < 0 ||
        accountCount > 1024)
      throw _invalid();
    final configPaths = _sshManagedPaths(value['configPaths']);
    if (configPaths.contains('.ssh/ctos-manual')) throw _invalid();
    return SshKeyDeletePreview(
      ticketId: _identifier(value['ticketId']),
      binding: _sshBinding(value['binding']),
      keyId: _identifier(value['keyId']),
      label: _sshPublicText(value['label'], 512),
      path: path,
      algorithm: _sshAlgorithm(value['algorithm']),
      fingerprint: _sshFingerprint(value['fingerprint']),
      publicPath: publicPath,
      hasSavedPassphrase: value['hasSavedPassphrase'] as bool,
      accountCount: accountCount,
      configPaths: configPaths,
      removesManualConfig: value['removesManualConfig'] as bool,
    );
  }
  final String ticketId,
      binding,
      keyId,
      label,
      path,
      algorithm,
      fingerprint,
      publicPath;
  final bool hasSavedPassphrase, removesManualConfig;
  final int accountCount;
  final List<String> configPaths;
}

class SshLibrarySnapshot {
  const SshLibrarySnapshot({
    required this.keys,
    required this.hosts,
    required this.hasConfig,
  });
  factory SshLibrarySnapshot.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {'keys', 'hosts', 'hasConfig'});
    if (value['hasConfig'] is! bool) throw _invalid();
    final keys = _sshRows(
      value['keys'],
      128,
    ).map(SshIdentity.parse).toList(growable: false);
    final hosts = _sshRows(
      value['hosts'],
      256,
    ).map(SshConfigHost.parse).toList(growable: false);
    final ids = keys.map((key) => key.id).toSet();
    if (ids.length != keys.length ||
        hosts.map((host) => host.alias).toSet().length != hosts.length ||
        hosts.any((host) => host.keyIds.any((id) => !ids.contains(id))))
      throw _invalid();
    var hintRows = 0, hintBytes = 0;
    for (final host in hosts) {
      hintRows += host.identityHints.length;
      for (final hint in host.identityHints) {
        hintBytes += _utf8Length(hint)!;
      }
      if (hintRows > 4096 || hintBytes > 1024 * 1024) throw _invalid();
    }
    return SshLibrarySnapshot(
      keys: List.unmodifiable(keys),
      hosts: List.unmodifiable(hosts),
      hasConfig: value['hasConfig'] as bool,
    );
  }
  final List<SshIdentity> keys;
  final List<SshConfigHost> hosts;
  final bool hasConfig;
}

enum SshImportKind { privateKey, config }

class SshImportIssue {
  const SshImportIssue({
    required this.code,
    required this.path,
    required this.line,
  });
  factory SshImportIssue.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {'code', 'path', 'line', 'message'});
    _sshPublicText(value['message'], 512, empty: true);
    final line = value['line'];
    if (line is! int || line < 0 || line > 16384) throw _invalid();
    return SshImportIssue(
      code: _sshErrorCode(value['code']),
      path: _sshPublicText(value['path'], 512, empty: true),
      line: line,
    );
  }
  final String code, path;
  final int line;
  String get description {
    final location = path.isEmpty
        ? ''
        : line > 0
        ? '$path:$line\n'
        : '$path\n';
    return '$location${sshMaterialError(PlatformException(code: code))}';
  }
}

class SshImportPreview {
  const SshImportPreview({
    required this.ticketId,
    required this.binding,
    required this.kind,
    required this.path,
    required this.label,
    required this.algorithm,
    required this.fingerprint,
    required this.replacing,
    required this.issues,
    required this.canCommit,
    this.needsPassphrase = false,
  });
  factory SshImportPreview.parse(Object? raw) {
    final value = _map(raw);
    _keys(
      value,
      {
        'ticketId',
        'binding',
        'kind',
        'path',
        'label',
        'algorithm',
        'fingerprint',
        'replacing',
        'issues',
        'canCommit',
      },
      {'needsPassphrase'},
    );
    final kind = switch (value['kind']) {
      'privateKey' => SshImportKind.privateKey,
      'config' => SshImportKind.config,
      _ => throw _invalid(),
    };
    if (value['canCommit'] is! bool ||
        value['replacing'] is! bool ||
        value['binding'] is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(value['binding'] as String))
      throw _invalid();
    final algorithm = _sshPublicText(value['algorithm'], 96, empty: true);
    final fingerprint = _sshPublicText(value['fingerprint'], 80, empty: true);
    if (algorithm.isNotEmpty) _sshAlgorithm(algorithm);
    if (fingerprint.isNotEmpty) _sshFingerprint(fingerprint);
    final needsPassphrase = _sshOptionalBoolean(value, 'needsPassphrase');
    if (needsPassphrase &&
        (kind != SshImportKind.privateKey ||
            value['canCommit'] == true ||
            algorithm.isNotEmpty ||
            fingerprint.isNotEmpty))
      throw _invalid();
    if (kind == SshImportKind.privateKey &&
        value['canCommit'] == true &&
        (algorithm.isEmpty || fingerprint.isEmpty))
      throw _invalid();
    return SshImportPreview(
      ticketId: _identifier(value['ticketId']),
      binding: value['binding'] as String,
      kind: kind,
      path: _sshManagedPath(value['path']),
      label: _sshPublicText(value['label'], 512),
      algorithm: algorithm,
      fingerprint: fingerprint,
      replacing: value['replacing'] as bool,
      issues: List.unmodifiable(
        _sshRows(value['issues'], 256).map(SshImportIssue.parse),
      ),
      canCommit: value['canCommit'] as bool,
      needsPassphrase: needsPassphrase,
    );
  }
  final String ticketId, binding, path, label, algorithm, fingerprint;
  final SshImportKind kind;
  final bool replacing, canCommit, needsPassphrase;
  final List<SshImportIssue> issues;
}

class SshConfigDocument {
  const SshConfigDocument({required this.path, required this.content});
  factory SshConfigDocument.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {'path', 'content'});
    return SshConfigDocument(
      path: _sshManagedPath(value['path']),
      content: _sshConfigText(value['content']),
    );
  }
  final String path, content;
}

extension SshLibraryApi on SshPasswordApi {
  Future<SshLibrarySnapshot> library(String requestId) => channel
      .invokeMethod<Object?>('ssh.library', {
        'requestId': _identifier(requestId),
      })
      .then(SshLibrarySnapshot.parse);

  Future<SshKeyDeletePreview> keyDeletePreview({
    required String requestId,
    required String keyId,
  }) => channel
      .invokeMethod<Object?>('ssh.keyDeletePreview', {
        'requestId': _identifier(requestId),
        'keyId': _identifier(keyId),
      })
      .then(SshKeyDeletePreview.parse);

  Future<bool> keyDeleteCommit({
    required String requestId,
    required String ticketId,
    required String binding,
  }) => channel
      .invokeMethod<Object?>('ssh.keyDeleteCommit', {
        'requestId': _identifier(requestId),
        'ticketId': _identifier(ticketId),
        'binding': _sshBinding(binding),
      })
      .then((raw) => _booleanReply(raw, 'deleted'));

  Future<bool> keyDeleteCancel(String ticketId) => channel
      .invokeMethod<Object?>('ssh.keyDeleteCancel', {
        'ticketId': _identifier(ticketId),
      })
      .then((raw) => _booleanReply(raw, 'cancelled'));

  Future<SshImportPreview> importFile({
    required String requestId,
    required SshImportKind kind,
    String path = '',
  }) => channel
      .invokeMethod<Object?>('ssh.importFile', {
        'requestId': _identifier(requestId),
        'kind': kind.name,
        'path': path.isEmpty ? '' : _sshManagedPath(path),
      })
      .then(SshImportPreview.parse);

  Future<bool> importCommit({
    required String requestId,
    required SshImportPreview preview,
    required bool replace,
  }) {
    if (!preview.canCommit || replace != preview.replacing) throw _invalid();
    return channel
        .invokeMethod<Object?>('ssh.importCommit', {
          'requestId': _identifier(requestId),
          'ticketId': preview.ticketId,
          'binding': preview.binding,
          'replace': replace,
        })
        .then((raw) => _booleanReply(raw, 'committed'));
  }

  Future<bool> importCancel(String ticketId) => channel
      .invokeMethod<Object?>('ssh.importCancel', {
        'ticketId': _identifier(ticketId),
      })
      .then((raw) => _booleanReply(raw, 'cancelled'));

  Future<SshImportPreview> importUnlock({
    required String requestId,
    required String ticketId,
    required String binding,
    required String passphrase,
  }) {
    if (sshPassphraseError(passphrase) != null) throw _invalid();
    return channel
        .invokeMethod<Object?>('ssh.importUnlock', {
          'requestId': _identifier(requestId),
          'ticketId': _identifier(ticketId),
          'binding': _sshBinding(binding),
          'passphrase': passphrase,
        })
        .then(SshImportPreview.parse);
  }

  Future<bool> forgetKeyPassphrase({
    required String requestId,
    required String keyId,
    bool all = false,
  }) => channel
      .invokeMethod<Object?>('ssh.forgetKeyPassphrase', {
        'requestId': _identifier(requestId),
        'keyId': all ? '' : _identifier(keyId),
        'all': all,
      })
      .then((raw) => _booleanReply(raw, 'forgotten'));

  Future<SshConfigDocument> configRead({
    required String requestId,
    String path = '.ssh/config',
  }) => channel
      .invokeMethod<Object?>('ssh.configRead', {
        'requestId': _identifier(requestId),
        'path': _sshManagedPath(path),
      })
      .then(SshConfigDocument.parse);

  Future<SshImportPreview> configPreview({
    required String requestId,
    required String path,
    required String content,
  }) => channel
      .invokeMethod<Object?>('ssh.configPreview', {
        'requestId': _identifier(requestId),
        'path': _sshManagedPath(path),
        'content': _sshConfigText(content),
      })
      .then(SshImportPreview.parse);

  Future<void> keyConnect({
    required String requestId,
    required String host,
    required int port,
    required String username,
    required String keyId,
    required int columns,
    required int rows,
    String passphrase = '',
    bool useSavedPassphrase = false,
    bool savePassphrase = false,
    bool continueKeyboardInteractive = false,
    bool autoKeyboardInteractive = false,
  }) => _connectIdentity(this, requestId, 'ssh.keyConnect', {
    ..._tuple(requestId, host, port, username),
    'keyId': _identifier(keyId),
    ..._sshPassphraseArguments(passphrase, useSavedPassphrase, savePassphrase),
    ..._sshContinuationArguments(
      continueKeyboardInteractive,
      autoKeyboardInteractive,
    ),
    ..._sshSize(columns, rows),
  });

  Future<void> configConnect({
    required String requestId,
    required String alias,
    required String binding,
    required String keyId,
    String username = '',
    required int columns,
    required int rows,
    String passphrase = '',
    bool useSavedPassphrase = false,
    bool savePassphrase = false,
    bool continueKeyboardInteractive = false,
    bool autoKeyboardInteractive = false,
    List<SshJumpCredential>? jumps,
    String forwardExposure = '',
  }) {
    if (username.isNotEmpty && sshUsernameError(username) != null ||
        (jumps != null && savePassphrase) ||
        !_sshForwardDigest(forwardExposure))
      throw _invalid();
    return _connectIdentity(this, requestId, 'ssh.configConnect', {
      'requestId': _identifier(requestId),
      'alias': _sshAlias(alias),
      'binding': _sshBinding(binding),
      'keyId': _identifier(keyId),
      'username': username,
      ..._sshContinuationArguments(
        continueKeyboardInteractive,
        autoKeyboardInteractive,
      ),
      ..._sshPassphraseArguments(
        passphrase,
        useSavedPassphrase,
        savePassphrase,
      ),
      ..._sshJumpArguments(jumps),
      ..._sshForwardArguments(forwardExposure),
      ..._sshSize(columns, rows),
    });
  }

  Future<void> configPasswordConnect({
    required String requestId,
    required String alias,
    required String binding,
    String username = '',
    required String password,
    bool useSavedPassword = false,
    bool savePassword = false,
    bool continueKeyboardInteractive = false,
    bool autoKeyboardInteractive = false,
    List<SshJumpCredential>? jumps,
    String forwardExposure = '',
    required int columns,
    required int rows,
  }) {
    if (username.isNotEmpty && sshUsernameError(username) != null ||
        (useSavedPassword
            ? password.isNotEmpty || savePassword
            : sshPasswordError(password) != null) ||
        (jumps != null && savePassword) ||
        !_sshForwardDigest(forwardExposure)) {
      throw _invalid();
    }
    return _connectIdentity(this, requestId, 'ssh.configPasswordConnect', {
      'requestId': _identifier(requestId),
      'alias': _sshAlias(alias),
      'binding': _sshBinding(binding),
      'username': username,
      'password': password,
      'useSavedPassword': useSavedPassword,
      'savePassword': savePassword,
      ..._sshContinuationArguments(
        continueKeyboardInteractive,
        autoKeyboardInteractive,
      ),
      ..._sshJumpArguments(jumps),
      ..._sshForwardArguments(forwardExposure),
      ..._sshSize(columns, rows),
    });
  }
}

bool _sshOptionalBoolean(Map<String, Object?> value, String key) {
  if (!value.containsKey(key)) return false;
  if (value[key] case final bool result) return result;
  throw _invalid();
}

bool _sshForwardDigest(String value) =>
    value.isEmpty || RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

Map<String, Object> _sshForwardArguments(String value) =>
    value.isEmpty ? const {} : {'forwardExposure': value};

Map<String, bool> _sshContinuationArguments(bool explicit, bool automatic) {
  if (explicit && automatic) throw _invalid();
  return {
    if (explicit) 'continueKeyboardInteractive': true,
    if (automatic) 'autoKeyboardInteractive': true,
  };
}

Map<String, Object> _sshPassphraseArguments(
  String passphrase,
  bool useSaved,
  bool save,
) {
  if (useSaved ? passphrase.isNotEmpty || save : passphrase.isEmpty && save)
    throw _invalid();
  if (passphrase.isEmpty && !useSaved && !save) return const {};
  if (!useSaved && sshPassphraseError(passphrase) != null) throw _invalid();
  return {
    'passphrase': passphrase,
    'useSavedPassphrase': useSaved,
    'savePassphrase': save,
  };
}

String? sshPassphraseError(String value) =>
    sshPasswordError(value) == null ? null : '请输入有效私钥口令（不超过 8192 字节）';

Future<void> _connectIdentity(
  SshPasswordApi api,
  String requestId,
  String method,
  Map<String, Object> arguments,
) => api.channel.invokeMethod<Object?>(method, arguments).then((raw) {
  final value = _map(raw);
  _keys(value, {'requestId', 'status'});
  if (value['requestId'] != requestId || value['status'] != 'connected')
    throw _invalid();
});

Map<String, int> _sshSize(int columns, int rows) {
  if (columns < 1 || columns > 4096 || rows < 1 || rows > 4096)
    throw _invalid();
  return {'columns': columns, 'rows': rows};
}

List<Object?> _sshRows(Object? raw, int maximum) {
  if (raw is! List || raw.length > maximum) throw _invalid();
  return List<Object?>.of(raw);
}

List<String> _sshManagedPaths(Object? raw) {
  final paths = _sshRows(raw, 128).map(_sshManagedPath).toList(growable: false);
  if (paths.toSet().length != paths.length) throw _invalid();
  return List.unmodifiable(paths);
}

String _sshPublicText(Object? raw, int maximum, {bool empty = false}) {
  if (raw is! String ||
      (!empty && raw.isEmpty) ||
      (_utf8Length(raw) ?? maximum + 1) > maximum ||
      raw.runes.any((rune) => rune < 32 || rune >= 127 && rune <= 159))
    throw _invalid();
  return raw;
}

String _sshManagedPath(Object? raw) {
  final path = _sshPublicText(raw, 512);
  if (!path.startsWith('.ssh/') ||
      path
          .split('/')
          .any((part) => part.isEmpty || part == '.' || part == '..'))
    throw _invalid();
  return path;
}

String? sshManagedPathError(String value, {bool allowEmpty = false}) {
  if (allowEmpty && value.isEmpty) return null;
  try {
    _sshManagedPath(value);
    return null;
  } on FormatException {
    return '请输入 .ssh/ 开头的相对路径，不含 .. 或空目录段';
  }
}

String _sshConfigText(Object? raw) {
  if (raw is! String ||
      raw.contains('\u0000') ||
      (_utf8Length(raw) ?? 1048577) > 1048576)
    throw _invalid();
  return raw;
}

String _sshAlias(Object? raw) {
  final alias = _sshPublicText(raw, 255);
  if (!RegExp(r'^[A-Za-z0-9_.:%+\[\]-]+$').hasMatch(alias)) throw _invalid();
  return alias;
}

String _sshAlgorithm(Object? raw) {
  if (raw is! String || !RegExp(r'^[A-Za-z0-9@._+\-]{1,96}$').hasMatch(raw))
    throw _invalid();
  return raw;
}

String _sshFingerprint(Object? raw) {
  if (raw is! String || !RegExp(r'^SHA256:[A-Za-z0-9+/]{43}$').hasMatch(raw))
    throw _invalid();
  return raw;
}

String _sshErrorCode(Object? raw) {
  if (raw is! String || !RegExp(r'^[A-Z0-9_]{1,80}$').hasMatch(raw))
    throw _invalid();
  return raw;
}

String _sshBinding(Object? raw) {
  if (raw is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(raw))
    throw _invalid();
  return raw;
}

String sshMaterialError(Object error) {
  final code = error is PlatformException ? error.code : null;
  return switch (code) {
    'SSH_HOST_TRUST_FAILED' => '主机信任操作未完成，请重新查看指纹后重试。',
    'SSH_HOST_TRUST_BLOCKED' => '匹配记录包含受保护或共享规则，不能在此忘记。',
    'SSH_HOST_TRUST_EMPTY' => '此目标没有可忘记的旧指纹，请重新查看。',
    'SSH_HOST_TRUST_LIMIT' => '匹配记录过多，无法完整审阅；未作任何修改。',
    'SSH_KEY_DELETE_FAILED' => '删除私钥失败，请重新读取资料后重试。',
    'SSH_KEY_REPLACED' => '替换私钥会清除该身份的旧连接关联；其他凭据保留。',
    'SSH_AUTHENTICATION' ||
    'SSH_AUTH_REJECTED' ||
    'SSH_KEY_REJECTED' => '私钥登录被拒绝，请核对用户名、公钥授权和所选私钥。',
    'SSH_KEY_ENCRYPTED' || 'SSH_KEY_PASSPHRASE_REQUIRED' => '请输入此私钥的口令后重试。',
    'SSH_KEY_UNAVAILABLE' => '无法使用所选私钥，请检查私钥及其口令后重试。',
    'SSH_KEY_BAD_PASSPHRASE' || 'SSH_BAD_PASSPHRASE' => '私钥口令错误或文件损坏，请重新输入口令。',
    'SSH_KEY_PASSPHRASE_MISSING' => '此私钥没有已保存口令，请重新输入。',
    'SSH_KEY_MISSING' || 'SSH_IDENTITY_MISSING' => '所选私钥未导入或已变化，请重新导入并选择。',
    'SSH_CONFIG_MISSING' => '尚未导入根配置 .ssh/config。',
    'SSH_CONFIG_UNSUPPORTED' ||
    'SSH_CONFIG_PLAN' => '此配置包含当前连接方式不支持的选项，请编辑配置后重试。',
    'SSH_CONFIG_DEPENDENCY' ||
    'SSH_IMPORT_DEPENDENCY' ||
    'SSH_CONFIG_PATH' => '配置引用的文件缺失或路径不可用，请先导入对应私钥或 Include 文件。',
    'SSH_KEY_UNSUPPORTED' ||
    'SSH_KEY_INVALID' ||
    'SSH_MATERIAL_INVALID' => '所选文件不是受支持的 SSH 私钥格式。',
    'SSH_IMPORT_EXPIRED' || 'SSH_IMPORT_CHANGED' => '导入预览已失效，请重新选择文件并检查。',
    'SSH_IMPORT_INVALID' || 'SSH_IMPORT_REJECTED' => 'SSH 文件未通过检查，请核对类型、路径和内容。',
    'SSH_IMPORT_CANCELLED' => '已取消导入。',
    _ => sshConnectionError(error),
  };
}
