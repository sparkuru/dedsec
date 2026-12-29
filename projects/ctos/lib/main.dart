import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';
import 'app_manager/api.dart';
import 'app_manager/page.dart';
import 'app_manager/preview_page.dart';
import 'app_version.dart';
import 'connection_info.dart';
import 'connection_state.dart';
import 'device_info.dart';
import 'device_page.dart';
import 'export_preview.dart';
import 'settings_page.dart';
import 'terminal_interaction.dart';
import 'terminal_events.dart';
import 'ssh/api.dart';
import 'ssh/password_connect_page.dart';
import 'traffic.dart';
import 'workbench.dart';
import 'ui/ctos_theme.dart';
import 'ui/ctos_components.dart';
import 'ui/home_exit_guard.dart';
import 'ui/theme_preference.dart';

const native = MethodChannel('ctos/native');
const mint = CtosColors.primary;
const blue = CtosColors.secondary;
const panel = CtosColors.surface;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CtosApp(initialThemeMode: await ThemePreference.load()));
}

class CtosApp extends StatefulWidget {
  const CtosApp({super.key, this.initialThemeMode});

  /// Preloaded preference for a flash-free cold start; tests and previews omit
  /// it and [CtosApp] loads the stored value itself.
  final ThemeMode? initialThemeMode;

  @override
  State<CtosApp> createState() => _CtosAppState();
}

class _CtosAppState extends State<CtosApp> {
  final exitRouteObserver = RouteObserver<ModalRoute<dynamic>>();
  late final CtosThemeController themeController;

  @override
  void initState() {
    super.initState();
    themeController = CtosThemeController(
      initialMode: widget.initialThemeMode ?? ThemeMode.system,
    );
    if (widget.initialThemeMode == null) {
      unawaited(themeController.load());
    }
  }

  @override
  void dispose() {
    themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CtosThemeScope(
    controller: themeController,
    child: ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: 'ctOS',
        debugShowCheckedModeBanner: false,
        theme: CtosTheme.light(),
        darkTheme: CtosTheme.dark(),
        themeMode: themeController.mode,
        builder: (context, child) =>
            Theme(data: CtosTheme.withMotion(context), child: child!),
        navigatorObservers: [exitRouteObserver],
        home: Observatory(exitRouteObserver: exitRouteObserver),
      ),
    ),
  );
}

class Observatory extends StatefulWidget {
  const Observatory({super.key, this.exitRouteObserver});
  final RouteObserver<ModalRoute<dynamic>>? exitRouteObserver;
  @override
  State<Observatory> createState() => _ObservatoryState();
}

class _ObservatoryState extends State<Observatory> with WidgetsBindingObserver {
  final tracker = TrafficTracker();
  var terminal = Terminal(maxLines: 3000);
  final terminalInputFocus = FocusNode();
  final terminalInputKey = GlobalKey<TerminalCommandInputState>();
  final terminalLineTracker = TerminalEditableLineTracker();
  final terminalHistory = TerminalCommandHistory();
  final terminalEventDecoder = TerminalEventDecoder();
  Timer? timer;
  Timer? terminalLineSyncTimer;
  Timer? connectionStaleTimer;
  StreamSubscription<dynamic>? terminalEvents;
  Map<String, dynamic> snapshot = {};
  ConnectionSnapshotState connectionState = const ConnectionSnapshotState();
  ConnectionReport connectionReport = const ConnectionReport(
    entries: [],
    diagnostics: [],
  );
  DeviceSnapshot? deviceSnapshot;
  bool deviceLoading = false;
  String deviceError = '';
  bool loading = false, granting = true, foreground = true;
  bool session = false;
  bool terminalBusy = false;
  bool appsIncomingLoading = false;
  bool appsIncomingPending = false;
  bool appsPreviewOpen = false;
  String? terminalPendingEntry;
  bool terminalShortcutsExpanded = true;
  bool terminalRemote = false;
  bool terminalReplaying = false;
  bool sshNotificationPermissionRequested = false;
  bool? sshNotificationsEnabled;
  TerminalStateEvent? sshScreenLockClosure;
  Completer<bool>? sshForegroundWaiter;
  int terminalInputRevision = 0;
  int terminalGeneration = 0;
  int? pendingTerminalColumns, pendingTerminalRows;
  bool terminalResizeScheduled = false;
  int terminalLineSyncGeneration = 0;
  bool terminalLineSyncPending = false;
  bool terminalLineWriteReady = false;
  DateTime? terminalLineSyncStarted;
  DateTime? terminalLineLastInputAt;
  DateTime? terminalLineLastOutputAt;
  String terminalLineBaseline = '';
  Future<void> terminalWriteTail = Future.value();
  int tab = 0;
  int infoTab = 0;
  String error = '',
      rootProblem = '',
      query = '',
      connectionQuery = '',
      selected = '',
      terminalMode = '未连接';
  DateTime? updated;
  String? trafficSource;

  List<Map<String, dynamic>> get interfaces =>
      ((snapshot['kernel']?['interfaces'] ?? []) as List)
          .cast<Map<String, dynamic>>();
  // The dialog is on its own route and does not rebuild with Observatory.
  final rootRevision = ValueNotifier<int>(0);
  bool get root => snapshot['root'] == true;
  String get rootStatus => granting
      ? 'ROOT 授权中'
      : root
      ? 'ROOT 在线'
      : 'ROOT 未连接';
  Map<String, dynamic> get connectionData => connectionState.data ?? {};
  List<dynamic> get networks => snapshot['networks'] ?? [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    terminalEvents = const EventChannel('ctos/terminal')
        .receiveBroadcastStream()
        .listen((event) {
          if (!mounted) return;
          final update = terminalEventDecoder.accept(event);
          if (update == null) return;
          if (update.reset) {
            terminalInputRevision++;
            final columns = terminal.viewWidth;
            final rows = terminal.viewHeight;
            terminal.onOutput = null;
            terminal.onResize = null;
            terminal = Terminal(maxLines: 3000)..resize(columns, rows);
            configureTerminal();
          }
          terminalReplaying = update.reset;
          try {
            if (update.truncated) {
              terminal.write('[较早输出已移出缓存]\r\n');
            }
            terminal.write(update.output);
          } finally {
            terminalReplaying = false;
          }
          if (update.output.isNotEmpty && terminalLineSyncPending) {
            terminalLineLastOutputAt = DateTime.now();
            scheduleTerminalLineSync();
          }
          final state = update.state;
          if (update.focus) {
            setState(() => tab = 2);
            resizeRestoredTerminal();
          }
          if (state != null) {
            cancelTerminalLineSync(resetTracker: true);
            terminalHistory.reset();
            terminalInputKey.currentState?.clearLocalWithoutWrite();
            setState(() {
              terminalGeneration = state.generation;
              session = state.state == 'running';
              terminalRemote = state.remote;
              terminalMode = session ? state.mode : '未连接';
              sshScreenLockClosure =
                  state.remote &&
                      state.state == 'closed' &&
                      state.reason == 'SSH_SCREEN_LOCKED'
                  ? state
                  : null;
              if (session) terminalShortcutsExpanded = true;
            });
            if (!session) {
              final detail = state.exitStatus ?? state.reason ?? state.state;
              terminal.write('\r\n[session ${state.state}: $detail]\r\n');
            }
            if (update.reset && session) {
              resizeRestoredTerminal();
              unawaited(refreshSshNotificationStatus());
            }
          }
        }, onError: (Object e) => terminal.write('\r\n$e\r\n'));
    configureTerminal();
    initAppsIncoming();
    refresh();
    refreshDevice();
    unawaited(restoreRoot());
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (foreground && tab == 0) refresh();
    });
  }

  void initAppsIncoming() {
    appsChannel.setMethodCallHandler(handleAppsCall);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(checkPendingApk());
    });
  }

  Future<Object?> handleAppsCall(MethodCall call) async {
    if (call.method == 'incoming') {
      appsIncomingPending = true;
      unawaited(checkPendingApk());
      return null;
    }
    throw MissingPluginException('Unknown apps method ${call.method}');
  }

  void retryPendingApk() {
    if (!mounted ||
        !appsIncomingPending ||
        appsIncomingLoading ||
        appsPreviewOpen) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          appsIncomingPending &&
          !appsPreviewOpen &&
          !appsIncomingLoading) {
        unawaited(checkPendingApk());
      }
    });
  }

  Future<void> checkPendingApk() async {
    if (!mounted || appsIncomingLoading || appsPreviewOpen) return;
    appsIncomingLoading = true;
    appsIncomingPending = false;
    ApkPreview? preview;
    Object? failure;
    var unsupported = false;
    try {
      preview = await const AppManagerApi().pending();
    } on MissingPluginException {
      unsupported = true;
    } catch (error) {
      failure = error;
    } finally {
      appsIncomingLoading = false;
    }
    if (unsupported) {
      retryPendingApk();
      return;
    }
    if (failure != null) {
      if (mounted) notice(appManagerError(failure));
      retryPendingApk();
      return;
    }
    if (preview == null) {
      retryPendingApk();
      return;
    }
    if (!mounted || appsPreviewOpen) {
      try {
        await const AppManagerApi().discard(preview.token);
      } catch (_) {}
      retryPendingApk();
      return;
    }
    final chosen = preview;
    appsPreviewOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ApkPreviewPage(
            preview: chosen,
            api: const AppManagerApi(),
          ),
        ),
      );
    } finally {
      appsPreviewOpen = false;
      retryPendingApk();
    }
  }

  void configureTerminal() {
    terminal.onOutput = (text) {
      if (!terminalReplaying) sendTerminal(text);
    };
    terminal.onResize = (columns, rows, width, height) {
      if (!terminalReplaying) requestTerminalResize(columns, rows);
    };
  }

  /// Coalesces layout-driven resizes. A rotation or IME transition may report a
  /// degenerate size for one frame, and the settled size may arrive while the
  /// session is temporarily unavailable; neither may be lost or sent as-is.
  void requestTerminalResize(int columns, int rows) {
    if (columns < 2 || rows < 2) return;
    pendingTerminalColumns = columns;
    pendingTerminalRows = rows;
    if (terminalResizeScheduled) return;
    terminalResizeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      terminalResizeScheduled = false;
      if (!mounted) return;
      final pendingColumns = pendingTerminalColumns;
      final pendingRows = pendingTerminalRows;
      if (pendingColumns == null || pendingRows == null) return;
      if (!session || terminalReplaying) return;
      pendingTerminalColumns = null;
      pendingTerminalRows = null;
      unawaited(resizeTerminal(pendingColumns, pendingRows));
    });
  }

  void resizeRestoredTerminal() {
    final generation = terminalGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          foreground &&
          session &&
          terminalRemote &&
          terminalGeneration == generation) {
        requestTerminalResize(terminal.viewWidth, terminal.viewHeight);
      }
    });
  }

  @override
  void didChangeMetrics() {
    if (session) resizeRestoredTerminal();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = foreground;
    foreground = state == AppLifecycleState.resumed;
    // The reconnect action is derived from foreground state. A lock-screen
    // closure can arrive while this page is already in the background, so
    // rebuild it on the transition instead of waiting for an unrelated one.
    if (foreground != wasForeground && sshScreenLockClosure != null) {
      setState(() {});
    }
    if (foreground) {
      sshForegroundWaiter?.complete(true);
      sshForegroundWaiter = null;
      if (session && terminalRemote) {
        resizeRestoredTerminal();
        unawaited(refreshSshNotificationStatus());
      }
      if (tab == 0) refresh();
      if (tab == 0 && infoTab == 0) refreshDevice();
      if (tab == 0 && infoTab == 3) loadConnections();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    terminalLineSyncTimer?.cancel();
    connectionStaleTimer?.cancel();
    terminalEvents?.cancel();
    appsChannel.setMethodCallHandler(null);
    sshForegroundWaiter?.complete(false);
    sshForegroundWaiter = null;
    rootRevision.dispose();
    terminalInputFocus.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    try {
      final raw = await native.invokeMethod<String>('snapshot');
      final data = jsonDecode(raw!) as Map<String, dynamic>;
      if (!mounted) return;
      final kernel = data['kernel'];
      if (trafficSource != kernel['source']) tracker.reset();
      trafficSource = kernel['source'];
      tracker.sample(
        kernel['elapsed'],
        (kernel['interfaces'] as List).cast<Map<String, dynamic>>(),
      );
      setState(() {
        snapshot = data;
        error = '';
        updated = DateTime.now();
        if (data['rootError'] is String) {
          rootProblem = 'Root 采集会话已结束，请手动重新授权。';
        } else if (data['root'] == true) {
          rootProblem = '';
        }
      });
      rootRevision.value++;
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      loading = false;
    }
  }

  void notice(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void setGranting(bool value) {
    if (!mounted) return;
    setState(() => granting = value);
    rootRevision.value++;
  }

  Future<void> restoreRoot() async {
    try {
      final raw = await native.invokeMethod<String>('rootAuto');
      final result = jsonDecode(raw!) as Map<String, dynamic>;
      if (!mounted) return;
      if (result['attempted'] == true && result['root'] != true) {
        setState(() => rootProblem = 'Root 授权未完成，可点击顶部右侧的状态图标重试。');
      }
      if (result['root'] == true) await refresh();
    } catch (_) {
      if (mounted) setState(() => rootProblem = 'Root 授权未完成，可点击顶部右侧的状态图标重试。');
      notice('Root 自动授权未成功，可点击顶部右侧的状态图标重试');
    } finally {
      setGranting(false);
    }
  }

  Future<void> authorize() async {
    if (!mounted || granting || root) return;
    setGranting(true);
    try {
      final result = jsonDecode((await native.invokeMethod<String>('root'))!);
      if (!mounted) return;
      final granted = result['root'] == true;
      setState(() => rootProblem = granted ? '' : 'Root 授权未完成，可稍后手动重试。');
      notice(granted ? 'Root 已授权' : rootProblem);
      await refresh();
    } catch (_) {
      if (!mounted) return;
      setState(() => rootProblem = 'Root 授权未完成，可稍后手动重试。');
      notice(rootProblem);
    } finally {
      setGranting(false);
    }
  }

  /// A compact, in-place Root notice instead of a card that pushes the live
  /// traffic readings below the fold.
  Widget rootStatusRow() {
    final warning = CtosColors.of(context).warning;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, size: 20, color: warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              granting
                  ? '正在等待 Root 授权结果。'
                  : rootProblem.isNotEmpty
                  ? rootProblem
                  : '完整接口计数和连接信息需要 Root 权限，请点击顶部右侧的状态图标授权。',
              style: TextStyle(color: warning, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> loadConnections() async {
    if (connectionState.loading) return;
    setState(() => connectionState = connectionState.beginRefresh());
    try {
      final result = Map<String, dynamic>.from(
        jsonDecode((await native.invokeMethod<String>('connections'))!) as Map,
      );
      final report = ConnectionReport.parse(
        result['output'] as String? ?? '',
        apps: Map<String, dynamic>.from(result['apps'] as Map? ?? const {}),
      );
      if (mounted) {
        connectionStaleTimer?.cancel();
        setState(() {
          connectionState = connectionState.received(result, DateTime.now());
          connectionReport = report;
        });
        connectionStaleTimer = Timer(connectionFreshness, () {
          if (mounted) {
            setState(() => connectionState = connectionState.markExpired());
          }
        });
      }
    } catch (e) {
      if (mounted)
        setState(() => connectionState = connectionState.failed(e.toString()));
    }
  }

  Future<void> refreshDevice() async {
    if (deviceLoading) return;
    setState(() => deviceLoading = true);
    try {
      final raw = await native.invokeMethod<String>('deviceSnapshot');
      if (mounted)
        setState(() {
          deviceSnapshot = DeviceSnapshot.fromJson(raw!);
          deviceError = '';
        });
    } catch (e) {
      if (mounted) setState(() => deviceError = e.toString());
    } finally {
      if (mounted) setState(() => deviceLoading = false);
    }
  }

  Future<void> startTerminal(bool privileged) async {
    if (session || terminalBusy || (privileged && !root)) return;
    cancelTerminalLineSync(resetTracker: true);
    terminalHistory.reset();
    setState(() {
      terminalBusy = true;
      terminalPendingEntry = privileged ? 'root' : 'app';
      terminalShortcutsExpanded = true;
      sshScreenLockClosure = null;
    });
    try {
      terminal.write('\r\n── ${privileged ? 'Root PTY' : '应用 Shell'} ──\r\n');
      await native.invokeMethod<String>('terminalStart', {
        'root': privileged,
        'columns': terminal.viewWidth,
        'rows': terminal.viewHeight,
      });
    } catch (e) {
      notice(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          terminalBusy = false;
          terminalPendingEntry = null;
        });
      }
    }
  }

  Future<void> stopTerminal() async {
    if (!session || terminalBusy) return;
    cancelTerminalLineSync(resetTracker: true);
    terminalInputFocus.unfocus();
    final generation = terminalGeneration;
    setState(() => terminalBusy = true);
    try {
      await terminalWriteTail;
      await native.invokeMethod('terminalStop', {'generation': generation});
      if (mounted && terminalGeneration == generation) {
        terminal.write(terminalEventDecoder.retire(generation));
        setState(() {
          session = false;
          terminalMode = '未连接';
        });
      }
    } catch (e) {
      notice(e.toString());
    } finally {
      if (mounted) setState(() => terminalBusy = false);
    }
  }

  Future<void> startPasswordSsh({TerminalStateEvent? reconnectFrom}) async {
    if (session || terminalBusy || !foreground) return;
    bool currentTarget() =>
        reconnectFrom == null ||
        identical(sshScreenLockClosure, reconnectFrom) &&
            terminalGeneration == reconnectFrom.generation;
    if (!currentTarget()) return;
    terminalInputFocus.unfocus();
    setState(() {
      terminalBusy = true;
      terminalPendingEntry = 'ssh';
    });
    try {
      try {
        final api = SshPasswordApi();
        var enabled = await api.notificationsEnabled();
        if (!enabled && !sshNotificationPermissionRequested) {
          sshNotificationPermissionRequested = true;
          enabled = await api.requestNotifications();
          if (mounted && !foreground) {
            sshForegroundWaiter ??= Completer<bool>();
            if (!await sshForegroundWaiter!.future) return;
          }
        }
        if (!mounted) return;
        setState(() => sshNotificationsEnabled = enabled);
      } on MissingPluginException {
        // Older hosts can still use the existing foreground connection flow.
      } on PlatformException {
        if (mounted) setState(() => sshNotificationsEnabled = false);
      } on FormatException {
        if (mounted) setState(() => sshNotificationsEnabled = false);
      }
      if (!mounted || session || !foreground || !currentTarget()) return;
      await showPasswordSshConnect(
        context,
        columns: terminal.viewWidth.clamp(1, 4096).toInt(),
        rows: terminal.viewHeight.clamp(1, 4096).toInt(),
        reconnect: reconnectFrom?.reconnect,
        connectOnOpen:
            reconnectFrom?.reconnect?.mode == SshReconnectMode.key ||
            reconnectFrom?.reconnect?.mode == SshReconnectMode.config,
        canOpen: () => mounted && !session && foreground && currentTarget(),
      );
    } finally {
      if (mounted) {
        setState(() {
          terminalBusy = false;
          terminalPendingEntry = null;
        });
      }
    }
  }

  Future<void> refreshSshNotificationStatus() async {
    try {
      final enabled = await SshPasswordApi().notificationsEnabled();
      if (mounted && session && terminalRemote) {
        setState(() => sshNotificationsEnabled = enabled);
      }
    } on MissingPluginException {
      // Retain the last known permission state on an older host.
    } on PlatformException {
      if (mounted && session && terminalRemote) {
        setState(() => sshNotificationsEnabled = false);
      }
    } on FormatException {
      if (mounted && session && terminalRemote) {
        setState(() => sshNotificationsEnabled = false);
      }
    }
  }

  Future<void> resizeTerminal(int columns, int rows) async {
    final generation = terminalGeneration;
    try {
      await native.invokeMethod('terminalResize', {
        'generation': generation,
        'columns': columns,
        'rows': rows,
      });
    } catch (e) {
      if (mounted && session && terminalGeneration == generation) {
        notice(e.toString());
      }
    }
  }

  void sendTerminal(String text) {
    if (!session || terminalBusy || text.isEmpty) return;
    final generation = terminalGeneration;
    final revision = terminalInputRevision;
    terminalWriteTail = terminalWriteTail.then((_) async {
      if (!session ||
          generation != terminalGeneration ||
          revision != terminalInputRevision)
        return;
      try {
        await native.invokeMethod('terminalWrite', {
          'generation': generation,
          'text': text,
        });
      } catch (e) {
        if (mounted && session && terminalGeneration == generation) {
          notice(e.toString());
        }
      }
    });
  }

  void sendTerminalInput(String text) {
    if (text.contains('\r') || text.contains('\n')) {
      if (!terminalRemote) {
        terminalHistory.record(
          terminalInputKey.currentState?.visibleText ?? '',
        );
      }
      cancelTerminalLineSync(resetTracker: true);
    } else if (session) {
      terminalLineTracker.captureBeforeInput(terminal);
      if (terminalLineSyncPending) {
        terminalLineLastInputAt = DateTime.now();
      }
    }
    sendTerminal(text);
    waitForTerminalLineWrites();
  }

  void waitForTerminalLineWrites() {
    if (!terminalLineSyncPending) return;
    terminalLineWriteReady = false;
    final generation = terminalLineSyncGeneration;
    final writeTail = terminalWriteTail;
    unawaited(
      writeTail.then((_) {
        if (!mounted ||
            generation != terminalLineSyncGeneration ||
            !identical(writeTail, terminalWriteTail)) {
          return;
        }
        terminalLineWriteReady = true;
        scheduleTerminalLineSync();
      }),
    );
  }

  void cancelTerminalLineSync({bool resetTracker = false}) {
    terminalLineSyncTimer?.cancel();
    terminalLineSyncPending = false;
    terminalLineWriteReady = false;
    terminalLineLastInputAt = null;
    terminalLineLastOutputAt = null;
    terminalLineSyncGeneration++;
    if (resetTracker) terminalLineTracker.reset();
  }

  void scheduleTerminalLineSync() {
    if (!terminalLineSyncPending || !terminalLineWriteReady) return;
    terminalLineSyncTimer?.cancel();
    terminalLineSyncTimer = Timer(
      const Duration(milliseconds: 80),
      tryTerminalLineSync,
    );
  }

  void tryTerminalLineSync() {
    if (!terminalLineSyncPending || !terminalLineWriteReady || !session) return;
    final input = terminalInputKey.currentState;
    final now = DateTime.now();
    final line = terminalLineTracker.readCurrentCommand(terminal);
    final elapsed = now.difference(terminalLineSyncStarted!);
    var lastActivity = terminalLineLastOutputAt ?? terminalLineSyncStarted!;
    if (terminalLineLastInputAt != null &&
        terminalLineLastInputAt!.isAfter(lastActivity)) {
      lastActivity = terminalLineLastInputAt!;
    }
    final stalledFor = now.difference(lastActivity);
    final recentEdit =
        terminalLineLastInputAt != null &&
        now.difference(terminalLineLastInputAt!) <
            const Duration(milliseconds: 150);
    final localText = input?.visibleText ?? terminalLineBaseline;
    final localDeletion =
        terminalLineLastInputAt != null &&
        localText.length < terminalLineBaseline.length;
    final outputAfterDeletion =
        !localDeletion ||
        (terminalLineLastOutputAt != null &&
            terminalLineLastOutputAt!.isAfter(terminalLineLastInputAt!));
    final outputQuiet =
        terminalLineLastOutputAt == null ||
        now.difference(terminalLineLastOutputAt!) >=
            Duration(milliseconds: localDeletion ? 450 : 200);
    final localSuffix = localText.startsWith(terminalLineBaseline)
        ? localText.substring(terminalLineBaseline.length)
        : '';
    if (recentEdit ||
        !outputAfterDeletion ||
        input?.isComposing == true ||
        (line != null &&
            localSuffix.isNotEmpty &&
            !line.endsWith(localSuffix))) {
      if (stalledFor < const Duration(milliseconds: 900)) {
        scheduleTerminalLineSync();
      } else {
        failTerminalLineSync();
      }
      return;
    }
    // A write acknowledgement only means the input was queued. Until the
    // PTY responds, the rendered line may still be the bare prompt.
    if (terminalLineLastOutputAt != null &&
        line != null &&
        line != terminalLineBaseline &&
        outputQuiet) {
      input?.applyShellLine(line);
      cancelTerminalLineSync();
      return;
    }
    if (localDeletion &&
        line != null &&
        line == terminalLineBaseline &&
        outputQuiet) {
      input?.applyShellLine(line);
      cancelTerminalLineSync();
      return;
    }
    if (line == terminalLineBaseline) {
      if (localText != terminalLineBaseline &&
          stalledFor >= const Duration(milliseconds: 900)) {
        failTerminalLineSync();
      } else if (elapsed >= const Duration(seconds: 3)) {
        // A no-op Tab can produce no new bytes. Keep the matching visible text.
        cancelTerminalLineSync();
      } else {
        scheduleTerminalLineSync();
      }
      return;
    }
    if (stalledFor >= const Duration(milliseconds: 900)) {
      failTerminalLineSync();
      return;
    }
    scheduleTerminalLineSync();
  }

  void failTerminalLineSync() {
    terminalInputKey.currentState?.clearLocalWithoutWrite();
    cancelTerminalLineSync(resetTracker: true);
    notice('当前命令行无法同步，请以终端显示为准');
  }

  void sendTerminalControl(String label, String sequence) {
    if (!session || terminalBusy) return;
    // EOT is interpreted by the foreground program. Preserve the draft and
    // its sent-text baseline so the next IME edit sends only its delta.
    if (label == 'Ctrl-D') {
      cancelTerminalLineSync(resetTracker: true);
      sendTerminal(sequence);
      terminalInputFocus.requestFocus();
      return;
    }
    final input = terminalInputKey.currentState;
    if (label == '↑' || label == '↓') {
      if (terminalRemote) {
        input?.prepareForShellControl(flushComposing: true);
        input?.clearLocalWithoutWrite();
        cancelTerminalLineSync(resetTracker: true);
        sendTerminal(sequence);
        terminalInputFocus.requestFocus();
        return;
      }
      if (terminalLineSyncPending) {
        notice('请等待当前补全完成');
        terminalInputFocus.requestFocus();
        return;
      }
      final command = label == '↑'
          ? terminalHistory.previous(input?.visibleText ?? '')
          : terminalHistory.next();
      if (command != null && input != null) {
        input.prepareForShellControl(flushComposing: true);
        cancelTerminalLineSync(resetTracker: true);
        terminalLineTracker.beginControl(terminal, input.visibleText);
        input.replaceFromHistory(command);
      }
      terminalInputFocus.requestFocus();
      return;
    }
    final shellEditsLine = label == 'Tab';
    input?.prepareForShellControl(flushComposing: shellEditsLine);
    if (shellEditsLine && input != null) {
      cancelTerminalLineSync();
      terminalLineBaseline = input.visibleText;
      terminalLineSyncPending = terminalLineTracker.beginControl(
        terminal,
        terminalLineBaseline,
      );
      terminalLineSyncStarted = DateTime.now();
      if (!terminalLineSyncPending) {
        input.clearLocalWithoutWrite();
        notice('当前命令行无法同步，请以终端显示为准');
      }
    } else if (!shellEditsLine) {
      cancelTerminalLineSync(resetTracker: true);
      if (label == 'Ctrl-C') terminalHistory.cancelNavigation();
    }
    sendTerminal(sequence);
    waitForTerminalLineWrites();
    terminalInputFocus.requestFocus();
  }

  void openExport({List<Map<String, dynamic>> history = const []}) {
    final items = <String, ExportDataItem>{};
    if (snapshot.isNotEmpty) {
      final kernelSource =
          snapshot['kernel']?['source']?.toString() ?? '接口来源未知';
      items['network'] = ExportDataItem(
        key: 'network',
        title: '网络快照',
        source: 'Android App API · $kernelSource',
        capturedAt: _captureTime(snapshot['time']),
        scope: '网络、接口地址、累计计数与可见路由',
        data: snapshot,
      );
    }
    if (deviceSnapshot != null) {
      final sections = deviceSnapshot!.sections.map(
        (key, value) => MapEntry(key, {
          'state': value.state,
          'source': value.source,
          'capturedAt': value.capturedAt.toIso8601String(),
          'data': value.data,
          if (value.reason != null) 'reason': value.reason,
        }),
      );
      final captured = deviceSnapshot!.sections.values
          .map((section) => section.capturedAt)
          .fold<DateTime?>(
            null,
            (latest, value) =>
                latest == null || value.isAfter(latest) ? value : latest,
          );
      items['device'] = ExportDataItem(
        key: 'device',
        title: '设备快照',
        source: 'DeviceSnapshot Android API',
        capturedAt: captured?.toLocal().toString() ?? '时间未知',
        scope: '系统、内存、电池与存储分节状态',
        data: sections,
      );
    }
    if (connectionState.hasSnapshot) {
      final connections = Map<String, dynamic>.from(connectionData)
        ..remove('apps');
      items['connections'] = ExportDataItem(
        key: 'connections',
        title: '连接快照',
        source: connectionData['source']?.toString() ?? 'Android App API',
        capturedAt: connectionState.capturedAt?.toLocal().toString() ?? '时间未知',
        scope: '当前可见 TCP / UDP 连接；不含应用图标',
        data: connections,
      );
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExportPreviewPage(
          api: const WorkbenchApi(),
          items: items,
          historyCandidates: history,
        ),
      ),
    );
  }

  String _captureTime(Object? value) => value is num
      ? DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal().toString()
      : '时间未知';

  void browseInterfaces() {
    setState(() {
      tab = 0;
      infoTab = 2;
    });
    refresh();
  }

  void selectTab(int value) {
    setState(() => tab = value);
    if (value == 0) refresh();
    if (value == 0 && infoTab == 0) refreshDevice();
    if (value == 0 && infoTab == 3) loadConnections();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final colors = Theme.of(context).colorScheme;
    return HomeExitGuard(
      routeObserver: widget.exitRouteObserver,
      entry: tab,
      builder: (context, exitPrompt) => Scaffold(
        floatingActionButton: exitPrompt,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        appBar: AppBar(
          backgroundColor: CtosColors.of(context).surface,
          scrolledUnderElevation: 0,
          toolbarHeight: 52,
          titleSpacing: 20,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Text('ctOS', style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          actions: [
            IconButton(
              key: const Key('root-status-info'),
              tooltip: rootStatus,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              color: root && !granting
                  ? colors.primary
                  : CtosColors.of(context).warning,
              icon: const Icon(Icons.info_outline, size: 22),
              onPressed: showRootStatus,
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Row(
            children: [
              if (wide)
                NavigationRail(
                  key: const Key('observatory-navigation-rail'),
                  selectedIndex: tab,
                  onDestinationSelected: selectTab,
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      selectedIcon: Icon(Icons.dashboard),
                      label: Text('概览'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view),
                      label: Text('工作台'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.terminal),
                      selectedIcon: Icon(Icons.terminal),
                      label: Text('终端'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings),
                      label: Text('设置'),
                    ),
                  ],
                ),
              Expanded(
                key: const ValueKey('observatory-content'),
                child: Column(
                  children: [
                    if (error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 20,
                              color: colors.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                error,
                                style: TextStyle(color: colors.error),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: IndexedStack(
                        index: tab,
                        children: [
                          readingColumn(
                            key: const Key('overview-reading-column'),
                            builder: (padding) => overviewPage(
                              padding: padding.copyWith(top: 16),
                            ),
                          ),
                          WorkbenchPage(
                            active: tab == 1,
                            onExportHistory: (records) =>
                                openExport(history: records),
                            onBrowseInterfaces: browseInterfaces,
                          ),
                          terminalPage(),
                          SettingsPage(
                            onExport:
                                snapshot.isEmpty &&
                                    deviceSnapshot == null &&
                                    !connectionState.hasSnapshot
                                ? null
                                : openExport,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar:
            wide || (tab == 2 && MediaQuery.viewInsetsOf(context).bottom > 0)
            ? null
            : NavigationBar(
                labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
                animationDuration: CtosTheme.duration(context),
                selectedIndex: tab,
                onDestinationSelected: selectTab,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard),
                    label: '概览',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view),
                    label: '工作台',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.terminal),
                    selectedIcon: Icon(Icons.terminal),
                    label: '终端',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings),
                    label: '设置',
                  ),
                ],
              ),
      ),
    );
  }

  void showRootStatus() {
    showDialog<void>(
      context: context,
      builder: (context) => ValueListenableBuilder<int>(
        valueListenable: rootRevision,
        builder: (context, _, _) => rootStatusDialog(context),
      ),
    );
  }

  Widget rootStatusDialog(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      elevation: 2,
      backgroundColor: theme.colorScheme.surface,
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
      title: Row(
        children: [
          Icon(Icons.hub_outlined, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: DefaultTextStyle(
              style: theme.textTheme.titleMedium!,
              child: const AppVersionLabel(),
            ),
          ),
          const CloseButton(),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(height: 1),
            const SizedBox(height: 16),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 12,
              overflowSpacing: 12,
              children: [
                Text(rootStatus, style: theme.textTheme.titleMedium),
                FilledButton(
                  onPressed: granting || root ? null : authorize,
                  child: Text(
                    granting
                        ? '授权中…'
                        : root
                        ? '已授权'
                        : '授权 Root',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The readable column is at most 840 dp. Its side margin belongs to the
  /// page content, so a page applies the padding exactly once instead of
  /// stacking a column margin over its own list inset.
  Widget readingColumn({
    required Key key,
    required Widget Function(EdgeInsets padding) builder,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final inColumn = width > 880;
      final horizontal = inColumn ? 0.0 : (width < 360 ? 16.0 : 20.0);
      final padding = EdgeInsets.fromLTRB(horizontal, 24, horizontal, 32);
      // Keep one stable widget path at every width so resizing preserves the
      // page state (drafts, scroll offsets and live PTY identity).
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: inColumn ? 840 : width),
          child: KeyedSubtree(key: key, child: builder(padding)),
        ),
      );
    },
  );

  Widget card(
    Widget child, {
    EdgeInsetsGeometry padding = const EdgeInsets.all(20),
  }) => Card(
    child: Padding(padding: padding, child: child),
  );

  Widget heading(String title) => CtosPageHeading(title: title);

  Widget overviewHeader() {
    final system = deviceSnapshot?['system'];
    final memory = deviceSnapshot?['memory'];
    final battery = deviceSnapshot?['battery'];
    final availableMemory = memory?.available == true
        ? memory?.data['availableBytes'] as num?
        : null;
    final totalMemory = memory?.available == true
        ? memory?.data['totalBytes'] as num?
        : null;
    final batteryPercent = battery?.available == true
        ? battery?.data['percent'] as num?
        : null;
    final deviceName = system?.available == true
        ? '${system!.data['manufacturer']} ${system.data['model']}'
        : system == null
        ? '设备信息读取中'
        : '设备信息${system.stateLabel}';
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            (constraints.maxWidth >= 600 &&
                MediaQuery.textScalerOf(context).scale(14) < 21) ||
            (constraints.maxWidth >= 320 &&
                MediaQuery.textScalerOf(context).scale(14) <= 18.2);
        final metrics = [
          overviewMetric(
            '可用内存',
            deviceBytes(availableMemory),
            Icons.memory_outlined,
            contextLabel: totalMemory == null
                ? memory?.stateLabel ?? '待读取'
                : '总容量 ${deviceBytes(totalMemory)}',
            fraction:
                availableMemory != null &&
                    totalMemory != null &&
                    totalMemory > 0
                ? availableMemory / totalMemory
                : null,
          ),
          overviewMetric(
            '电池电量',
            batteryPercent == null
                ? '—'
                : '${batteryPercent.toStringAsFixed(0)}%',
            Icons.battery_std_outlined,
            contextLabel: battery?.available == true
                ? '${switch (battery?.data['status']) {
                    2 => '充电中',
                    3 => '放电中',
                    4 => '未充电',
                    5 => '已充满',
                    _ => '充电状态未知',
                  }}${battery?.data['temperatureC'] == null ? '' : ' · ${battery?.data['temperatureC']} °C'}'
                : '${battery?.stateLabel ?? '待读取'}${battery?.reason == null ? '' : ' · ${battery?.reason}'}',
            fraction: batteryPercent == null ? null : batteryPercent / 100,
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(deviceName, style: Theme.of(context).textTheme.headlineLarge),
            if (deviceError.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                deviceError,
                style: TextStyle(color: CtosColors.of(context).warning),
              ),
            ],
            const SizedBox(height: 16),
            if (columns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: metrics[0]),
                  const SizedBox(width: 12),
                  Expanded(child: metrics[1]),
                ],
              )
            else
              ...metrics,
            const SizedBox(height: 8),
            informationSelector(),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  String clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';

  Widget overviewMetric(
    String label,
    String value,
    IconData icon, {
    required String contextLabel,
    double? fraction,
  }) {
    final colors = Theme.of(context).colorScheme;
    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.onSurfaceVariant, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            key: Key('overview-metric-$label'),
            style: Theme.of(context).textTheme.headlineLarge
                ?.merge(CtosTheme.numeric)
                .copyWith(color: colors.primary),
          ),
          const SizedBox(height: 10),
          if (fraction != null) ...[
            LinearProgressIndicator(
              value: fraction.clamp(0, 1),
              minHeight: 3,
              borderRadius: BorderRadius.circular(2),
              color: colors.primary,
              backgroundColor: colors.outlineVariant,
            ),
            const SizedBox(height: 8),
          ],
          Text(contextLabel, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      padding: const EdgeInsets.all(16),
    );
  }

  Widget informationSelector() {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<int>(
        key: const Key('overview-category-selector'),
        expandedInsets: EdgeInsets.zero,
        showSelectedIcon: false,
        style: ButtonStyle(
          animationDuration: CtosTheme.duration(context),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 12),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.primary.withValues(alpha: .16)
                : colors.surfaceContainerHighest.withValues(alpha: .35),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.primary
                : colors.onSurfaceVariant,
          ),
        ),
        segments: const [
          ButtonSegment(value: 0, label: Text('设备')),
          ButtonSegment(value: 1, label: Text('网络')),
          ButtonSegment(value: 2, label: Text('接口')),
          ButtonSegment(value: 3, label: Text('连接')),
        ],
        selected: {infoTab},
        onSelectionChanged: (selection) {
          final value = selection.first;
          setState(() => infoTab = value);
          if (value == 0) refreshDevice();
          if (value == 1 || value == 2) refresh();
          if (value == 3) loadConnections();
        },
      ),
    );
  }

  Widget appManagerEntry() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          key: const Key('overview-app-manager'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          leading: Icon(Icons.apps_outlined, color: colors.primary),
          title: const Text('应用管理'),
          subtitle: const Text('查看当前用户应用、检查 APK 并安装或卸载'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AppManagerPage(),
            ),
          ),
        ),
      ),
    );
  }

  Widget overviewPage({required EdgeInsets padding}) => IndexedStack(
    index: infoTab,
    children: [
      DevicePage(
        snapshot: deviceSnapshot,
        loading: deviceLoading,
        error: deviceError,
        leading: [overviewHeader(), appManagerEntry()],
        padding: padding,
        onRefresh: () async {
          await Future.wait([refresh(), refreshDevice()]);
        },
      ),
      networkOverview(padding),
      interfacePage(padding),
      connectionsPage(padding),
    ],
  );

  Future<void> chooseTrafficInterface(
    List<String> names,
    String current,
  ) async {
    final options = [current, ...names.where((name) => name != current)];
    var filter = '';
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(480, MediaQuery.sizeOf(context).height * .6),
            ),
            child: StatefulBuilder(
              builder: (context, update) {
                final matches = options
                    .where((name) => name.toLowerCase().contains(filter))
                    .toList();
                return ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: '搜索网络接口',
                      ),
                      onChanged: (value) =>
                          update(() => filter = value.trim().toLowerCase()),
                    ),
                    const SizedBox(height: 8),
                    if (matches.isEmpty) const ListTile(title: Text('没有匹配的接口')),
                    for (final name in matches)
                      ListTile(
                        key: ValueKey(name),
                        selected: name == current,
                        title: Text(name),
                        trailing: name == current
                            ? const Icon(Icons.check)
                            : null,
                        onTap: () => Navigator.pop(context, name),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (!interfaces.any((item) => item['name'] == choice)) {
      notice('该接口已不可用，请重新选择');
      return;
    }
    setState(() => selected = choice);
  }

  Widget networkOverview(EdgeInsets padding) {
    final names = interfaces.map((i) => i['name'] as String).toList();
    final active = networks
        .where((network) => network['default'] == true)
        .map((network) => network['interface'] as String?)
        .where((name) => names.contains(name))
        .firstOrNull;
    final name = names.contains(selected)
        ? selected
        : (active ?? (names.isEmpty ? '' : names.first));
    final rate = tracker.rates[name];
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        key: const PageStorageKey('network-scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: [
          overviewHeader(),
          heading('网络概览'),
          if (!root) rootStatusRow(),
          card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '实时流量',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (names.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => chooseTrafficInterface(names, name),
                        iconAlignment: IconAlignment.end,
                        icon: const Icon(Icons.expand_more),
                        label: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
                if (updated != null)
                  Text(
                    '采集于 ${clock(updated!)} · ${snapshot['kernel']?['source'] ?? '未知来源'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final receive = metric(
                      '↓ RECEIVE',
                      rate == null ? '—' : '${bytes(rate.rx)}/s',
                      colors.primary,
                    );
                    final transmit = metric(
                      '↑ TRANSMIT',
                      rate == null ? '—' : '${bytes(rate.tx)}/s',
                      colors.secondary,
                    );
                    return constraints.maxWidth < 360 ||
                            MediaQuery.textScalerOf(context).scale(14) > 20
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              receive,
                              const SizedBox(height: 20),
                              transmit,
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: receive),
                              const SizedBox(width: 12),
                              Expanded(child: transmit),
                            ],
                          );
                  },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 100,
                  width: double.infinity,
                  child: (tracker.history[name]?.length ?? 0) < 2
                      ? Center(
                          child: Text(
                            '等待连续采样，随后显示流量趋势',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        )
                      : CustomPaint(
                          painter: TrafficChart(
                            List.of(tracker.history[name] ?? []),
                            incomingColor: colors.primary,
                            outgoingColor: colors.secondary,
                            gridColor: colors.outlineVariant.withValues(
                              alpha: .4,
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                Text(
                  '每 2 秒采样 · 最近 60 点 · 接口独立计数，VPN 不重复合计',
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          for (final network in networks)
            networkCard(Map<String, dynamic>.from(network)),
        ],
      ),
    );
  }

  Widget metric(String label, String value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: color,
                letterSpacing: .8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        value,
        style: CtosTheme.numeric.copyWith(
          fontSize: 30,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    ],
  );

  Widget networkCard(Map<String, dynamic> network) => card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              network['vpn'] == true ? Icons.shield_outlined : Icons.wifi,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    '${network['transport']} / ${network['interface']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (network['default'] == true)
                    Text(
                      '默认网络',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        keyValue('IP', (network['addresses'] as List).join('\n')),
        keyValue('DNS', (network['dns'] as List).join('\n')),
        keyValue(
          '状态',
          '${network['validated'] == true ? '已验证' : '未验证'} · ${network['metered'] == true ? '计费网络' : '非计费'}',
        ),
        keyValue(
          'Private DNS',
          network['privateDns'] == true
              ? '${network['privateDnsName'] ?? '自动'}'
              : '未启用',
        ),
        ExpansionTile(
          key: PageStorageKey(
            'network-route-expansion-${network['interface']}',
          ),
          tilePadding: EdgeInsets.zero,
          title: const Text('路由', style: TextStyle(fontSize: 13)),
          children: [
            SelectableText(
              (network['routes'] as List).join('\n'),
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget keyValue(String key, String value) =>
      CtosDataField(label: key, value: value);

  Widget interfacePage(EdgeInsets padding) {
    final filtered = interfaces
        .where((i) => jsonEncode(i).toLowerCase().contains(query.toLowerCase()))
        .toList();
    final colors = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('interfaces-scroll'),
      padding: padding,
      children: [
        overviewHeader(),
        heading('网络接口'),
        TextField(
          onChanged: (value) => setState(() => query = value),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: '检索接口、IP 或状态',
          ),
        ),
        const SizedBox(height: 16),
        if (interfaces.isEmpty)
          Text(
            '当前权限无法读取接口计数。请点击顶部右侧的状态图标授权。',
            style: TextStyle(color: colors.onSurfaceVariant),
          )
        else if (filtered.isEmpty)
          Text('没有匹配的接口', style: TextStyle(color: colors.onSurfaceVariant))
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var index = 0; index < filtered.length; index++) ...[
                  if (index > 0) const Divider(height: 1),
                  interfaceRow(filtered[index]),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        card(
          ExpansionTile(
            key: const PageStorageKey('all-interface-routes-expansion'),
            tilePadding: EdgeInsets.zero,
            title: const Text('所有路由表'),
            children: [
              SelectableText(
                key: const PageStorageKey('interface-routes-text'),
                snapshot['kernel']?['routes'] ?? '',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// One continuous row per interface: name and link state first, addresses
  /// second, then the full selectable counters.
  Widget interfaceRow(Map<String, dynamic> item) {
    final colors = Theme.of(context).colorScheme;
    final addresses = (item['addresses'] as List).join('\n');
    return ExpansionTile(
      key: PageStorageKey('interface-${item['name']}'),
      shape: const Border(),
      collapsedShape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      title: Row(
        children: [
          Expanded(
            child: Text(
              item['name'],
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${item['state'] ?? 'UNKNOWN'}',
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          addresses.isEmpty ? '无地址' : addresses,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
      children: [
        keyValue(
          '链路',
          '${item['state'] ?? 'UNKNOWN'} · ↓ ${bytes(item['rx'])}  ↑ ${bytes(item['tx'])}',
        ),
        keyValue('地址', addresses),
        keyValue('MTU', '${item['mtu'] ?? '—'}'),
        keyValue(
          '收 / 发包',
          '${counter(item['rxPackets'])} / ${counter(item['txPackets'])}',
        ),
        keyValue(
          '收 / 发错误',
          '${counter(item['rxErrors'])} / ${counter(item['txErrors'])}',
        ),
        keyValue(
          '收 / 发丢包',
          '${counter(item['rxDrops'])} / ${counter(item['txDrops'])}',
        ),
        Text(
          '累计值随接口或系统重置，不代表今日流量。',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => openInterfaceDiagnostic(item['name'] as String),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: const Text('诊断此接口'),
          ),
        ),
      ],
    );
  }

  void openInterfaceDiagnostic(String interfaceName) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScriptPage(
          script: WorkbenchScript.interfaceDiagnostic(),
          api: const WorkbenchApi(),
          initialParameters: {'interface_name': interfaceName},
          lockedParameters: const {'interface_name'},
        ),
      ),
    );
  }

  Widget connectionsPage(EdgeInsets padding) {
    final raw = (connectionData['output'] ?? '') as String;
    final report = connectionReport;
    final hasSnapshot = connectionState.hasSnapshot;
    final stale = connectionState.isStaleAt(DateTime.now());
    final captured = connectionState.capturedAt;
    final filtered = report.search(connectionQuery);
    final stateText = !hasSnapshot
        ? null
        : connectionState.loading
        ? '正在刷新 · 暂显示上次结果'
        : connectionState.error != null
        ? '刷新失败 · 显示上次结果'
        : stale
        ? '旧快照 · 请刷新确认当前连接'
        : connectionState.partial
        ? '部分结果 · 当前权限受限'
        : null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stateColor =
        connectionState.partial || stale || connectionState.error != null
        ? CtosColors.of(context).warning
        : colors.onSurfaceVariant;
    return ListView(
      key: const PageStorageKey('connections-scroll'),
      padding: padding,
      children: [
        overviewHeader(),
        heading('连接检索'),
        TextField(
          onChanged: (value) => setState(() => connectionQuery = value),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'IP、端口、状态、UID 或包名',
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (hasSnapshot)
                    Text(
                      '${report.entries.length} 条连接${connectionQuery.trim().isEmpty ? '' : ' · ${filtered.length} 条匹配'}',
                      style: theme.textTheme.titleSmall,
                    ),
                  if (captured != null)
                    Text(
                      '采集于 ${clock(captured)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (hasSnapshot)
              IconButton(
                tooltip: '原始输出',
                icon: const Icon(Icons.code),
                onPressed: () => showConnectionOutput(raw, captured),
              ),
            IconButton(
              onPressed: connectionState.loading ? null : loadConnections,
              tooltip: '刷新连接',
              icon: connectionState.loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        if (stateText != null || report.diagnostics.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              [
                if (stateText != null) stateText,
                if (report.diagnostics.isNotEmpty)
                  '${report.diagnostics.length} 行采集提示，详见原始输出',
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: stateColor),
            ),
          ),
        if (connectionState.error != null)
          ExpansionTile(
            key: const PageStorageKey('connection-error-expansion'),
            tilePadding: EdgeInsets.zero,
            title: const Text('错误详情'),
            children: [
              SelectableText(
                connectionState.error!,
                key: const PageStorageKey('connection-error-text'),
              ),
            ],
          ),
        const SizedBox(height: 8),
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: .3),
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  connectionState.error != null
                      ? Icons.error_outline
                      : Icons.manage_search_outlined,
                  color: stateColor,
                ),
                const SizedBox(height: 12),
                Text(
                  !hasSnapshot
                      ? connectionState.loading
                            ? '正在读取连接…'
                            : connectionState.error == null
                            ? '尚未读取连接'
                            : '读取连接失败，请重试'
                      : report.entries.isEmpty
                      ? report.diagnostics.isNotEmpty
                            ? '采集未返回可解析的连接，请查看原始输出'
                            : '此快照没有可见连接'
                      : '此快照没有匹配的连接；刷新可检查新连接',
                ),
              ],
            ),
          ),
        for (final entry in filtered) connectionCard(entry),
      ],
    );
  }

  void showConnectionOutput(String raw, DateTime? captured) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            leading: const CloseButton(),
            title: const Text('原始输出'),
          ),
          body: SafeArea(
            child: SelectionArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (captured != null) Text('采集于 ${clock(captured)} · 未筛选'),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Text(
                        raw.isEmpty ? '原始输出为空' : raw,
                        key: const Key('connection-raw-text'),
                        softWrap: false,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget connectionCard(ConnectionEntry entry) {
    final colors = Theme.of(context).colorScheme;
    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                entry.protocol.toUpperCase(),
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              Text(entry.state),
              if (entry.uid != null)
                Text(
                  entry.apps.isEmpty
                      ? 'UID ${entry.uid} · 未映射应用'
                      : 'UID ${entry.uid}',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SelectableText(
            '本地  ${entry.local}',
            style: CtosTheme.numeric.copyWith(fontSize: 14),
          ),
          const SizedBox(height: 8),
          SelectableText(
            '远端  ${entry.peer}',
            style: CtosTheme.numeric.copyWith(
              fontSize: 14,
              color: colors.onSurfaceVariant,
            ),
          ),
          if (entry.apps.isNotEmpty) ...[
            const Divider(),
            appIdentity(entry.apps.first),
            if (entry.apps.length > 1)
              ExpansionTile(
                key: PageStorageKey(
                  'connection-apps-${entry.uid}-${entry.local}-${entry.peer}',
                ),
                tilePadding: EdgeInsets.zero,
                title: Text('同一 UID 的其他 ${entry.apps.length - 1} 个包'),
                children: entry.apps.skip(1).map(appIdentity).toList(),
              ),
          ] else if (entry.owner != null) ...[
            const SizedBox(height: 12),
            Text(
              entry.owner!,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
          if (entry.recvQueue != 0 || entry.sendQueue != 0) ...[
            const SizedBox(height: 12),
            Text(
              '接收队列 ${entry.recvQueue} · 发送队列 ${entry.sendQueue}',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget appIdentity(AppIdentity app) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: app.iconBytes == null
              ? SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.apps,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              : Image.memory(
                  app.iconBytes!,
                  width: 36,
                  height: 36,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                app.displayName.isEmpty ? app.packageName : app.displayName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              SelectableText(
                app.detail,
                key: PageStorageKey(
                  'app-detail-${app.packageName}-${app.detail}',
                ),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  void openTerminalOutput() {
    final output = terminalOutputSnapshot(terminal);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TerminalOutputPage(output: output),
      ),
    );
  }

  Widget terminalPage() {
    if (!session) {
      final colors = Theme.of(context).colorScheme;
      final warning = CtosColors.of(context).warning;
      return readingColumn(
        key: const Key('terminal-picker-reading-column'),
        builder: (padding) => ListView(
          key: const PageStorageKey('terminal-picker-scroll'),
          padding: padding,
          children: [
            const CtosPageHeading(title: '选择终端会话'),
            if (sshScreenLockClosure case final closure?) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lock_clock_outlined,
                            size: 20,
                            color: warning,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              '已因锁屏断开',
                              key: Key('ssh-screen-lock-status'),
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '重新连接需要解锁秘密库，并重新核验连接信息。',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      if (closure.reconnect != null) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          key: const Key('ssh-reconnect'),
                          onPressed: terminalBusy || !foreground
                              ? null
                              : () => unawaited(
                                  startPasswordSsh(reconnectFrom: closure),
                                ),
                          icon: const Icon(Icons.refresh),
                          label: const Text('重新连接'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  sessionEntry(
                    key: const Key('terminal-app-entry'),
                    entry: 'app',
                    icon: Icons.terminal,
                    title: '应用 Shell',
                    subtitle: '以应用权限运行本地 Shell',
                    available: true,
                    onTap: () => startTerminal(false),
                  ),
                  const Divider(height: 1),
                  sessionEntry(
                    key: const Key('terminal-root-entry'),
                    entry: 'root',
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Root PTY',
                    subtitle: root
                        ? '以已授权的 Root 权限运行'
                        : 'Root 未连接，请点击顶部右侧的状态图标授权',
                    available: root,
                    onTap: () => startTerminal(true),
                  ),
                  const Divider(height: 1),
                  sessionEntry(
                    key: const Key('terminal-ssh-entry'),
                    entry: 'ssh',
                    icon: Icons.computer_outlined,
                    title: 'SSH 连接',
                    subtitle: '连接远端主机，密码仅用于本次连接',
                    available: true,
                    onTap: () => startPasswordSsh(),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final colors = Theme.of(context).colorScheme;
    final terminalTheme = CtosTheme.terminalFor(context);
    return Column(
      children: [
        if (terminalRemote && sshNotificationsEnabled == false)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.notifications_off_outlined,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '通知未开启，无法从通知停止；请在此关闭会话。',
                    key: const Key('ssh-notifications-unavailable'),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (!keyboard)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Row(
              children: [
                Icon(
                  terminalRemote ? Icons.computer_outlined : Icons.terminal,
                  size: 18,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    terminalMode,
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              IconButton(
                key: const Key('terminal-shortcuts-toggle'),
                onPressed: () => setState(
                  () => terminalShortcutsExpanded = !terminalShortcutsExpanded,
                ),
                tooltip: terminalShortcutsExpanded ? '收起快捷键' : '展开快捷键',
                icon: Icon(
                  terminalShortcutsExpanded
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_alt_outlined,
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: terminalBusy ? null : stopTerminal,
                child: const Text('换用'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: openTerminalOutput,
                child: const Text('选择输出'),
              ),
              IconButton(
                onPressed: terminalBusy ? null : stopTerminal,
                tooltip: '关闭会话',
                icon: const Icon(Icons.stop_circle_outlined),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: terminalTheme.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            padding: const EdgeInsets.all(8),
            child: TerminalView(
              terminal,
              key: const Key('terminal-output-view'),
              readOnly: true,
              theme: terminalTheme,
              textStyle: const TerminalStyle(fontSize: 14),
              autofocus: false,
            ),
          ),
        ),
        if (terminalShortcutsExpanded)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                for (final entry in {
                  'Ctrl-C': '\x03',
                  'Ctrl-D': '\x04',
                  'Tab': '\t',
                  'Esc': '\x1b',
                  '↑': '\x1b[A',
                  '↓': '\x1b[B',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: TextButton(
                      key: Key('terminal-shortcut-${entry.key}'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: terminalBusy
                          ? null
                          : () => sendTerminalControl(entry.key, entry.value),
                      child: Text(entry.key),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: TerminalCommandInput(
            key: terminalInputKey,
            onWrite: sendTerminalInput,
            focusNode: terminalInputFocus,
          ),
        ),
      ],
    );
  }

  /// One row in the session list: a shared icon slot, the entry's own trailing
  /// state and the busy progress in place of that trailing slot.
  Widget sessionEntry({
    required Key key,
    required String entry,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool available,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    final enabled = available && !terminalBusy;
    return ListTile(
      key: key,
      enabled: enabled,
      leading: SizedBox(
        width: 32,
        child: Center(
          child: Icon(
            icon,
            size: 24,
            color: available ? colors.primary : colors.onSurfaceVariant,
          ),
        ),
      ),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, color: colors.onSurface),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(subtitle, style: TextStyle(color: colors.onSurfaceVariant)),
      ),
      trailing: terminalBusy && terminalPendingEntry == entry
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              available ? Icons.arrow_forward : Icons.lock_outline,
              color: available
                  ? colors.onSurfaceVariant
                  : CtosColors.of(context).warning,
            ),
      onTap: enabled ? onTap : null,
    );
  }

  String counter(dynamic value) => value is num && value >= 0 ? '$value' : '—';
}

class TrafficChart extends CustomPainter {
  TrafficChart(
    this.points, {
    required this.incomingColor,
    required this.outgoingColor,
    required this.gridColor,
  });
  final List<TrafficRate> points;
  final Color incomingColor;
  final Color outgoingColor;
  final Color gridColor;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (points.length < 2) return;
    final maxValue = points.fold<double>(
      1,
      (m, p) => math.max(m, math.max(p.rx, p.tx)),
    );
    for (final incoming in [true, false]) {
      final path = Path();
      for (var i = 0; i < points.length; i++) {
        final x = size.width * i / (points.length - 1);
        final y =
            size.height -
            (incoming ? points[i].rx : points[i].tx) /
                maxValue *
                (size.height - 5);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = incoming ? incomingColor : outgoingColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(TrafficChart oldDelegate) => true;
}
