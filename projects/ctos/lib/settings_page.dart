import 'package:flutter/material.dart';
import 'about_page.dart';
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
    const rowPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 8);
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final controller = CtosThemeScope.maybeOf(context);
    final mode = controller?.mode ?? ThemeMode.system;
    final following = mode == ThemeMode.system;
    final systemDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final disabledColor = theme.colorScheme.onSurface.withValues(alpha: .38);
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
            children: [
              SwitchListTile(
                key: const Key('theme-follow-system'),
                secondary: const Icon(Icons.brightness_auto_outlined),
                title: const Text('跟随系统'),
                value: following,
                onChanged: controller == null
                    ? null
                    : (follow) => controller.setMode(
                        follow
                            ? ThemeMode.system
                            : systemDark
                            ? ThemeMode.dark
                            : ThemeMode.light,
                      ),
              ),
              SwitchListTile(
                key: const Key('theme-dark-mode'),
                secondary: Icon(
                  Icons.dark_mode_outlined,
                  color: following ? disabledColor : null,
                ),
                title: Text(
                  '深色模式',
                  style: following ? TextStyle(color: disabledColor) : null,
                ),
                value: following ? systemDark : mode == ThemeMode.dark,
                onChanged: following || controller == null
                    ? null
                    : (dark) => controller.setMode(
                        dark ? ThemeMode.dark : ThemeMode.light,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('通用', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          CtosGroupedList(
            children: [
              ListTile(
                contentPadding: rowPadding,
                subtitleTextStyle: subtitleStyle,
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
                contentPadding: rowPadding,
                subtitleTextStyle: subtitleStyle,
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
              ListTile(
                contentPadding: rowPadding,
                subtitleTextStyle: subtitleStyle,
                leading: const Icon(Icons.info_outline),
                title: const Text('关于'),
                subtitle: const Text('ctOS 版本与检查更新'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AboutCtosPage(),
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
