import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:uuid/uuid.dart';

const upiVpaInputKey = ValueKey('upi-vpa-input');
const upiPayeeNameInputKey = ValueKey('upi-payee-name-input');
const saveUpiProfileKey = ValueKey('save-upi-profile');

Future<StorePaymentProfile?> showUpiSetupSheet({
  required BuildContext context,
  StorePaymentProfile? initialProfile,
}) {
  return showModalBottomSheet<StorePaymentProfile>(
    context: context,
    isScrollControlled: true,
    builder: (_) => UpiSetupSheet(initialProfile: initialProfile),
  );
}

class UpiSetupSheet extends ConsumerStatefulWidget {
  const UpiSetupSheet({this.initialProfile, super.key});

  final StorePaymentProfile? initialProfile;

  @override
  ConsumerState<UpiSetupSheet> createState() => _UpiSetupSheetState();
}

class _UpiSetupSheetState extends ConsumerState<UpiSetupSheet> {
  late final TextEditingController _vpaController;
  late final TextEditingController _nameController;
  String? _error;
  bool _isSaving = false;
  String? _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _vpaController = TextEditingController(
      text: widget.initialProfile?.upiVpa ?? '',
    );
    _nameController = TextEditingController(
      text: widget.initialProfile?.upiPayeeName ?? '',
    );
  }

  @override
  void dispose() {
    _vpaController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vpa = _vpaController.text.trim();
    final name = _nameController.text.trim();

    if (vpa.isEmpty && name.isNotEmpty) {
      setState(() => _error = context.l10n.billingUpiIdRequired);
      return;
    }
    if (name.isEmpty && vpa.isNotEmpty) {
      setState(() => _error = context.l10n.billingUpiPayeeRequired);
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    _idempotencyKey ??= const Uuid().v4();
    final repo = ref.read(paymentProfileRepositoryProvider);
    final expectedVer = widget.initialProfile?.version ?? 0;

    try {
      final updated = await repo.updateProfile(
        expectedVersion: expectedVer,
        upiVpa: vpa.isEmpty ? null : vpa,
        upiPayeeName: name.isEmpty ? null : name,
        idempotencyKey: _idempotencyKey!,
      );

      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } on VersionConflictException {
      _idempotencyKey = null;
      try {
        final latest = await repo.getProfile();
        if (mounted) {
          setState(() {
            _vpaController.text = latest.upiVpa ?? '';
            _nameController.text = latest.upiPayeeName ?? '';
            _error = context.l10n.billingUpiProfileReloaded;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() => _error = context.l10n.billingUpiProfileConflict);
        }
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() => _error = userMessageFor(context.l10n, e));
      }
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.billingUpiSaveFailed);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l10n.billingUpiSetupTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.billingUpiSetupIntro,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                key: upiVpaInputKey,
                controller: _vpaController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: context.l10n.billingUpiIdLabel,
                  hintText: context.l10n.billingUpiIdHint,
                  prefixIcon: const Icon(Icons.alternate_email),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: upiPayeeNameInputKey,
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: context.l10n.billingUpiPayeeLabel,
                  hintText: context.l10n.billingUpiPayeeHint,
                  prefixIcon: const Icon(Icons.store),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: saveUpiProfileKey,
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.l10n.billingUpiSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
