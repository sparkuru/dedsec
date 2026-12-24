import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_version.dart';
import 'ui/ctos_components.dart';

final _versionPattern = RegExp(r'^[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$');

int compareVersions(String a, String b) {
  if (!_versionPattern.hasMatch(a) || !_versionPattern.hasMatch(b)) {
    throw const FormatException('Unsupported version');
  }
  final left = a.split('.');
  final right = b.split('.');
  for (var i = 0; i < 3; i++) {
    final diff = int.parse(left[i]).compareTo(int.parse(right[i]));
    if (diff != 0) return diff;
  }
  return 0;
}

String? latestStable(List<dynamic> releases) {
  String? best;
  for (final release in releases) {
    if (release case {
      'draft': false,
      'prerelease': false,
      'tag_name': String tag,
    }) {
      if (!tag.startsWith('ctos-v')) continue;
      final version = tag.substring(6);
      if (_versionPattern.hasMatch(version) &&
          (best == null || compareVersions(version, best) > 0)) {
        best = version;
      }
    }
  }
  return best;
}

class RateLimited implements Exception {}

Future<String?> checkGithub() async {
  final client = HttpClient()..userAgent = 'ctOS-Android';
  Future<String?> fetch() async {
    String? latest;
    for (var page = 1; page <= 10; page++) {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/sparkuru/dedsec/releases', {
          'per_page': '100',
          'page': '$page',
        }),
      );
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode == 429 ||
          (response.statusCode == 403 &&
              response.headers.value('x-ratelimit-remaining') == '0')) {
        throw RateLimited();
      }
      if (response.statusCode != 200)
        throw const HttpException('GitHub unavailable');
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 4194304)
          throw const FormatException();
        bytes.addAll(chunk);
      }
      final rows = jsonDecode(utf8.decode(bytes));
      if (rows is! List) throw const FormatException();
      final candidate = latestStable(rows);
      if (candidate != null &&
          (latest == null || compareVersions(candidate, latest) > 0)) {
        latest = candidate;
      }
      if (rows.length < 100) return latest;
    }
    throw const FormatException('Incomplete release list');
  }

  try {
    return await fetch().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}

class AboutCtosPage extends StatefulWidget {
  const AboutCtosPage({super.key, this.check = checkGithub});
  final Future<String?> Function() check;
  @override
  State<AboutCtosPage> createState() => _AboutCtosPageState();
}

class _AboutCtosPageState extends State<AboutCtosPage> {
  final version = AppVersion.load();
  bool busy = false;
  String? update;
  String? message;

  Future<void> check() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
      update = null;
    });
    String? newer;
    String result;
    try {
      final local = await version;
      final latest = await widget.check();
      if (latest == null) {
        result = 'GitHub 暂无 ctOS 正式版';
      } else if (compareVersions(latest, local.name) > 0) {
        newer = latest;
        result = '发现新版本 $latest';
      } else {
        result = '当前已是最新版本';
      }
    } on RateLimited {
      result = 'GitHub 请求次数受限，请稍后重试';
    } on TimeoutException {
      result = '检查超时，请稍后重试';
    } on IOException {
      result = '无法连接 GitHub，请检查网络后重试';
    } catch (_) {
      result = '无法核对版本，请稍后重试';
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      update = newer;
      message = result;
    });
  }

  Future<void> open(String tag) async {
    try {
      await appChannel.invokeMethod<void>('app.openRelease', 'ctos-v$tag');
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法打开发布页，请检查浏览器设置')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: SafeArea(
        child: Center(
          child: CtosReadingColumn(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 24),
                Icon(
                  Icons.hub_outlined,
                  size: 48,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Center(
                  child: DefaultTextStyle(
                    style: theme.textTheme.titleLarge!,
                    child: AppVersionLabel(version: version),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '设备观测、工作台与终端',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 32),
                CtosGroupedList(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.system_update_outlined),
                      title: Text(busy ? '正在检查…' : '检查更新'),
                      subtitle: const Text('GitHub · sparkuru/dedsec'),
                      trailing: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      onTap: busy ? null : check,
                    ),
                    if (update case final String tag)
                      ListTile(
                        leading: const Icon(Icons.open_in_new),
                        title: const Text('查看发布页'),
                        onTap: () => open(tag),
                      ),
                  ],
                ),
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Semantics(liveRegion: true, child: Text(message!)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
