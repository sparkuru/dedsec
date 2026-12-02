import 'dart:async';

import 'package:flutter/material.dart';

import 'permission_batch.dart';
import 'permission_profiles.dart';

typedef ListProfileApps = Future<List<ProfileApp>> Function();

class PermissionProfilesPage extends StatefulWidget {
  const PermissionProfilesPage({
    super.key,
    required this.listApps,
    required this.resolve,
    required this.read,
    required this.write,
    required this.stateLabel,
    this.store,
  });

  final ListProfileApps listApps;
  final ResolveProfileApp resolve;
  final ReadProfileApp read;
  final WriteProfileApp write;
  final String Function(String) stateLabel;
  final ProfileStore? store;

  @override
  State<PermissionProfilesPage> createState() => _PermissionProfilesPageState();
}

class _PermissionProfilesPageState extends State<PermissionProfilesPage> {
  late final ProfileStore _store = widget.store ?? ProfileStore();
  List<PermissionProfile> _profiles = [];
  bool _busy = true;
  bool _storeUncertain = false;
  bool _durabilityUncertain = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final stored = await _store.loadState();
      if (mounted) {
        setState(() {
          _profiles = stored.profiles;
          _storeUncertain = false;
          _durabilityUncertain = stored.durabilityUncertain;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '配置读取失败，请重试；现有数据未被覆盖。';
          _storeUncertain = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([PermissionProfile? old]) async {
    final updated = await Navigator.of(context).push<PermissionProfile>(
      MaterialPageRoute(
        builder: (_) => ProfileEditorPage(
          initial: old,
          listApps: widget.listApps,
          resolve: widget.resolve,
          read: widget.read,
          stateLabel: widget.stateLabel,
        ),
      ),
    );
    if (!mounted || updated == null) return;
    if (_profiles.any((p) => p.name == updated.name && !identical(p, old))) {
      setState(() => _error = '已有同名配置，请使用其他名称。');
      return;
    }
    final next = [..._profiles];
    if (old == null) {
      next.add(updated);
    } else {
      next[next.indexOf(old)] = updated;
    }
    await _save(next);
  }

  Future<void> _save(List<PermissionProfile> next) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _store.save(next);
      if (mounted) {
        setState(() {
          _profiles = next;
          _storeUncertain = false;
          _durabilityUncertain = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '保存配置失败，存储状态未确认，请重新读取。';
          _storeUncertain = true;
          _durabilityUncertain = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(PermissionProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除配置？'),
        content: Text('将删除“${profile.name}”，不会修改应用权限。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted)
      await _save(_profiles.where((p) => !identical(p, profile)).toList());
  }

  Future<void> _preview(PermissionProfile profile) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final preview = await prepareProfilePreview(
        profile,
        widget.resolve,
        widget.read,
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ProfilePreviewPage(
            preview: preview,
            read: widget.read,
            write: widget.write,
            stateLabel: widget.stateLabel,
          ),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _error = '无法准备配置预览，请检查配置并重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('跨应用权限配置')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('配置仅保存在此设备；创建和保存不会修改权限。每次应用前都会重新读取目标。'),
          if (_busy) const LinearProgressIndicator(),
          if (_durabilityUncertain) ...[
            const Text('上次保存的持久化状态未确认；当前读取可能来自进程缓存。请重试保存当前配置，或完全关闭应用后重新打开并核对。'),
            TextButton(
              onPressed: _busy || _storeUncertain
                  ? null
                  : () => _save(List.of(_profiles)),
              child: const Text('重试保存当前配置'),
            ),
          ],
          if (_error != null) ...[
            Text(_error!),
            TextButton(
              onPressed: _busy ? null : _load,
              child: const Text('重新读取'),
            ),
          ],
          if (!_busy && _profiles.isEmpty && _error == null)
            const Text('尚无配置。'),
          for (final profile in _profiles)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${profile.targets.length} 个应用 · ${profile.rules.length} 个操作',
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: _busy || _storeUncertain
                              ? null
                              : () => _preview(profile),
                          child: const Text('预览并应用'),
                        ),
                        TextButton(
                          onPressed: _busy || _storeUncertain
                              ? null
                              : () => _edit(profile),
                          child: const Text('编辑'),
                        ),
                        TextButton(
                          onPressed: _busy || _storeUncertain
                              ? null
                              : () => _delete(profile),
                          child: const Text('删除'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _busy || _storeUncertain ? null : () => _edit(),
            child: const Text('创建配置'),
          ),
        ],
      ),
    ),
  );
}

/// Chooses saved rules for the app already selected on its details screen.
class SelectedAppProfilePage extends StatefulWidget {
  const SelectedAppProfilePage({
    super.key,
    required this.selected,
    required this.targetLabel,
    required this.resolve,
    required this.read,
    required this.write,
    required this.stateLabel,
    this.store,
  });

  final BatchTarget selected;
  final String targetLabel;
  final ResolveProfileApp resolve;
  final ReadProfileApp read;
  final WriteProfileApp write;
  final String Function(String) stateLabel;
  final ProfileStore? store;

  @override
  State<SelectedAppProfilePage> createState() => _SelectedAppProfilePageState();
}

class _SelectedAppProfilePageState extends State<SelectedAppProfilePage> {
  late final ProfileStore _store = widget.store ?? ProfileStore();
  List<PermissionProfile> _profiles = [];
  bool _busy = true;
  bool _storeUncertain = false;
  bool _stale = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _profiles = [];
      _error = null;
    });
    try {
      final stored = await _store.loadState();
      if (mounted) {
        setState(() {
          _profiles = stored.profiles;
          _storeUncertain = stored.durabilityUncertain;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '配置读取失败，请重试；现有数据未被覆盖。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview(PermissionProfile profile) async {
    if (_busy || _stale) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final preview = await prepareSelectedAppProfilePreview(
        profile,
        widget.selected,
        widget.resolve,
        widget.read,
      );
      // A popped route can remain mounted during its exit animation. Do not
      // reopen the preview after the user has already left this chooser.
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ProfilePreviewPage(
            preview: preview,
            read: widget.read,
            write: widget.write,
            stateLabel: widget.stateLabel,
            selectedAppOnly: true,
          ),
        ),
      );
    } on SelectedProfileAppChanged {
      if (mounted) {
        setState(() {
          _stale = true;
          _error = '应用身份已变化，请返回应用详情并刷新后重试。';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '无法准备配置预览，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('选择权限配置')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.targetLabel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SelectableText(
            '${widget.selected.packageName}\n用户 ${widget.selected.userId} · UID ${widget.selected.uid}',
          ),
          const SizedBox(height: 12),
          const Text('仅将所选配置的规则应用于此应用，不会更改配置中保存的应用组。'),
          if (_busy) const LinearProgressIndicator(),
          if (_storeUncertain)
            const Text(
              '上次保存的持久化状态未确认；当前读取可能来自进程缓存。请在配置管理中重试保存，或完全关闭应用后重新打开并核对。',
            ),
          if (_error != null) ...[
            Text(_error!),
            if (_profiles.isEmpty && !_stale)
              TextButton(
                onPressed: _busy ? null : _load,
                child: const Text('重新读取'),
              ),
          ],
          if (!_busy && _profiles.isEmpty && _error == null)
            const Text('尚无配置。请先在跨应用权限配置中创建。'),
          for (final profile in _profiles)
            Card(
              child: ListTile(
                title: Text(profile.name),
                subtitle: Text('${profile.rules.length} 个操作'),
                trailing: const Icon(Icons.chevron_right),
                enabled: !_busy && !_stale,
                onTap: _busy || _stale ? null : () => _preview(profile),
              ),
            ),
        ],
      ),
    ),
  );
}

class ProfileEditorPage extends StatefulWidget {
  const ProfileEditorPage({
    super.key,
    this.initial,
    required this.listApps,
    required this.resolve,
    required this.read,
    required this.stateLabel,
  });
  final PermissionProfile? initial;
  final ListProfileApps listApps;
  final ResolveProfileApp resolve;
  final ReadProfileApp read;
  final String Function(String) stateLabel;
  @override
  State<ProfileEditorPage> createState() => _ProfileEditorPageState();
}

class _Candidate {
  _Candidate(this.operation) : states = {...operation.allowedStates};
  final BatchOperation operation;
  final Set<String> states;
}

class _ProfileEditorPageState extends State<ProfileEditorPage> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  final TextEditingController _package = TextEditingController();
  late final List<ProfileTarget> _targets = [...?widget.initial?.targets];
  late final Map<int, ProfileRule> _rules = {
    for (final rule in widget.initial?.rules ?? <ProfileRule>[])
      rule.code: rule,
  };
  Map<int, _Candidate> _candidates = {};
  List<ProfileApp>? _catalog;
  bool _busy = false;
  String? _message;
  int _revision = 0;

  @override
  void dispose() {
    _name.dispose();
    _package.dispose();
    super.dispose();
  }

  bool _contains(ProfileTarget target) => _targets.any(
    (t) => t.packageName == target.packageName && t.userId == target.userId,
  );

  bool get _hasRuleConflict => _rules.values.any((rule) {
    final candidate = _candidates[rule.code];
    return candidate != null && !rule.matches(candidate.operation);
  });
  void _setTarget(ProfileApp app, bool selected) => setState(() {
    final target = ProfileTarget(app.packageName, app.userId);
    if (selected && !_contains(target)) _targets.add(target);
    if (!selected)
      _targets.removeWhere(
        (t) => t.packageName == target.packageName && t.userId == target.userId,
      );
    _revision++;
    _candidates = {};
    _message = '应用选择已变化，请重新读取可选操作。';
  });

  Future<void> _lookup() async {
    final name = _package.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final app = await widget.resolve(name);
      if (!mounted || _package.text.trim() != name) return;
      if (app == null || app.packageName != name) {
        setState(() => _message = '未找到或无权查看该应用。');
      } else {
        _setTarget(app, true);
      }
    } catch (_) {
      if (mounted) setState(() => _message = '按包名查找失败。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadCatalog() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final apps = await widget.listApps();
      if (mounted) setState(() => _catalog = apps);
    } catch (_) {
      if (mounted) setState(() => _message = '应用列表读取失败，仍可按完整包名添加。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadOperations() async {
    if (_busy || _targets.isEmpty) return;
    final targets = [..._targets];
    final revision = _revision;
    setState(() {
      _busy = true;
      _message = null;
    });
    final candidates = <int, _Candidate>{};
    final ambiguous = <int>{};
    var failures = 0;
    for (final target in targets) {
      try {
        final app = await widget.resolve(target.packageName);
        if (app == null ||
            app.packageName != target.packageName ||
            app.userId != target.userId ||
            app.uid < 0 ||
            app.uid ~/ 100000 != app.userId) {
          failures++;
          continue;
        }
        final snapshot = await widget.read(app);
        final id = snapshot.target;
        if (snapshot.serviceError != null ||
            id.packageName != app.packageName ||
            id.userId != app.userId ||
            id.uid != app.uid ||
            id.identityToken == null ||
            id.identityToken!.trim().isEmpty ||
            snapshot.operations.map((op) => op.code).toSet().length !=
                snapshot.operations.length) {
          failures++;
          continue;
        }
        for (final op in snapshot.operations.where(
          (op) => op.allowedStates.isNotEmpty,
        )) {
          if (ambiguous.contains(op.code)) continue;
          final existing = candidates[op.code];
          if (existing == null) {
            candidates[op.code] = _Candidate(op);
          } else if (existing.operation.name != op.name ||
              existing.operation.permission != op.permission ||
              existing.operation.runtime != op.runtime) {
            ambiguous.add(op.code);
            candidates.remove(op.code);
          } else {
            existing.states.addAll(op.allowedStates);
          }
        }
      } catch (_) {
        failures++;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_revision != revision) return;
      _candidates = candidates;
      _message =
          '已读取可选操作${failures > 0 ? '；$failures 个应用未能读取' : ''}${ambiguous.isNotEmpty ? '；存在冲突的操作已排除' : ''}。';
    });
  }

  void _save() {
    try {
      final profile = PermissionProfile.fromJson(
        PermissionProfile(
          name: _name.text.trim(),
          targets: _targets,
          rules: _rules.values.toList(),
        ).toJson(),
      );
      Navigator.pop(context, profile);
    } catch (_) {
      setState(() => _message = '请填写配置名称，并至少选择一个应用和操作。');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.initial == null ? '创建配置' : '编辑配置')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _name,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: '配置名称'),
          ),
          const SizedBox(height: 16),
          const Text('选择当前用户的应用；列表可能受设备可见性限制。'),
          TextField(
            key: const Key('profile-package'),
            controller: _package,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: '完整包名'),
            onSubmitted: (_) => _lookup(),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _lookup,
            child: const Text('按完整包名添加'),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _loadCatalog,
            child: const Text('读取应用列表'),
          ),
          if (_catalog != null)
            SizedBox(
              height: 240,
              child: ListView.builder(
                itemCount: _catalog!.length,
                itemBuilder: (context, index) {
                  final app = _catalog![index];
                  return CheckboxListTile(
                    title: Text(app.label),
                    subtitle: Text(app.packageName),
                    value: _contains(
                      ProfileTarget(app.packageName, app.userId),
                    ),
                    onChanged: _busy
                        ? null
                        : (value) => _setTarget(app, value == true),
                  );
                },
              ),
            ),
          Text('已选择 ${_targets.length} 个应用'),
          for (final target in _targets)
            ListTile(
              title: Text(target.packageName),
              subtitle: Text('用户 ${target.userId}'),
              trailing: IconButton(
                tooltip: '移除 ${target.packageName}',
                icon: const Icon(Icons.close),
                onPressed: _busy
                    ? null
                    : () {
                        setState(() {
                          _targets.remove(target);
                          _revision++;
                          _candidates = {};
                        });
                      },
              ),
            ),
          OutlinedButton(
            onPressed: _busy || _targets.isEmpty ? null : _loadOperations,
            child: const Text('读取可选操作'),
          ),
          const Text('按每项选择想要的状态；未选择的操作不会修改。各应用实际支持情况将在预览中列出。'),
          for (final candidate in _candidates.values)
            _candidateWidget(candidate),
          for (final rule in _rules.values.where(
            (r) => !_candidates.containsKey(r.code),
          ))
            ListTile(
              title: Text('${rule.name} · ${widget.stateLabel(rule.mode)}'),
              subtitle: const Text('已保存的选择；当前未读取到对应操作'),
              trailing: IconButton(
                tooltip: '移除 ${rule.name}',
                onPressed: _busy
                    ? null
                    : () => setState(() => _rules.remove(rule.code)),
                icon: const Icon(Icons.close),
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null) Text(_message!),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy || _hasRuleConflict ? null : _save,
            child: const Text('保存配置'),
          ),
        ],
      ),
    ),
  );

  Widget _candidateWidget(_Candidate candidate) {
    final op = candidate.operation;
    final previous = _rules[op.code];
    final matches = previous?.matches(op) ?? false;
    final modes = {...candidate.states, if (matches) previous!.mode}.toList()
      ..sort();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(op.name, style: Theme.of(context).textTheme.titleMedium),
          if (op.permission != null) Text(op.permission!),
          if (previous != null && !matches) ...[
            Text(
              '已保存：${previous.name} · ${widget.stateLabel(previous.mode)}。操作信息与当前读取不同，请选择新状态或移除旧规则后保存。',
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() => _rules.remove(op.code)),
              child: const Text('移除冲突的旧规则'),
            ),
          ],
          DropdownButton<String>(
            key: ValueKey('profile-rule-${op.code}'),
            isExpanded: true,
            value: matches ? previous!.mode : '',
            items: [
              const DropdownMenuItem(value: '', child: Text('不修改')),
              for (final mode in modes)
                DropdownMenuItem(
                  value: mode,
                  child: Text(
                    '${widget.stateLabel(mode)}${candidate.states.contains(mode) ? '' : '（当前不可用）'}',
                  ),
                ),
            ],
            onChanged: _busy
                ? null
                : (mode) => setState(() {
                    if (mode == null || mode.isEmpty) {
                      _rules.remove(op.code);
                    } else {
                      _rules[op.code] = ProfileRule(
                        code: op.code,
                        name: op.name,
                        permission: op.permission,
                        runtime: op.runtime,
                        mode: mode,
                      );
                    }
                  }),
          ),
        ],
      ),
    );
  }
}

class ProfilePreviewPage extends StatefulWidget {
  const ProfilePreviewPage({
    super.key,
    required this.preview,
    required this.read,
    required this.write,
    required this.stateLabel,
    this.selectedAppOnly = false,
  });
  final ProfilePreview preview;
  final ReadProfileApp read;
  final WriteProfileApp write;
  final String Function(String) stateLabel;
  final bool selectedAppOnly;
  @override
  State<ProfilePreviewPage> createState() => _ProfilePreviewPageState();
}

class _ProfilePreviewPageState extends State<ProfilePreviewPage>
    with WidgetsBindingObserver {
  List<ProfileItemResult> _results = [];
  bool _started = false;
  bool _running = false;
  bool _interrupted = false;
  late bool _foreground;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _interrupted = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() {
      _foreground = state == AppLifecycleState.resumed;
      if (!_foreground && _running) _interrupted = true;
    });
  }

  Future<void> _apply() async {
    if (_running || _started || !_foreground) return;
    setState(() {
      _running = true;
      _started = true;
      _interrupted = false;
    });
    final runner = ProfileBatchRunner(
      preview: widget.preview,
      read: widget.read,
      write: widget.write,
      canContinue: () => mounted && _foreground && !_interrupted,
      onProgress: (results) {
        if (mounted) setState(() => _results = results);
      },
    );
    try {
      await runner.run();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.preview.profile;
    final available = widget.preview.targets.any(
      (t) => profile.rules.any(t.available),
    );
    return PopScope<Object?>(
      canPop: !_running,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _running) setState(() => _interrupted = true);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('预览：${profile.name}')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.selectedAppOnly) const Text('仅应用于所选应用；不会更改保存的应用组。'),
              const Text('配置按包名查找当前安装的应用，无法证明它与保存配置时是同一次安装。请核对以下本次读取的快照。'),
              const Text('修改依次执行，不会自动回滚；离开或切到后台会停止后续提交，已提交请求仍可能完成。'),
              for (final target in widget.preview.targets) ...[
                const SizedBox(height: 16),
                Text(
                  target.app?.label ?? target.target.packageName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${target.target.packageName}\n用户 ${target.target.userId}${target.app == null ? '' : ' · UID ${target.app!.uid}'}',
                ),
                if (target.error != null) Text(target.error!),
                for (final rule in profile.rules)
                  Builder(
                    builder: (context) {
                      final operation = target.operation(rule);
                      return ListTile(
                        title: Text(rule.name),
                        subtitle: Text(
                          '当前：${operation == null ? '不可读取' : widget.stateLabel(operation.state)} · 请求：${widget.stateLabel(rule.mode)}\n${target.available(rule) ? '可应用' : '不支持，将跳过'}',
                        ),
                      );
                    },
                  ),
              ],
              if (!_started)
                FilledButton(
                  onPressed: available && _foreground ? _apply : null,
                  child: const Text('应用配置'),
                ),
              if (_running) ...[
                const LinearProgressIndicator(),
                Text(_interrupted ? '已停止提交后续修改，正在等待已提交请求。' : '正在逐项处理…'),
                OutlinedButton(
                  onPressed: _interrupted
                      ? null
                      : () => setState(() => _interrupted = true),
                  child: const Text('停止后续修改'),
                ),
              ],
              if (_results.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('逐项结果', style: Theme.of(context).textTheme.titleLarge),
                const Text('结果是各应用读取时的快照；未确认的修改需要重新核对。'),
                for (final result in _results)
                  ListTile(
                    key: ValueKey(
                      'profile-result-${result.target.packageName}-${result.rule.code}',
                    ),
                    title: Text(
                      '${result.target.packageName} · ${result.rule.name}',
                    ),
                    subtitle: Text(
                      '${_outcome(result.outcome)} · 请求：${widget.stateLabel(result.rule.mode)}${result.observedState == null ? '' : ' · 读取：${widget.stateLabel(result.observedState!)}'}${result.reason == null ? '' : '\n${result.reason}'}',
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _outcome(BatchOutcome outcome) => switch (outcome) {
  BatchOutcome.pending => '未开始',
  BatchOutcome.inFlight => '已提交，结果待确认',
  BatchOutcome.provisional => '已回读，最终状态未确认',
  BatchOutcome.confirmed => '已在最终读取中确认',
  BatchOutcome.unchanged => '无需更改，已核对',
  BatchOutcome.mismatch => '状态不一致',
  BatchOutcome.uncertain => '结果未确认',
  BatchOutcome.skipped => '未执行',
};
