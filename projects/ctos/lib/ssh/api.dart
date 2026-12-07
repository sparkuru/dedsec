import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../secrets/api.dart';

part 'library_api.dart';
part 'host_trust_api.dart';
part 'keyboard_api.dart';
part 'password_prompt_api.dart';

enum SshAttemptState { connecting, reviewing, connected, failed, cancelled }

sealed class SshEvent {
  const SshEvent(this.requestId);
  final String requestId;

  factory SshEvent.parse(Object? raw) {
    final value = _map(raw);
    final requestId = _identifier(value['requestId']);
    switch (value['type']) {
      case 'state':
        _keys(value, {'type', 'requestId', 'state'}, {'reason'});
        final state = switch (value['state']) {
          'connecting' => SshAttemptState.connecting,
          'reviewing' => SshAttemptState.reviewing,
          'connected' => SshAttemptState.connected,
          'failed' => SshAttemptState.failed,
          'cancelled' => SshAttemptState.cancelled,
          _ => throw _invalid(),
        };
        final reason = value['reason'];
        if (reason != null &&
            (reason is! String ||
                !RegExp(r'^[A-Z0-9_]{1,80}$').hasMatch(reason))) {
          throw _invalid();
        }
        return SshStateEvent(requestId, state, reason as String?);
      case 'hostKey':
        _keys(value, {
          'type',
          'requestId',
          'ticketId',
          'binding',
          'host',
          'port',
          'hop',
          'keyType',
          'fingerprint',
          'remainingMillis',
        });
        final binding = value['binding'];
        final keyType = value['keyType'];
        final fingerprint = value['fingerprint'];
        final remaining = value['remainingMillis'];
        if (binding is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(binding) ||
            keyType is! String ||
            !RegExp(r'^[A-Za-z0-9@._+\-]{1,96}$').hasMatch(keyType) ||
            fingerprint is! String ||
            !RegExp(r'^SHA256:[A-Za-z0-9+/]{43}$').hasMatch(fingerprint) ||
            remaining is! int ||
            remaining < 0 ||
            remaining > 30000) {
          throw _invalid();
        }
        return SshHostKeyEvent(
          requestId: requestId,
          ticketId: _identifier(value['ticketId']),
          binding: binding,
          host: _host(value['host']),
          port: _port(value['port']),
          hop: _sshPromptHop(value['hop']),
          keyType: keyType,
          fingerprint: fingerprint,
          remainingMillis: remaining,
        );
      case 'hostKeyDismissed':
        _keys(value, {'type', 'requestId', 'ticketId', 'binding', 'hop'});
        return SshHostKeyDismissed(
          requestId,
          _identifier(value['ticketId']),
          _sshBinding(value['binding']),
          _sshPromptHop(value['hop']),
        );
      case 'hostKeyChanged':
        return SshHostKeyChangedEvent.parse(value);
      case 'hostKeyChangedDismissed':
        _keys(value, {'type', 'requestId', 'ticketId', 'binding', 'hop'});
        return SshHostKeyChangedDismissed(
          requestId,
          _identifier(value['ticketId']),
          _sshBinding(value['binding']),
          _sshPromptHop(value['hop']),
        );
      case 'keyboardChallenge':
        return SshKeyboardChallenge.parse(value);
      case 'keyboardChallengeDismissed':
        _keys(value, {'type', 'requestId', 'ticketId'});
        return SshKeyboardChallengeDismissed(
          requestId,
          _identifier(value['ticketId']),
        );
      case 'passwordRequest':
      case 'keyPassphraseRequest':
        return SshPasswordRequest.parse(value);
      case 'passwordRequestDismissed':
        _keys(value, {'type', 'requestId', 'ticketId'});
        return SshPasswordRequestDismissed(
          requestId,
          _identifier(value['ticketId']),
        );
      default:
        throw _invalid();
    }
  }
}

final class SshStateEvent extends SshEvent {
  const SshStateEvent(super.requestId, this.state, this.reason);
  final SshAttemptState state;
  final String? reason;
}

sealed class SshHostReviewEvent extends SshEvent {
  const SshHostReviewEvent({
    required String requestId,
    required this.ticketId,
    required this.binding,
    required this.host,
    required this.port,
    required this.hop,
    required this.remainingMillis,
  }) : super(requestId);

  final String ticketId, binding, host;
  final int port, hop, remainingMillis;
}

final class SshHostKeyEvent extends SshHostReviewEvent {
  const SshHostKeyEvent({
    required String requestId,
    required super.ticketId,
    required super.binding,
    required super.host,
    required super.port,
    required super.hop,
    required this.keyType,
    required this.fingerprint,
    required super.remainingMillis,
  }) : super(requestId: requestId);
  final String keyType, fingerprint;
}

final class SshHostKeyDismissed extends SshEvent {
  const SshHostKeyDismissed(
    super.requestId,
    this.ticketId,
    this.binding,
    this.hop,
  );
  final String ticketId, binding;
  final int hop;
}

final class SshHostKeyChangedRecord {
  const SshHostKeyChangedRecord({
    required this.keyType,
    required this.fingerprint,
  });

  factory SshHostKeyChangedRecord.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {'keyType', 'fingerprint'});
    return SshHostKeyChangedRecord(
      keyType: _sshChangedKeyType(value['keyType'], 128),
      fingerprint: _sshCanonicalFingerprint(value['fingerprint']),
    );
  }

  final String keyType, fingerprint;
}

final class SshHostKeyChangedEvent extends SshHostReviewEvent {
  SshHostKeyChangedEvent({
    required String requestId,
    required super.ticketId,
    required super.binding,
    required super.host,
    required super.port,
    required super.hop,
    required super.remainingMillis,
    required this.source,
    required this.keyType,
    required this.fingerprint,
    required List<SshHostKeyChangedRecord> oldKeys,
  }) : oldKeys = List.unmodifiable(oldKeys),
       super(requestId: requestId);

  factory SshHostKeyChangedEvent.parse(Map<String, Object?> value) {
    _keys(value, {
      'type',
      'requestId',
      'ticketId',
      'binding',
      'host',
      'port',
      'hop',
      'source',
      'keyType',
      'fingerprint',
      'oldKeys',
      'remainingMillis',
    });
    final remaining = value['remainingMillis'];
    final oldKeys = _sshRows(
      value['oldKeys'],
      128,
    ).map(SshHostKeyChangedRecord.parse).toList(growable: false);
    if (value['type'] != 'hostKeyChanged' ||
        oldKeys.isEmpty ||
        remaining is! int ||
        remaining <= 0 ||
        remaining > 30000) {
      throw _invalid();
    }
    return SshHostKeyChangedEvent(
      requestId: _identifier(value['requestId']),
      ticketId: _identifier(value['ticketId']),
      binding: _sshBinding(value['binding']),
      host: _host(value['host']),
      port: _port(value['port']),
      hop: _sshPromptHop(value['hop']),
      source: _sshTrustSource(value['source']),
      keyType: _sshChangedKeyType(value['keyType'], 64),
      fingerprint: _sshCanonicalFingerprint(value['fingerprint']),
      oldKeys: oldKeys,
      remainingMillis: remaining,
    );
  }

  final String source, keyType, fingerprint;
  final List<SshHostKeyChangedRecord> oldKeys;
}

final class SshHostKeyChangedDismissed extends SshEvent {
  const SshHostKeyChangedDismissed(
    super.requestId,
    this.ticketId,
    this.binding,
    this.hop,
  );
  final String ticketId, binding;
  final int hop;
}

enum SshReconnectMode {
  auto,
  configAuto,
  password,
  key,
  config,
  configPassword,
  keyboard,
  configKeyboard,
}

/// Public selection hints only; every retry reads current vault metadata again.
final class SshReconnectTarget {
  const SshReconnectTarget({
    required this.mode,
    required this.host,
    required this.port,
    required this.username,
    this.keyId,
    this.configAlias,
    this.continueKeyboardInteractive = false,
    this.autoKeyboardInteractive = false,
  });

  factory SshReconnectTarget.parse(Object? raw) {
    final value = _map(raw);
    final mode = switch (value['mode']) {
      'auto' => SshReconnectMode.auto,
      'configAuto' => SshReconnectMode.configAuto,
      'password' => SshReconnectMode.password,
      'key' => SshReconnectMode.key,
      'config' => SshReconnectMode.config,
      'configPassword' => SshReconnectMode.configPassword,
      'keyboard' => SshReconnectMode.keyboard,
      'configKeyboard' => SshReconnectMode.configKeyboard,
      _ => throw _invalid(),
    };
    _keys(
      value,
      {
        'mode',
        'host',
        'port',
        'username',
        if (mode == SshReconnectMode.key || mode == SshReconnectMode.config)
          'keyId',
        if (mode == SshReconnectMode.config ||
            mode == SshReconnectMode.configPassword ||
            mode == SshReconnectMode.configKeyboard ||
            mode == SshReconnectMode.configAuto)
          'configAlias',
      },
      {
        'continueKeyboardInteractive',
        'autoKeyboardInteractive',
        if (mode == SshReconnectMode.auto ||
            mode == SshReconnectMode.configAuto)
          'keyId',
      },
    );
    final continuation = _sshOptionalBoolean(
      value,
      'continueKeyboardInteractive',
    );
    final automatic = _sshOptionalBoolean(value, 'autoKeyboardInteractive');
    if ((value.containsKey('continueKeyboardInteractive') &&
            value.containsKey('autoKeyboardInteractive')) ||
        ((mode == SshReconnectMode.keyboard ||
                mode == SshReconnectMode.configKeyboard ||
                mode == SshReconnectMode.auto ||
                mode == SshReconnectMode.configAuto) &&
            (value.containsKey('continueKeyboardInteractive') ||
                value.containsKey('autoKeyboardInteractive')))) {
      throw _invalid();
    }
    final username = value['username'];
    if (username is! String || sshUsernameError(username) != null)
      throw _invalid();
    return SshReconnectTarget(
      mode: mode,
      host: _host(value['host']),
      port: _port(value['port']),
      username: username,
      keyId:
          mode == SshReconnectMode.key ||
              mode == SshReconnectMode.config ||
              (mode == SshReconnectMode.auto ||
                      mode == SshReconnectMode.configAuto) &&
                  value.containsKey('keyId')
          ? _identifier(value['keyId'])
          : null,
      configAlias:
          mode == SshReconnectMode.config ||
              mode == SshReconnectMode.configPassword ||
              mode == SshReconnectMode.configKeyboard ||
              mode == SshReconnectMode.configAuto
          ? _sshAlias(value['configAlias'])
          : null,
      continueKeyboardInteractive: continuation,
      autoKeyboardInteractive: automatic,
    );
  }

  final SshReconnectMode mode;
  final String host, username;
  final int port;
  final String? keyId, configAlias;
  final bool continueKeyboardInteractive, autoKeyboardInteractive;
}

class SshConnectionDefaults {
  const SshConnectionDefaults({
    required this.host,
    required this.port,
    required this.username,
    required this.savedPassword,
  });
  factory SshConnectionDefaults.parse(Object? raw) {
    final value = _map(raw);
    _keys(value, {'host', 'port', 'username', 'savedPassword'});
    final host = value['host'];
    final username = value['username'];
    if (host is! String ||
        (host.isNotEmpty && sshHostError(host) != null) ||
        username is! String ||
        (username.isNotEmpty && sshUsernameError(username) != null) ||
        value['savedPassword'] is! bool) {
      throw _invalid();
    }
    return SshConnectionDefaults(
      host: host,
      port: _port(value['port']),
      username: username,
      savedPassword: value['savedPassword'] as bool,
    );
  }
  final String host, username;
  final int port;
  final bool savedPassword;
}

/// Carries connection requests; terminal bytes and RUNNING stay on ctos/terminal.
class SshPasswordApi {
  SshPasswordApi({
    this.channel = const MethodChannel('ctos/native'),
    EventChannel eventChannel = const EventChannel('ctos/ssh'),
    String Function()? requestIdFactory,
  }) : _eventChannel = eventChannel,
       _requestIdFactory = requestIdFactory;

  final MethodChannel channel;
  final EventChannel _eventChannel;
  final String Function()? _requestIdFactory;
  late final Stream<SshEvent> events = _eventChannel
      .receiveBroadcastStream()
      .map(SshEvent.parse);
  SecretVaultApi get vault => SecretVaultApi(channel: channel);

  Future<bool> notificationsEnabled() => channel
      .invokeMethod<Object?>('ssh.notificationStatus')
      .then((raw) => _booleanReply(raw, 'enabled'));

  Future<bool> requestNotifications() => channel
      .invokeMethod<Object?>('ssh.requestNotifications')
      .then((raw) => _booleanReply(raw, 'enabled'));

  String newRequestId() => _identifier(
    _requestIdFactory?.call() ??
        'ssh_${List.generate(24, (_) => Random.secure().nextInt(16).toRadixString(16)).join()}',
  );

  Future<SshConnectionDefaults> defaults(String requestId) => channel
      .invokeMethod<Object?>('ssh.defaults', {
        'requestId': _identifier(requestId),
      })
      .then(SshConnectionDefaults.parse);

  Future<void> connect({
    required String requestId,
    required String host,
    required int port,
    required String username,
    required String password,
    required int columns,
    required int rows,
    bool useSavedPassword = false,
    bool savePassword = false,
    bool continueKeyboardInteractive = false,
    bool autoKeyboardInteractive = false,
  }) {
    _identifier(requestId);
    if (sshHostError(host) != null ||
        port < 1 ||
        port > 65535 ||
        sshUsernameError(username) != null ||
        (useSavedPassword
            ? password.isNotEmpty || savePassword
            : sshPasswordError(password) != null) ||
        columns < 1 ||
        columns > 4096 ||
        rows < 1 ||
        rows > 4096) {
      throw const FormatException('SSH 连接参数无效');
    }
    // Do not retain the password in a suspended async frame or response closure.
    return channel
        .invokeMethod<Object?>('ssh.passwordConnect', {
          'requestId': requestId,
          'host': host,
          'port': port,
          'username': username,
          'password': password,
          'useSavedPassword': useSavedPassword,
          'savePassword': savePassword,
          ..._sshContinuationArguments(
            continueKeyboardInteractive,
            autoKeyboardInteractive,
          ),
          'columns': columns,
          'rows': rows,
        })
        .then((raw) {
          final value = _map(raw);
          _keys(value, {'requestId', 'status'});
          if (value['requestId'] != requestId ||
              value['status'] != 'connected') {
            throw _invalid();
          }
        });
  }

  Future<bool> passwordStatus({
    required String requestId,
    required String host,
    required int port,
    required String username,
  }) => channel
      .invokeMethod<Object?>(
        'ssh.passwordStatus',
        _tuple(requestId, host, port, username),
      )
      .then((raw) => _booleanReply(raw, 'saved'));

  Future<bool> forgetPassword({
    required String requestId,
    required String host,
    required int port,
    required String username,
    required bool all,
  }) => channel
      .invokeMethod<Object?>('ssh.forgetPassword', {
        ...(all
            ? {
                'requestId': _identifier(requestId),
                'host': '',
                'port': 22,
                'username': '',
              }
            : _tuple(requestId, host, port, username)),
        'all': all,
      })
      .then((raw) => _booleanReply(raw, 'forgotten'));

  Future<bool> cancel(String requestId) => channel
      .invokeMethod<Object?>('ssh.cancel', {
        'requestId': _identifier(requestId),
      })
      .then((raw) => _booleanReply(raw, 'cancelled'));

  Future<bool> decide(SshHostReviewEvent ticket, {required bool accept}) =>
      channel
          .invokeMethod<Object?>('ssh.hostKeyDecision', {
            'requestId': ticket.requestId,
            'ticketId': ticket.ticketId,
            'binding': ticket.binding,
            'accept': accept,
          })
          .then((raw) => _booleanReply(raw, 'accepted'));
}

Map<String, Object> _tuple(
  String requestId,
  String host,
  int port,
  String username,
) {
  _identifier(requestId);
  if (sshHostError(host) != null ||
      port < 1 ||
      port > 65535 ||
      sshUsernameError(username) != null) {
    throw const FormatException('SSH 连接参数无效');
  }
  return {
    'requestId': requestId,
    'host': host,
    'port': port,
    'username': username,
  };
}

String? sshHostError(String value) =>
    RegExp(r'^[A-Za-z0-9.:%\[\]\-]{1,253}$').hasMatch(value)
    ? null
    : '请输入主机名或 IP 地址，不含协议前缀和端口';

String? sshPortError(String value) {
  if (!RegExp(r'^[0-9]{1,5}$').hasMatch(value)) return '请输入 1 至 65535 的端口';
  final port = int.tryParse(value);
  return port != null && port >= 1 && port <= 65535
      ? null
      : '请输入 1 至 65535 的端口';
}

String? sshUsernameError(String value) {
  final length = _utf8Length(value);
  if (value.isEmpty ||
      length == null ||
      length > 255 ||
      value.runes.any((rune) => rune < 32 || (rune >= 127 && rune <= 159))) {
    return '请输入有效用户名（不超过 255 字节）';
  }
  return null;
}

String? sshPasswordError(String value) {
  final length = _utf8Length(value);
  return value.isNotEmpty &&
          length != null &&
          length <= 8192 &&
          !value.contains('\u0000')
      ? null
      : '请输入有效密码（不超过 8192 字节）';
}

String sshConnectionError(Object error) {
  final code = error is PlatformException ? error.code : null;
  return switch (code) {
    'SSH_SCREEN_LOCKED' => '已因锁屏断开，请解锁秘密库后重新连接。',
    'VAULT_LOCKED' || 'VAULT_MISSING' => '请返回并解锁秘密库，再重新打开 SSH 连接。',
    'VAULT_CHANGED' || 'VAULT_EXPIRED' => '秘密库或连接请求已变化，请重新打开连接页面。',
    'VAULT_FOREGROUND_REQUIRED' => '请回到前台后重新打开 SSH 连接。',
    'VAULT_PROTECTION_REQUIRED' => '未取得敏感页面保护，请重新打开 SSH 连接。',
    'VAULT_COMMIT_UNCERTAIN' => '保存结果未能确认，请重新解锁并核验连接信息、SSH 凭据或主机密钥。',
    'SSH_CREDENTIAL_SAVE' => '无法保存 SSH 凭据。请检查秘密库后重新连接。',
    'VAULT_IO' => '无法完成秘密库操作。请检查秘密库后重新连接。',
    'SSH_PASSWORD_MISSING' => '此连接没有已保存密码，请输入密码后重试。',
    'SSH_USER_REQUIRED' => '请输入 SSH 用户名后重试。',
    'SSH_JUMP_USER_REQUIRED' => '跳板缺少用户名，请在 SSH 配置中为跳板指定用户名。',
    'SSH_JUMP_PASSWORD_MISSING' => '跳板或目标缺少已保存密码，请为对应跳板选择“临时密码”或先保存密码。',
    'SSH_JUMP_CHAIN_UNSUPPORTED' => '此配置包含不受支持的跳板链。',
    'SSH_JUMP_HOST_TRUST_REQUIRED' => '跳板连接暂不支持在连接中核验新主机或已变化的主机指纹，请检查主机信任记录。',
    'SSH_JUMP_HOST_TRUST_FAILED' => '跳板连接的主机身份未能验证，连接已停止。请检查主机信任配置。',
    'SSH_JUMP_TRUST_SAVED' => '已保存目标主机密钥。请重新打开 SSH 连接页并重新连接，以使用新的信任记录。',
    'SSH_FORWARD_EXPOSURE' => '转发监听范围需要确认，或配置已变化。请重新打开连接页并再次确认。',
    'SSH_FORWARD_CREDENTIAL' => '转发需要已保存密码、已保存私钥口令或无口令的受管私钥；临时密码、一次性口令和键盘交互不能用于后台转发。',
    'SSH_FORWARD_TRUST' => '转发通道需要重新确认主机密钥。请回到连接页重新连接。',
    'SSH_FORWARD_FAILED' => '转发监听启动失败，请检查端口占用、服务器策略和网络。',
    'SSH_FORWARD_UNSUPPORTED' => '当前构建尚不能在终端会话之外建立第二条直连 SSH 角色，转发暂不可用。',
    'SSH_JUMP_AUTH_UNSUPPORTED' => '跳板认证方式不被服务器或配置接受，请为每个跳板选择匹配的密码、私钥或键盘交互方式。',
    'SSH_JUMP_EFFECT_GUARD' => '此跳板连接暂不可用，连接已停止。',
    'SSH_PUBLICKEY_REQUIRED' => '服务器要求公钥登录，请选择对应私钥后重试。',
    'SSH_AUTH_UNSUPPORTED' => '服务器没有提供此配置允许的认证方式，请检查服务器和配置。',
    'SSH_HOSTKEY_CHANGED' ||
    'SSH_HOST_KEY_CHANGED' => '主机密钥与已保存记录不同，连接已拒绝。可在“私钥与配置 → 主机信任”核对并管理旧记录。',
    'SSH_HOST_PROOF_INVALID' => '主机身份验证未能完成，连接已停止。请重新连接并核对服务器信息。',
    'SSH_HOST_CHANGED_POLICY' => '此配置要求已信任的主机，不能直接替换。请检查配置或在“主机信任”中管理。',
    'SSH_HOSTKEY_REVOKED' || 'SSH_HOST_KEY_REVOKED' => '主机密钥已被撤销，连接已拒绝。',
    'SSH_HOST_KEY_CERTIFICATE' => '此连接方式暂不支持主机证书。',
    'SSH_HOST_KEY_INVALID' => '服务端主机密钥无效，连接已拒绝。',
    'SSH_HOST_KEY_REVIEW' => '主机密钥确认未完成，请重新连接并核对指纹。',
    'SSH_HOSTKEY_DENIED' || 'SSH_HOSTKEY_REJECTED' => '未信任此主机，连接已结束。',
    'SSH_TIMEOUT' ||
    'SSH_TIMED_OUT' ||
    'SSH_ROLE_EXPIRED' => '连接或主机密钥确认超时，请重试。',
    'SSH_DNS' || 'SSH_RESOLVE' => '无法解析主机地址，请检查后重试。',
    'SSH_DNS_BUSY' => '地址解析仍在进行，请稍后重试。',
    'SSH_CONNECT' || 'SSH_CONNECT_FAILED' => '无法连接到主机，请检查地址、端口和网络。',
    'SSH_SESSION_STEP' => 'SSH 连接协商或通信失败，请检查服务器状态和网络后重试。',
    'SSH_AUTHENTICATION' ||
    'SSH_PASSWORD_AUTH' ||
    'SSH_AUTH_REJECTED' => 'SSH 登录被拒绝，请检查用户名和密码。',
    'SSH_AUTH_PARTIAL' => '服务器要求进一步认证，但当前连接无法继续。请检查服务器及配置。',
    'SSH_KEYBOARD_AUTH' => '服务器交互式认证未完成或被拒绝，请重新连接后回答服务器问题。',
    'SSH_KEYBOARD_POLICY' => '此配置未允许服务器交互式认证，请检查配置中的认证方式。',
    'SSH_PASSWORD_POLICY' => '此配置未允许密码认证，请检查配置中的认证方式。',
    'SSH_PASSWORD_CHANGE_REQUIRED' => '服务器要求修改密码；请先通过其他方式修改后重试。',
    'SSH_MFA_POLICY' => '此配置未允许所选的认证顺序，请检查认证方式和配置。',
    'SSH_MFA_AUTH' => '无法完成服务器要求的后续验证，请检查服务器及配置。',
    'SSH_KEYBOARD_CHALLENGE' => '服务器问题或回答已失效，请重新连接。',
    'SSH_UNSUPPORTED' ||
    'SSH_PROFILE_UNSUPPORTED' ||
    'SSH_PROFILE_VALIDATION' ||
    'VAULT_CONTENT' => '当前秘密库包含此连接方式不支持的 SSH 资料。',
    'BUSY' || 'SSH_BUSY' => '已有终端或连接请求，请先结束当前会话。',
    'VAULT_CANCELLED' || 'SSH_CANCELLED' => '连接已取消。',
    'SSH_SESSION_CANCELLED' => 'SSH 连接已中止，请重新连接。',
    _ when error is FormatException => 'SSH 连接响应无效，请重新打开连接页面。',
    _ => 'SSH 连接未完成，请检查地址和凭据后重试。',
  };
}

bool sshRequiresReopen(Object error) =>
    error is FormatException ||
    error is PlatformException &&
        const {
          'VAULT_LOCKED',
          'VAULT_MISSING',
          'VAULT_CHANGED',
          'VAULT_EXPIRED',
          'VAULT_FOREGROUND_REQUIRED',
          'VAULT_PROTECTION_REQUIRED',
          'VAULT_COMMIT_UNCERTAIN',
          'SSH_JUMP_TRUST_SAVED',
        }.contains(error.code);

Map<String, Object?> _map(Object? value) {
  if (value is! Map || value.keys.any((key) => key is! String))
    throw _invalid();
  return Map<String, Object?>.from(value);
}

void _keys(
  Map<String, Object?> value,
  Set<String> required, [
  Set<String> optional = const {},
]) {
  if (!value.keys.toSet().containsAll(required) ||
      value.keys.any(
        (key) => !required.contains(key) && !optional.contains(key),
      )) {
    throw _invalid();
  }
}

String _identifier(Object? value) {
  if (value is! String || !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(value)) {
    throw _invalid();
  }
  return value;
}

String _sshChangedKeyType(Object? raw, int maximum) {
  if (raw is! String ||
      raw.length > maximum ||
      !RegExp(r'^[A-Za-z0-9@._+\-]+$').hasMatch(raw)) {
    throw _invalid();
  }
  return raw;
}

String _sshCanonicalFingerprint(Object? raw) {
  if (raw is! String || !RegExp(r'^SHA256:[A-Za-z0-9+/]{43}$').hasMatch(raw)) {
    throw _invalid();
  }
  final encoded = raw.substring(7);
  try {
    final bytes = base64.decode('$encoded=');
    if (bytes.length != 32 ||
        base64.encode(bytes).replaceAll('=', '') != encoded)
      throw _invalid();
  } on FormatException {
    throw _invalid();
  }
  return raw;
}

/// Public source label mirrors the vault's managed relative-path contract.
String _sshTrustSource(Object? raw) {
  final path = _sshPublicText(raw, 512);
  if (path.startsWith('/') ||
      path.contains(RegExp(r'[\\:%~*?\[]')) ||
      path.split('/').length > 8 ||
      path
          .split('/')
          .any((part) => part.isEmpty || part == '.' || part == '..')) {
    throw _invalid();
  }
  return path;
}

String _host(Object? value) {
  if (value is! String || sshHostError(value) != null) throw _invalid();
  return value;
}

int _port(Object? value) {
  if (value is! int || value < 1 || value > 65535) throw _invalid();
  return value;
}

int _portOrZero(Object? value) {
  if (value is! int || value < 0 || value > 65535) throw _invalid();
  return value;
}

bool _booleanReply(Object? raw, String key) {
  final value = _map(raw);
  _keys(value, {key});
  if (value[key] case final bool result) return result;
  throw _invalid();
}

int? _utf8Length(String value) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (++i >= units.length || units[i] < 0xdc00 || units[i] > 0xdfff)
        return null;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return null;
    }
  }
  return utf8.encode(value).length;
}

FormatException _invalid() => const FormatException('SSH 响应无效');
