import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unknown/features/auth/domain/join_code.dart';

const joinCodeInputKey = ValueKey('join-code-input');
const submitJoinCodeButtonKey = ValueKey('submit-join-code');

class JoinStorePage extends StatefulWidget {
  const JoinStorePage({
    super.key,
    required this.controller,
    required this.isSubmitting,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool isSubmitting;
  final VoidCallback onSubmit;

  @override
  State<JoinStorePage> createState() => _JoinStorePageState();
}

class _JoinStorePageState extends State<JoinStorePage> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final valid = isValidJoinCode(widget.controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Enter your store code',
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          'Ask the store owner for their six-character code.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 28),
        TextField(
          key: joinCodeInputKey,
          controller: widget.controller,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(6),
          ],
          decoration: const InputDecoration(
            labelText: 'Store code',
            helperText: 'The owner must approve your request.',
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          key: submitJoinCodeButtonKey,
          onPressed: valid && !widget.isSubmitting ? widget.onSubmit : null,
          child: Text(widget.isSubmitting ? 'Requesting…' : 'Request access'),
        ),
      ],
    );
  }
}
