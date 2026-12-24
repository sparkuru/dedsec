import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

/// The IME keeps a small invisible prefix so deleting on an otherwise empty
/// input still produces an editing update. Shell echo remains in TerminalView.
class TerminalCommandInput extends StatefulWidget {
  const TerminalCommandInput({
    super.key,
    required this.onWrite,
    this.focusNode,
  });

  final ValueChanged<String> onWrite;
  final FocusNode? focusNode;

  @override
  TerminalCommandInputState createState() => TerminalCommandInputState();
}

class TerminalCommandInputState extends State<TerminalCommandInput> {
  static const _anchor = '\u200b\u200b';
  final _controller = TextEditingController(text: _anchor);
  bool _resetting = false;
  String _sentText = '';

  @override
  void initState() {
    super.initState();
    _controller.selection = const TextSelection.collapsed(offset: 2);
    _controller.addListener(_handleEdit);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleEdit);
    _controller.dispose();
    super.dispose();
  }

  void _handleEdit() {
    if (_resetting) return;
    final value = _controller.value;
    final hasAnchor = value.text.startsWith(_anchor);
    final anchorLength = hasAnchor ? _anchor.length : 0;
    final content = value.text.substring(anchorLength).replaceAll('\u200b', '');
    // An IME can reopen composition over text already sent to the PTY.
    // A selection/composition-only update must not erase that remote text.
    if (content.isNotEmpty && content == _sentText) return;
    var committed = content;
    if (value.composing.isValid && !value.composing.isCollapsed) {
      final start = value.composing.start - anchorLength;
      final end = value.composing.end - anchorLength;
      if (start >= 0 && end <= content.length) {
        committed = content.replaceRange(start, end, '');
      }
    }
    final hadSentText = _sentText.isNotEmpty;
    _syncShell(committed);

    // Keep IME text intact through candidate replacement. Restore the anchor
    // only when an empty field consumes it to signal a Shell backspace.
    if (content.isEmpty &&
        value.text.length < _anchor.length &&
        value.composing.isCollapsed) {
      if (!hadSentText) widget.onWrite('\x7f');
      _resetInput();
    }
  }

  void _syncShell(String text) {
    final before = _sentText.runes.toList();
    final after = text.runes.toList();
    var common = 0;
    while (common < before.length &&
        common < after.length &&
        before[common] == after[common]) {
      common++;
    }
    final deletes = List.filled(before.length - common, '\x7f').join();
    final insertion = String.fromCharCodes(after.skip(common));
    if (deletes.isNotEmpty || insertion.isNotEmpty) {
      widget.onWrite('$deletes$insertion');
    }
    _sentText = text;
  }

  void _resetInput() {
    _resetting = true;
    _controller.value = const TextEditingValue(
      text: _anchor,
      selection: TextSelection.collapsed(offset: 2),
    );
    _resetting = false;
  }

  void _submit() {
    final value = _controller.value;
    final anchorLength = value.text.startsWith(_anchor) ? _anchor.length : 0;
    _syncShell(value.text.substring(anchorLength).replaceAll('\u200b', ''));
    widget.onWrite('\r');
    _sentText = '';
    _resetInput();
  }

  /// A Shell control may change its editable line without an IME edit event.
  /// Flush visible composition when the control operates on the current line,
  /// then start a fresh local editing span for text typed afterward.
  void prepareForShellControl({required bool flushComposing}) {
    if (flushComposing) {
      final value = _controller.value;
      final anchorLength = value.text.startsWith(_anchor) ? _anchor.length : 0;
      _syncShell(value.text.substring(anchorLength).replaceAll('\u200b', ''));
      // Tab has committed this draft. Do not leave line sync waiting for
      // an IME commit that might never arrive after the shortcut.
      _controller.clearComposing();
    }
    if (!flushComposing) {
      _sentText = '';
      _resetInput();
    }
  }

  String get visibleText {
    final text = _controller.text;
    return text
        .substring(text.startsWith(_anchor) ? _anchor.length : 0)
        .replaceAll('\u200b', '');
  }

  bool get isComposing {
    final composing = _controller.value.composing;
    return composing.isValid && !composing.isCollapsed;
  }

  /// Reconcile the visible draft and PTY diff baseline without writing bytes.
  void applyShellLine(String line) {
    _sentText = line;
    _resetting = true;
    _controller.value = TextEditingValue(
      text: '$_anchor$line',
      selection: TextSelection.collapsed(offset: _anchor.length + line.length),
    );
    _resetting = false;
  }

  void clearLocalWithoutWrite() {
    _sentText = '';
    _resetInput();
  }

  /// Replace the current command through the same PTY edit path as IME text.
  void replaceFromHistory(String line) {
    _syncShell(line);
    applyShellLine(line);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '命令输入',
    child: TextField(
      key: const Key('terminal-command-input'),
      controller: _controller,
      focusNode: widget.focusNode,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.send,
      textCapitalization: TextCapitalization.none,
      autocorrect: false,
      enableSuggestions: true,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      cursorColor: Theme.of(context).colorScheme.primary,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontFamily: 'monospace',
        fontSize: 14,
        height: 1.4,
      ),
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 48,
          minHeight: 48,
        ),
        suffixIcon: IconButton(
          tooltip: '执行命令',
          onPressed: _submit,
          icon: const Icon(Icons.send),
        ),
      ),
      onEditingComplete: () {},
      onSubmitted: (_) => _submit(),
    ),
  );
}

/// Commands submitted through this PTY's sole input field.
class TerminalCommandHistory {
  TerminalCommandHistory({this.capacity = 100});

  final int capacity;
  final List<String> _commands = [];
  int? _cursor;
  String _draft = '';

  void reset() {
    _commands.clear();
    cancelNavigation();
  }

  void cancelNavigation() {
    _cursor = null;
    _draft = '';
  }

  void record(String command) {
    if (command.trim().isNotEmpty &&
        !command.contains('\n') &&
        !command.contains('\r')) {
      if (_commands.isEmpty || _commands.last != command) {
        _commands.add(command);
        if (_commands.length > capacity) _commands.removeAt(0);
      }
    }
    cancelNavigation();
  }

  String? previous(String current) {
    if (_commands.isEmpty) return null;
    _cursor ??= _commands.length;
    if (_cursor == _commands.length) _draft = current;
    if (_cursor! > 0) _cursor = _cursor! - 1;
    return _commands[_cursor!];
  }

  String? next() {
    if (_cursor == null) return null;
    if (_cursor! < _commands.length - 1) {
      _cursor = _cursor! + 1;
      return _commands[_cursor!];
    }
    _cursor = null;
    return _draft;
  }
}

/// Reads the rendered logical line at xterm's cursor, including soft wraps.
/// The terminal exposes display cells, not a semantic Shell edit buffer.
String? terminalCursorLogicalLine(Terminal terminal) {
  if (terminal.isUsingAltBuffer) return null;
  final buffer = terminal.buffer;
  final cursorRow = buffer.absoluteCursorY;
  if (cursorRow < 0 || cursorRow >= terminal.lines.length) return null;
  var first = cursorRow;
  while (first > 0 && terminal.lines[first].isWrapped) {
    first--;
  }
  var last = cursorRow;
  while (last + 1 < terminal.lines.length &&
      terminal.lines[last + 1].isWrapped) {
    last++;
  }
  final result = StringBuffer();
  for (var row = first; row <= last; row++) {
    final line = terminal.lines[row];
    if (row != last) {
      result.write(line.getText());
      continue;
    }
    var lastVisibleColumn = 0;
    for (var column = line.length - 1; column >= 0; column--) {
      final codePoint = line.getCodePoint(column);
      if (codePoint != 0 && codePoint != 32) {
        lastVisibleColumn = column + 1;
        break;
      }
    }
    final end = math.max(
      lastVisibleColumn,
      row == cursorRow ? buffer.cursorX : 0,
    );
    result.write(line.getText(0, end));
  }
  return result.toString();
}

/// Uses the displayed prompt prefix as an anchor without parsing Shell syntax.
class TerminalEditableLineTracker {
  String? _promptPrefix;

  void reset() => _promptPrefix = null;

  void captureBeforeInput(Terminal terminal) {
    _promptPrefix ??= terminalCursorLogicalLine(terminal);
  }

  bool beginControl(Terminal terminal, String visibleText) {
    final line = terminalCursorLogicalLine(terminal);
    if (line == null) return false;
    if (_promptPrefix == null || !line.startsWith(_promptPrefix!)) {
      _promptPrefix = visibleText.isNotEmpty && line.endsWith(visibleText)
          ? line.substring(0, line.length - visibleText.length)
          : line;
    }
    return true;
  }

  String? readCurrentCommand(Terminal terminal) {
    final prefix = _promptPrefix;
    final line = terminalCursorLogicalLine(terminal);
    if (prefix == null || line == null || !line.startsWith(prefix)) {
      return null;
    }
    return line.substring(prefix.length);
  }
}

String terminalOutputSnapshot(Terminal terminal) {
  final lines = <String>[];
  for (var index = 0; index < terminal.lines.length; index++) {
    final line = terminal.lines[index];
    final text = line.getText();
    if (line.isWrapped && lines.isNotEmpty) {
      lines[lines.length - 1] += text;
    } else {
      lines.add(text);
    }
  }
  while (lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }
  return lines.join('\n');
}

class TerminalOutputPage extends StatefulWidget {
  const TerminalOutputPage({super.key, required this.output});

  final String output;

  @override
  State<TerminalOutputPage> createState() => _TerminalOutputPageState();
}

class _TerminalOutputPageState extends State<TerminalOutputPage> {
  final _searchController = TextEditingController();
  bool _searchVisible = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    final closing = _searchVisible;
    setState(() {
      _searchVisible = !_searchVisible;
      if (closing) _searchController.clear();
    });
    if (closing) FocusManager.instance.primaryFocus?.unfocus();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {});
  }

  int _matchCount(String query) {
    if (query.isEmpty) return 0;
    return RegExp(
      RegExp.escape(query),
      caseSensitive: false,
    ).allMatches(widget.output).length;
  }

  TextSpan _outputSpan(ThemeData theme) {
    final query = _searchController.text;
    if (query.isEmpty) return TextSpan(text: widget.output);

    final spans = <InlineSpan>[];
    final expression = RegExp(RegExp.escape(query), caseSensitive: false);
    var offset = 0;
    for (final match in expression.allMatches(widget.output)) {
      if (match.start > offset) {
        spans.add(TextSpan(text: widget.output.substring(offset, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            backgroundColor: theme.colorScheme.primaryContainer,
            color: theme.colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
      offset = match.end;
    }
    if (spans.isEmpty) return TextSpan(text: widget.output);
    if (offset < widget.output.length) {
      spans.add(TextSpan(text: widget.output.substring(offset)));
    }
    return TextSpan(children: spans);
  }

  Future<void> _copyAll() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.output));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('复制输出失败')));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已复制全部输出')));
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text;
    final count = _matchCount(query);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('当前输出'),
        actions: [
          IconButton(
            onPressed: widget.output.isEmpty ? null : _toggleSearch,
            tooltip: _searchVisible ? '关闭搜索' : '搜索输出',
            icon: Icon(_searchVisible ? Icons.close : Icons.search),
          ),
          IconButton(
            onPressed: widget.output.isEmpty ? null : _copyAll,
            tooltip: '复制全部输出',
            icon: const Icon(Icons.copy_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            key: const Key('terminal-output-content'),
            constraints: const BoxConstraints(maxWidth: 840),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  if (MediaQuery.viewInsetsOf(context).bottom == 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.output.isEmpty
                              ? '输出快照'
                              : '输出快照 · ${widget.output.split('\n').length} 行',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  if (_searchVisible) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: TextField(
                        key: const Key('terminal-output-search'),
                        controller: _searchController,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: '搜索输出',
                          hintText: '搜索当前快照',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: _clearSearch,
                                  tooltip: '清除搜索',
                                  icon: const Icon(Icons.clear),
                                ),
                        ),
                      ),
                    ),
                    if (query.isNotEmpty)
                      Semantics(
                        liveRegion: true,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              count == 0 ? '未找到匹配' : '找到 $count 处',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                  Expanded(
                    child: widget.output.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.terminal_outlined,
                                    size: 36,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 16),
                                  const Text('暂无可选择的输出'),
                                ],
                              ),
                            ),
                          )
                        : SelectionArea(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: SizedBox(
                                width: double.infinity,
                                child: Text.rich(
                                  _outputSpan(theme),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFamily: 'monospace',
                                    fontSize: 14,
                                    height: 1.6,
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
