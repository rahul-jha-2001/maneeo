import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/join_code.dart';
import 'package:unknown/features/auth/domain/store_type.dart';

const createStoreOptionKey = ValueKey('option-create-store');
const joinStoreOptionKey = ValueKey('option-join-store');
const storeNameInputKey = ValueKey('store-name-input');
const submitCreateStoreButtonKey = ValueKey('submit-create-store');
const joinCodeInputKey = ValueKey('join-code-input');
const submitJoinCodeButtonKey = ValueKey('submit-join-code');

class StoreActionPage extends ConsumerStatefulWidget {
  const StoreActionPage({super.key});

  @override
  ConsumerState<StoreActionPage> createState() => _StoreActionPageState();
}

class _StoreActionPageState extends ConsumerState<StoreActionPage> {
  var _selectedAction = 0; // 0: Create Store, 1: Join Store
  final _storeNameController = TextEditingController();
  final _joinCodeController = TextEditingController();

  @override
  void dispose() {
    _storeNameController.dispose();
    _joinCodeController.dispose();
    super.dispose();
  }

  void _submitCreate() {
    final name = _storeNameController.text.trim();
    if (name.isEmpty) return;
    ref
        .read(sessionControllerProvider.notifier)
        .createStore(name, StoreType.generalRetail);
  }

  void _submitJoin() {
    final code = _joinCodeController.text.trim();
    if (code.isEmpty) return;
    ref.read(sessionControllerProvider.notifier).submitAccessRequest(code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sessionState = ref.watch(sessionControllerProvider);
    final isSubmitting =
        sessionState is SessionNeedsStoreAction && sessionState.isSubmitting;
    final errorMessage = sessionState is SessionNeedsStoreAction
        ? sessionState.error?.message
        : null;

    final userName = sessionState is SessionNeedsStoreAction
        ? sessionState.user.displayName
        : '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Store Access'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign Out',
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.store_mall_directory_rounded,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    userName.isNotEmpty ? 'Welcome, $userName!' : 'Welcome!',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You can start your own store as owner, or join an existing store with a join code.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(
                        value: 0,
                        label: Text('Create Store', key: createStoreOptionKey),
                        icon: Icon(Icons.add_business_outlined),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('Join Store', key: joinStoreOptionKey),
                        icon: Icon(Icons.group_add_outlined),
                      ),
                    ],
                    selected: {_selectedAction},
                    onSelectionChanged: (selected) {
                      setState(() => _selectedAction = selected.first);
                    },
                  ),
                  const SizedBox(height: 24),
                  if (errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              errorMessage,
                              style: TextStyle(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_selectedAction == 0) ...[
                    // Create Store Section
                    TextField(
                      key: storeNameInputKey,
                      controller: _storeNameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Store Name',
                        hintText: 'e.g. Rahul Kirana Store',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      onSubmitted: (_) => _submitCreate(),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      key: submitCreateStoreButtonKey,
                      onPressed: isSubmitting ? null : _submitCreate,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text(
                              'Create Store',
                              style: TextStyle(fontSize: 16),
                            ),
                    ),
                  ] else ...[
                    // Join Store Section
                    TextField(
                      key: joinCodeInputKey,
                      controller: _joinCodeController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Store Join Code',
                        hintText: 'e.g. 7K3M9Q',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.pin_outlined),
                        helperText:
                            'Enter the 6-character code given by store owner',
                      ),
                      onChanged: (val) {
                        final norm = normalizeJoinCode(val);
                        if (norm != val) {
                          _joinCodeController.value = TextEditingValue(
                            text: norm,
                            selection: TextSelection.collapsed(
                              offset: norm.length,
                            ),
                          );
                        }
                      },
                      onSubmitted: (_) => _submitJoin(),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      key: submitJoinCodeButtonKey,
                      onPressed: isSubmitting ? null : _submitJoin,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text(
                              'Request Access',
                              style: TextStyle(fontSize: 16),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
