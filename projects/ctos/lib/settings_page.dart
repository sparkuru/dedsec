import 'package:flutter/material.dart';
import 'secrets/settings_page.dart';
import 'ui/ctos_components.dart';
import 'ui/theme_preference.dart';
import 'workbench/controls.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.onExport});

  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = CtosThemeScope.maybeOf(context);
    final mode =
        controller?.mode ??
        (theme.brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light);
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        key: const PageStorageKey('settings-scroll'),
        padding: workbenchPadding(constraints.maxWidth),
        children: [
          Text('设置', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 24),
          Text('外观', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          CtosGroupedList(
            children: [_ThemeChoices(mode: mode, controller: controller)],
          ),
          const SizedBox(height: 24),
          Text('数据与安全', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          CtosGroupedList(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.all(20),
                leading: const Icon(Icons.ios_share),
                title: const Text('数据导出'),
                subtitle: Text(
                  onExport == null ? '暂无可导出的快照' : '选择设备、网络和连接快照，预览后保存',
                ),
                trailing: const Icon(Icons.chevron_right),
                enabled: onExport != null,
                onTap: onExport,
              ),
              ListTile(
                contentPadding: const EdgeInsets.all(20),
                leading: const Icon(Icons.security_outlined),
                title: const Text('安全'),
                subtitle: const Text('秘密库、主口令、快捷解锁与加密备份'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SecretVaultSettingsPage(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeChoices extends StatelessWidget {
  const _ThemeChoices({required this.mode, required this.controller});

  final ThemeMode mode;
  final CtosThemeController? controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final owner = controller;
    final choices = [
      _ThemeChoice(
        key: const Key('theme-choice-light'),
        icon: Icons.light_mode_outlined,
        title: '浅色',
        selected: mode == ThemeMode.light,
        onTap: owner == null ? null : () => owner.setMode(ThemeMode.light),
      ),
      _ThemeChoice(
        key: const Key('theme-choice-dark'),
        icon: Icons.dark_mode_outlined,
        title: '深色',
        selected: mode == ThemeMode.dark,
        onTap: owner == null ? null : () => owner.setMode(ThemeMode.dark),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
        final stacked =
            constraints.maxWidth < 360 ||
            (largeText && constraints.maxWidth < 560);
        if (stacked) {
          return Column(
            children: [
              choices[0],
              Divider(
                height: 1,
                thickness: .5,
                indent: 56,
                color: theme.dividerTheme.color,
              ),
              choices[1],
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: choices[0]),
            SizedBox(
              height: 40,
              child: VerticalDivider(
                width: 1,
                thickness: .5,
                color: theme.dividerTheme.color,
              ),
            ),
            Expanded(child: choices[1]),
          ],
        );
      },
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    super.key,
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon),
      title: Text(title),
      enabled: onTap != null,
      selected: selected,
      trailing: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        color: selected
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
