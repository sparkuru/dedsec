import 'package:flutter/material.dart';

import '../ui/ctos_theme.dart';

/// Shared spacing for SSH pages. The reading column itself is capped at 840 dp;
/// narrow screens keep 16 dp side margins and wider ones use 20 dp.
EdgeInsets sshPagePadding(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final horizontal = width < 600 ? 16.0 : 20.0;
  return EdgeInsets.fromLTRB(horizontal, 16, horizontal, 32);
}

/// Keep dialogs inside narrow screens without shrinking their content.
EdgeInsets sshDialogInsetPadding(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return EdgeInsets.symmetric(horizontal: width < 600 ? 16 : 40, vertical: 24);
}

/// A section title that sits outside its group, optionally with an action.
class SshSectionHeader extends StatelessWidget {
  const SshSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.titleLarge),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: theme.textTheme.bodySmall),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 420 ||
              MediaQuery.textScalerOf(context).scale(14) > 20;
          if (trailing == null) return heading;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: trailing,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: heading),
              const SizedBox(width: 12),
              trailing!,
            ],
          );
        },
      ),
    );
  }
}

/// A rounded surface that groups related rows with hairlines between them.
class SshGroup extends StatelessWidget {
  const SshGroup({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: CtosShapes.groupRadius,
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0)
                Divider(
                  height: 12,
                  thickness: 1,
                  color: scheme.outlineVariant.withValues(alpha: .6),
                ),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

enum SshNoticeTone { info, success, warning, error }

/// An inline status line. Errors and warnings are announced as live regions.
class SshNotice extends StatelessWidget {
  const SshNotice({
    super.key,
    required this.message,
    this.tone = SshNoticeTone.info,
    this.action,
  });

  final String message;
  final SshNoticeTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final warning = CtosColors.of(context).warning;
    final (foreground, background, border, icon) = switch (tone) {
      SshNoticeTone.error => (
        scheme.error,
        scheme.errorContainer.withValues(alpha: .28),
        scheme.error.withValues(alpha: .45),
        Icons.error_outline,
      ),
      SshNoticeTone.warning => (
        warning,
        warning.withValues(alpha: .12),
        warning.withValues(alpha: .4),
        Icons.warning_amber_outlined,
      ),
      SshNoticeTone.success => (
        scheme.primary,
        scheme.primaryContainer.withValues(alpha: .24),
        scheme.primary.withValues(alpha: .45),
        Icons.check_circle_outline,
      ),
      SshNoticeTone.info => (
        scheme.onSurfaceVariant,
        scheme.surfaceContainerHighest,
        scheme.outlineVariant,
        Icons.info_outline,
      ),
    };
    final announced =
        tone == SshNoticeTone.error || tone == SshNoticeTone.warning;
    return Semantics(
      liveRegion: announced,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: CtosShapes.controlRadius,
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: foreground),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
            ),
            if (action != null) ...[const SizedBox(width: 8), action!],
          ],
        ),
      ),
    );
  }
}

/// A fully selectable, wrapping fingerprint with an optional caption.
class SshFingerprint extends StatelessWidget {
  const SshFingerprint({
    super.key,
    required this.value,
    this.label,
    this.valueKey,
    this.color,
  });

  final String value;
  final String? label;
  final Key? valueKey;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(label!, style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
        ],
        SelectableText(
          value,
          key: valueKey,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: color,
            fontFamily: 'monospace',
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

/// Label above a wrapping value, used for long paths and endpoints.
class SshMetaRow extends StatelessWidget {
  const SshMetaRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelMedium),
        const SizedBox(height: 2),
        SelectableText(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
