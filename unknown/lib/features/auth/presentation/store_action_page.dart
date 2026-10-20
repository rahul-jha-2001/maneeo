import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/join_code.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
import 'package:unknown/features/auth/presentation/create_store_page.dart';
import 'package:unknown/features/auth/presentation/join_store_page.dart';
import 'package:unknown/features/auth/presentation/store_path_page.dart';

export 'package:unknown/features/auth/presentation/create_store_page.dart'
    show storeNameInputKey, storeTypeSelectorKey, submitCreateStoreButtonKey;
export 'package:unknown/features/auth/presentation/join_store_page.dart'
    show joinCodeInputKey, submitJoinCodeButtonKey;
export 'package:unknown/features/auth/presentation/store_path_page.dart'
    show createStoreOptionKey, joinStoreOptionKey;

enum _StoreActionView { choose, create, join }

class StoreActionPage extends ConsumerStatefulWidget {
  const StoreActionPage({super.key});

  @override
  ConsumerState<StoreActionPage> createState() => _StoreActionPageState();
}

class _StoreActionPageState extends ConsumerState<StoreActionPage> {
  var _view = _StoreActionView.choose;
  final _storeNameController = TextEditingController();
  final _joinCodeController = TextEditingController();
  StoreType? _storeType;

  @override
  void dispose() {
    _storeNameController.dispose();
    _joinCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final submitting =
        session is SessionNeedsStoreAction && session.isSubmitting;
    final error = session is SessionNeedsStoreAction ? session.error : null;

    return Scaffold(
      appBar: AppBar(
        leading: _view == _StoreActionView.choose
            ? null
            : IconButton(
                tooltip: context.l10n.authBackTooltip,
                onPressed: submitting
                    ? null
                    : () => setState(() => _view = _StoreActionView.choose),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
        actions: [
          IconButton(
            tooltip: context.l10n.authSignOutAction,
            onPressed: submitting
                ? null
                : () => ref.read(sessionControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: switch (_view) {
                      _StoreActionView.choose => StorePathPage(
                        key: const ValueKey('store-path'),
                        onCreate: () =>
                            setState(() => _view = _StoreActionView.create),
                        onJoin: () =>
                            setState(() => _view = _StoreActionView.join),
                      ),
                      _StoreActionView.create => CreateStorePage(
                        key: const ValueKey('create-store'),
                        nameController: _storeNameController,
                        selectedType: _storeType,
                        isSubmitting: submitting,
                        onTypeChanged: (value) =>
                            setState(() => _storeType = value),
                        onSubmit: () {
                          final type = _storeType;
                          if (type == null) return;
                          ref
                              .read(sessionControllerProvider.notifier)
                              .createStore(
                                _storeNameController.text.trim(),
                                type,
                              );
                        },
                      ),
                      _StoreActionView.join => JoinStorePage(
                        key: const ValueKey('join-store'),
                        controller: _joinCodeController,
                        isSubmitting: submitting,
                        onSubmit: () => ref
                            .read(sessionControllerProvider.notifier)
                            .submitAccessRequest(
                              normalizeJoinCode(_joinCodeController.text),
                            ),
                      ),
                    },
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 20),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        userMessageFor(context.l10n, error),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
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
