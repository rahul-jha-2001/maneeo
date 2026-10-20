import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:flutter/material.dart';

class DraftAttentionSheet extends StatelessWidget {
  const DraftAttentionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(context.l10n.billingDraftNeedsAttention),
    );
  }
}
