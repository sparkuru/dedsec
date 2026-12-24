import 'package:flutter/material.dart';
import 'api.dart';
import 'controls.dart';

class FileStoreCard extends StatelessWidget {
  const FileStoreCard({super.key, required this.api});
  final WorkbenchApi api;

  Future<void> manage(BuildContext context) async {
    try {
      final info = await api.filesInfo();
      if (!context.mounted) return;
      final clear = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('工具临时文件'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('清理会删除 App 内的导入副本和工具输出；已保存到外部的文件及 HFTP 共享库不受影响。'),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.folder_outlined,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('App 私有临时目录')),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '已使用 ${((info['bytes'] as num) / 1024 / 1024).toStringAsFixed(1)} MiB · 总容量 128 MiB',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            WorkbenchActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('返回'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: const Text('清理'),
                ),
              ],
            ),
          ],
        ),
      );
      if (clear == true) {
        await api.clearFiles();
        if (context.mounted)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('工具临时文件已清理')));
      }
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('文件管理失败：$error')));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.folder_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      title: const Text('工具临时文件'),
      subtitle: const Text('查看空间与清理 App 内副本'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => manage(context),
    ),
  );
}
