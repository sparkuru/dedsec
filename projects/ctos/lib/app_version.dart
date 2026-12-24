import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const appChannel = MethodChannel('ctos/native');

class AppVersion {
  const AppVersion(this.name, this.code);
  final String name;
  final int code;

  static Future<AppVersion> load() async {
    final value = await appChannel.invokeMapMethod<String, Object?>(
      'app.version',
    );
    if (value case {'name': String name, 'code': int code}) {
      return AppVersion(name, code);
    }
    throw const FormatException('Missing app version');
  }
}

class AppVersionLabel extends StatefulWidget {
  const AppVersionLabel({super.key, this.version});
  final Future<AppVersion>? version;

  @override
  State<AppVersionLabel> createState() => _AppVersionLabelState();
}

class _AppVersionLabelState extends State<AppVersionLabel> {
  late final version = widget.version ?? AppVersion.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<AppVersion>(
    future: version,
    builder: (context, snapshot) {
      final info = snapshot.data;
      return Text(
        info != null
            ? 'ctOS ${info.name} (${info.code})'
            : snapshot.hasError
            ? 'ctOS · 版本不可用'
            : 'ctOS',
      );
    },
  );
}
