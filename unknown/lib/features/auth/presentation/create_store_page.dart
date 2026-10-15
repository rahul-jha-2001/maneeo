import 'package:flutter/material.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
import 'package:unknown/features/auth/presentation/widgets/store_type_sheet.dart';

const storeNameInputKey = ValueKey('store-name-input');
const storeTypeSelectorKey = ValueKey('store-type-selector');
const submitCreateStoreButtonKey = ValueKey('submit-create-store');

class CreateStorePage extends StatefulWidget {
  const CreateStorePage({
    super.key,
    required this.nameController,
    required this.selectedType,
    required this.isSubmitting,
    required this.onTypeChanged,
    required this.onSubmit,
  });

  final TextEditingController nameController;
  final StoreType? selectedType;
  final bool isSubmitting;
  final ValueChanged<StoreType> onTypeChanged;
  final VoidCallback onSubmit;

  @override
  State<CreateStorePage> createState() => _CreateStorePageState();
}

class _CreateStorePageState extends State<CreateStorePage> {
  @override
  void initState() {
    super.initState();
    widget.nameController.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.nameController.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        widget.nameController.text.trim().isNotEmpty &&
        widget.selectedType != null &&
        !widget.isSubmitting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tell us about your store',
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          'You can change operational details later.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 28),
        TextField(
          key: storeNameInputKey,
          controller: widget.nameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Store name',
            helperText: 'This name appears in the app and on bills.',
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton(
          key: storeTypeSelectorKey,
          onPressed: widget.isSubmitting
              ? null
              : () async {
                  final selected = await showStoreTypeSheet(
                    context,
                    selected: widget.selectedType,
                  );
                  if (selected != null) widget.onTypeChanged(selected);
                },
          child: Row(
            children: [
              const Icon(Icons.category_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(widget.selectedType?.label ?? 'Choose store type'),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          key: submitCreateStoreButtonKey,
          onPressed: canSubmit ? widget.onSubmit : null,
          child: Text(widget.isSubmitting ? 'Creating…' : 'Create store'),
        ),
      ],
    );
  }
}
