import 'package:flutter/material.dart';

/// The heading above a group of fields on the inventory and product forms.
///
/// One style for every section so "How is stock counted?", "Ways to sell" and
/// the receive-stock groups read as the same level, and screen readers can
/// jump between them as headings.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
