import 'dart:async';
import 'package:flutter/material.dart';
import 'app_manager/page.dart';
import 'authenticator/page.dart';
import 'workbench/api.dart';
import 'workbench/models.dart';
import 'workbench/script_page.dart';
import 'workbench/hftp_page.dart';
import 'workbench/file_store_card.dart';
import 'workbench/controls.dart';
import 'workbench/task_history_page.dart';
export 'workbench/api.dart';
export 'workbench/models.dart';
export 'workbench/script_page.dart';

class WorkbenchPage extends StatefulWidget {
  const WorkbenchPage({
    super.key,
    required this.active,
    this.onExportHistory,
    this.onBrowseInterfaces,
    this.api = const WorkbenchApi(),
  });
  final bool active;
  final ValueChanged<List<Map<String, dynamic>>>? onExportHistory;
  final VoidCallback? onBrowseInterfaces;
  final WorkbenchApi api;

  @override
  State<WorkbenchPage> createState() => _WorkbenchPageState();
}

class _WorkbenchPageState extends State<WorkbenchPage> {
  Map<String, dynamic>? catalog;
  List<WorkbenchScript> scripts = [];
  bool loading = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.active) load();
  }

  @override
  void didUpdateWidget(WorkbenchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && catalog == null) load();
    if (!widget.active && loading) _cancel('catalog');
  }

  @override
  void dispose() {
    if (loading) _cancel('catalog');
    super.dispose();
  }

  void _cancel(String id) {
    unawaited(
      widget.api.cancel(id).catchError((Object error) {
        debugPrint('Python cancel: $error');
      }),
    );
  }

  Future<void> load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final value = await widget.api.catalog();
      final entries = (value['scripts'] as List)
          .map(
            (entry) => WorkbenchScript(Map<String, dynamic>.from(entry as Map)),
          )
          .toList();
      if (mounted)
        setState(() {
          catalog = value;
          scripts = entries;
        });
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: workbenchPadding(constraints.maxWidth),
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                Text('工作台', style: Theme.of(context).textTheme.headlineMedium),
                TextButton.icon(
                  icon: const Icon(Icons.history, size: 20),
                  label: const Text('任务历史'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TaskHistoryPage(
                        api: widget.api,
                        onExportSelected: widget.onExportHistory ?? (_) {},
                        onBrowseInterfaces: widget.onBrowseInterfaces ?? () {},
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: _row(
              context,
              icon: Icons.password,
              title: 'Authenticator',
              description: '离线验证码',
              onTap: () => showAuthenticator(
                context,
                canOpen: () => mounted && widget.active,
              ),
            ),
          ),
          _heading(context, '资源管理'),
          Card(
            key: const Key('workbench-app-manager'),
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: _row(
              context,
              icon: Icons.apps_outlined,
              title: '应用管理',
              description: '查看当前用户应用、检查 APK 并安装或卸载',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AppManagerPage(),
                ),
              ),
            ),
          ),
          if (loading) ...[
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    Text(
                      '准备 Python3 环境…',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 20,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '环境暂时不可用',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SelectableText(
                      error!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    WorkbenchActions(
                      children: [
                        OutlinedButton.icon(
                          onPressed: loading ? null : load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('重试'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (scripts.any((script) => script.category == 'tools')) ...[
            _heading(context, '常用工具'),
            _group(
              context,
              scripts.where((script) => script.category == 'tools').toList(),
            ),
          ],
          if (scripts.any((script) => script.category != 'tools')) ...[
            _heading(context, '其他脚本与环境'),
            _group(
              context,
              scripts.where((script) => script.category != 'tools').toList(),
            ),
          ],
          if (catalog != null) ...[
            if (scripts.isEmpty)
              const WorkbenchNotice(
                text: '暂未发现可用工具。下拉可重新加载目录。',
                icon: Icons.inventory_2_outlined,
              ),
            _heading(context, '文件管理'),
            FileStoreCard(api: widget.api),
          ],
        ],
      ),
    ),
  );
  Widget _heading(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _group(BuildContext context, List<WorkbenchScript> entries) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var index = 0; index < entries.length; index++) ...[
          if (index > 0) const Divider(height: 1, indent: 68, endIndent: 16),
          _item(context, entries[index]),
        ],
      ],
    ),
  );

  Widget _item(BuildContext context, WorkbenchScript script) => _row(
    context,
    icon: script.icon,
    title: script.title,
    description: script.description,
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => script.id == 'tools.hftp'
            ? HftpPage(api: widget.api)
            : ScriptPage(
                script: script,
                api: widget.api,
                runtime: script.category == 'runtime' ? catalog : null,
              ),
      ),
    ),
  );

  /// One grouped navigation row shared by tools and the Authenticator entry.
  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String description,
    required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    ),
  );
}
