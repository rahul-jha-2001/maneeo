import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/errors/error_messages.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:maneeo/features/scanner/presentation/camera_disclosure_gate.dart';
import 'package:maneeo/features/stores/presentation/whatsapp_section.dart';
import 'package:uuid/uuid.dart';

const storeDetailUpiVpaKey = ValueKey('store-detail-upi-vpa');
const storeDetailUpiNameKey = ValueKey('store-detail-upi-name');
const storeDetailSaveUpiKey = ValueKey('store-detail-save-upi');
const storeDetailScanQrKey = ValueKey('store-detail-scan-qr');
const storeDetailStockPolicyAllowKey = ValueKey(
  'store-detail-stock-policy-allow',
);
const storeDetailStockPolicyWarnKey = ValueKey(
  'store-detail-stock-policy-warn',
);
const storeDetailStockPolicyBlockKey = ValueKey(
  'store-detail-stock-policy-block',
);

/// Store detail surface. For now: basic store info + UPI payment profile
/// management, including scanning a merchant QR to pre-fill UPI details.
class StoreDetailPage extends ConsumerStatefulWidget {
  const StoreDetailPage({super.key, required this.selectedStore});

  final StoreMembershipSummary selectedStore;

  @override
  ConsumerState<StoreDetailPage> createState() => _StoreDetailPageState();
}

class _StoreDetailPageState extends ConsumerState<StoreDetailPage> {
  late final TextEditingController _vpaController;
  late final TextEditingController _nameController;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  StorePaymentProfile? _profile;
  String? _idempotencyKey;
  late StockPolicy _stockPolicy;
  bool _savingPolicy = false;
  StockPolicy? _pendingPolicyKeyTarget;
  String? _policyIdempotencyKey;

  @override
  void initState() {
    super.initState();
    _vpaController = TextEditingController();
    _nameController = TextEditingController();
    final session = ref.read(sessionControllerProvider);
    _stockPolicy =
        session is SessionReady &&
            session.selectedStore.storeId == widget.selectedStore.storeId
        ? session.selectedStore.stockPolicy
        : widget.selectedStore.stockPolicy;
    _loadProfile();
  }

  @override
  void dispose() {
    _vpaController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(paymentProfileRepositoryProvider);
      final p = await repo.getProfile();
      if (!mounted) return;
      setState(() {
        _profile = p;
        _vpaController.text = p.upiVpa ?? '';
        _nameController.text = p.upiPayeeName ?? '';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userMessageForError(context.l10n, e);
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final vpa = _vpaController.text.trim();
    final name = _nameController.text.trim();

    if (vpa.isEmpty && name.isNotEmpty) {
      setState(() => _error = context.l10n.storesUpiIdRequired);
      return;
    }
    if (name.isEmpty && vpa.isNotEmpty) {
      setState(() => _error = context.l10n.storesPayeeNameRequired);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    _idempotencyKey ??= const Uuid().v4();
    final repo = ref.read(paymentProfileRepositoryProvider);
    final expectedVer = _profile?.version ?? 0;

    try {
      final updated = await repo.updateProfile(
        expectedVersion: expectedVer,
        upiVpa: vpa.isEmpty ? null : vpa,
        upiPayeeName: name.isEmpty ? null : name,
        idempotencyKey: _idempotencyKey!,
      );
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _idempotencyKey = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.storesUpiSaved)));
    } on VersionConflictException {
      _idempotencyKey = null;
      try {
        final latest = await repo.getProfile();
        if (!mounted) return;
        setState(() {
          _profile = latest;
          _vpaController.text = latest.upiVpa ?? '';
          _nameController.text = latest.upiPayeeName ?? '';
          _error = context.l10n.storesProfileReloaded;
        });
      } catch (_) {
        if (mounted) {
          setState(() => _error = context.l10n.storesProfileConflict);
        }
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() => _error = userMessageFor(context.l10n, e));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = userMessageForError(context.l10n, e));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _scanQr() async {
    final scanned = await showDialog<String>(
      context: context,
      builder: (ctx) => _QrScanDialog(),
    );
    if (scanned == null || scanned.isEmpty) return;

    // Parse upi://pay?pa=...&pn=...
    Uri? uri;
    try {
      uri = Uri.parse(scanned);
    } catch (_) {
      uri = null;
    }
    String? pa;
    String? pn;
    if (uri != null && uri.scheme.toLowerCase() == 'upi') {
      pa = uri.queryParameters['pa'];
      pn = uri.queryParameters['pn'];
    } else {
      // Some QRs encode just the VPA; fall back to treating whole text as VPA
      if (scanned.contains('@')) pa = scanned.trim();
    }

    if (pa == null || pa.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.storesQrReadFailed)),
        );
      }
      return;
    }
    setState(() {
      _vpaController.text = pa!;
      if (pn != null && pn.isNotEmpty) _nameController.text = pn;
    });
  }

  Future<void> _selectStockPolicy(StockPolicy nextPolicy) async {
    if (_savingPolicy || nextPolicy == _stockPolicy) return;
    final previousPolicy = _stockPolicy;
    if (_pendingPolicyKeyTarget != nextPolicy) {
      _pendingPolicyKeyTarget = nextPolicy;
      _policyIdempotencyKey = const Uuid().v4();
    }
    final idempotencyKey = _policyIdempotencyKey!;

    setState(() {
      _stockPolicy = nextPolicy;
      _savingPolicy = true;
    });

    try {
      await ref
          .read(storeSettingsRepositoryProvider)
          .updateStockPolicy(
            stockPolicy: nextPolicy,
            idempotencyKey: idempotencyKey,
          );
      _policyIdempotencyKey = null;
      _pendingPolicyKeyTarget = null;
      await ref.read(sessionControllerProvider.notifier).bootstrap();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.storesStockPolicySaved)),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() => _stockPolicy = previousPolicy);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(userMessageForError(context.l10n, e)),
            backgroundColor: AppColors.error,
          ),
        );
    } finally {
      if (mounted) setState(() => _savingPolicy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.listen<SessionState>(sessionControllerProvider, (_, next) {
      if (!_savingPolicy &&
          next is SessionReady &&
          next.selectedStore.storeId == widget.selectedStore.storeId &&
          next.selectedStore.stockPolicy != _stockPolicy) {
        setState(() => _stockPolicy = next.selectedStore.stockPolicy);
      }
    });

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(widget.selectedStore.storeName),
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                _SectionTitle(context.l10n.storesInfoTitle),
                const SizedBox(height: 10),
                _InfoRow(
                  label: context.l10n.storesStoreIdLabel,
                  value: widget.selectedStore.storeId,
                ),
                const SizedBox(height: 28),
                _SectionTitle(context.l10n.storesPaymentTitle),
                const SizedBox(height: 10),
                Text(
                  context.l10n.storesPaymentIntro,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.mutedInk,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: storeDetailUpiVpaKey,
                  controller: _vpaController,
                  decoration: InputDecoration(
                    labelText: context.l10n.storesUpiIdLabel,
                    hintText: context.l10n.storesUpiIdHint,
                    prefixIcon: const Icon(Icons.alternate_email),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: storeDetailUpiNameKey,
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: context.l10n.storesPayeeNameLabel,
                    hintText: context.l10n.storesPayeeNameHint,
                    prefixIcon: const Icon(Icons.store),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: storeDetailScanQrKey,
                        onPressed: _scanQr,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(context.l10n.storesScanQr),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: storeDetailSaveUpiKey,
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(context.l10n.storesSaveUpi),
                      ),
                    ),
                  ],
                ),
                if (widget.selectedStore.isOwner) ...[
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: _SectionTitle(
                          context.l10n.storesStockPolicyTitle,
                        ),
                      ),
                      if (_savingPolicy)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Material(
                    color: AppColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.outlineSoft),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RadioGroup<StockPolicy>(
                      groupValue: _stockPolicy,
                      onChanged: (val) {
                        if (val != null) _selectStockPolicy(val);
                      },
                      child: Column(
                        children: [
                          for (final (index, option) in [
                            (
                              StockPolicy.allow,
                              storeDetailStockPolicyAllowKey,
                              context.l10n.storesStockPolicyAllow,
                            ),
                            (
                              StockPolicy.warn,
                              storeDetailStockPolicyWarnKey,
                              context.l10n.storesStockPolicyWarn,
                            ),
                            (
                              StockPolicy.block,
                              storeDetailStockPolicyBlockKey,
                              context.l10n.storesStockPolicyBlock,
                            ),
                          ].indexed) ...[
                            if (index > 0)
                              const Divider(
                                height: 1,
                                color: AppColors.outlineSoft,
                              ),
                            RadioListTile<StockPolicy>(
                              key: option.$2,
                              value: option.$1,
                              title: Text(option.$3),
                              enabled: !_savingPolicy,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                WhatsAppSection(
                  key: ValueKey(widget.selectedStore.storeId),
                  isOwner: widget.selectedStore.isOwner,
                ),
              ],
            ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: AppColors.mutedInk)),
        const SizedBox(width: 8),
        Expanded(child: Text(value, textAlign: TextAlign.end)),
      ],
    );
  }
}

class _QrScanDialog extends StatefulWidget {
  @override
  State<_QrScanDialog> createState() => _QrScanDialogState();
}

class _QrScanDialogState extends State<_QrScanDialog> {
  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: SizedBox(
        width: 320,
        height: 400,
        child: Column(
          children: [
            AppBar(
              title: Text(context.l10n.storesScanQrTitle),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: context.l10n.storesCloseTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Expanded(
              child: CameraDisclosureGate(
                purpose: context.l10n.storesScanQrPurpose,
                child: BarcodeScannerView(
                  onDetected: (v) async {
                    Navigator.of(context).pop(v);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
