import 'package:flutter/material.dart';

class DraftAttentionSheet extends StatelessWidget {
  const DraftAttentionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Text('Draft needs attention'),
    );
  }
}
