import 'package:flutter/material.dart';

import '../app_info.dart';

IconData categoryIcon(String category) {
  switch (category) {
    case 'Coding':
      return Icons.code_rounded;
    case 'Browsing':
      return Icons.language_rounded;
    case 'Communication':
      return Icons.chat_bubble_outline_rounded;
    case 'Entertainment':
      return Icons.play_circle_outline_rounded;
    case 'Productivity':
      return Icons.edit_note_rounded;
    default:
      return Icons.apps_rounded;
  }
}

/// Rounded surface used for every card.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.5)),
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Rounded square with the app's first letter, tinted by category colour.
class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, required this.app, required this.color, this.size = 38});
  final String app;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = displayName(app);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
        ),
      ),
    );
  }
}
