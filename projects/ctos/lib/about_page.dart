import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_version.dart';
import 'ui/ctos_components.dart';

typedef CtosRelease = ({String version, int code});

final _assetPattern = RegExp(
  r'^ctos-v(0|[1-9][0-9]{0,6})\.(0|[1-9][0-9]?)\.([0-9])-([1-9][0-9]{0,9})\.apk$',
);
CtosRelease? latestStable(List<dynamic> releases) {
  CtosRelease? best;
  for (final release in releases) {
    if (release case {
      'draft': false,
      'prerelease': false,
      'assets': List assets,
    }) {
      for (final asset in assets) {
        if (asset case {'state': 'uploaded', 'name': String name}) {
          final match = _assetPattern.firstMatch(name);
          if (match == null) continue;
          final code = int.parse(match[4]!);
          final expected =
              int.parse(match[1]!) * 1000 +
              int.parse(match[2]!) * 10 +
              int.parse(match[3]!);
          if (code == expected &&
              code <= 2100000000 &&
              code > (best?.code ?? 0)) {
            best = (
              version: name.substring('ctos-v'.length, name.length - 4),
              code: code,
            );
          }
        }
      }
    }
  }
  return best;
}

class RateLimited implements Exception {}

Future<CtosRelease?> checkGithub() async {
  final client = HttpClient()..userAgent = 'ctOS-Android';
  Future<CtosRelease?> fetch() async {
    final request = await client.getUrl(
      Uri.https('api.github.com', '/repos/sparkuru/dedsec/releases/latest'),
    );
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode == 429 ||
        (response.statusCode == 403 &&
            response.headers.value('x-ratelimit-remaining') == '0')) {
      throw RateLimited();
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200)
      throw const HttpException('GitHub unavailable');
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 4194304) throw const FormatException();
      bytes.addAll(chunk);
    }
    final release = jsonDecode(utf8.decode(bytes));
    if (release is! Map || release['assets'] is! List)
      throw const FormatException();
    final latest = latestStable([release]);
    if (latest == null) throw const FormatException('Missing ctOS package');
    return latest;
  }

  try {
    return await fetch().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}

class AboutCtosPage extends StatefulWidget {
  const AboutCtosPage({super.key, this.check = checkGithub});
  final Future<CtosRelease?> Function() check;
  @override
  State<AboutCtosPage> createState() => _AboutCtosPageState();
}

class _AboutCtosPageState extends State<AboutCtosPage> {
  final version = AppVersion.load();
  bool busy = false;
  bool update = false;
  String? message;

  Future<void> check() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
      update = false;
    });
    var newer = false;
    String result;
    try {
      final local = await version;
      final latest = await widget.check();
      if (latest == null) {
        result = 'GitHub 暂无 ctOS 正式版';
      } else if (latest.code > local.code) {
        newer = true;
        result = '发现新版本 ${latest.version}';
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

  Future<void> open() async {
    try {
      await appChannel.invokeMethod<void>('app.openRelease');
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
                    if (update)
                      ListTile(
                        leading: const Icon(Icons.open_in_new),
                        title: const Text('查看发布页'),
                        onTap: open,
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
