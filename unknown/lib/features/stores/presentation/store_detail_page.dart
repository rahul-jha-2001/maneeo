import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:unknown/features/scanner/presentation/camera_disclosure_gate.dart';
import 'package:uuid/uuid.dart';

const storeDetailUpiVpaKey = ValueKey('store-detail-upi-vpa');
const storeDetailUpiNameKey = ValueKey('store-detail-upi-name');
const storeDetailSaveUpiKey = ValueKey('store-detail-save-upi');
const storeDetailScanQrKey = ValueKey('store-detail-scan-qr');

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

  @override
  void initState() {
    super.initState();
    _vpaController = TextEditingController();
    _nameController = TextEditingController();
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
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final vpa = _vpaController.text.trim();
    final name = _nameController.text.trim();

    if (vpa.isEmpty && name.isNotEmpty) {
      setState(() => _error = 'UPI ID is required');
      return;
    }
    if (name.isEmpty && vpa.isNotEmpty) {
      setState(() => _error = 'Payee Name is required');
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
          .showSnackBar(const SnackBar(content: Text('UPI settings saved')));
    } on VersionConflictException {
      _idempotencyKey = null;
      try {
        final latest = await repo.getProfile();
        if (!mounted) return;
        setState(() {
          _profile = latest;
          _vpaController.text = latest.upiVpa ?? '';
          _nameController.text = latest.upiPayeeName ?? '';
          _error = 'Payment profile was modified elsewhere. Reloaded.';
        });
      } catch (_) {
        if (mounted) {
          setState(() => _error = 'Profile version conflict. Please retry.');
        }
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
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
          const SnackBar(content: Text('Could not read UPI details from QR')),
        );
      }
      return;
    }
    setState(() {
      _vpaController.text = pa!;
      if (pn != null && pn.isNotEmpty) _nameController.text = pn;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                const _SectionTitle('Store info'),
                const SizedBox(height: 10),
                _InfoRow(
                  label: 'Store ID',
                  value: widget.selectedStore.storeId,
                ),
                const SizedBox(height: 28),
                const _SectionTitle('Payment (UPI)'),
                const SizedBox(height: 10),
                Text(
                  'Set your business UPI ID and payee name so customers can pay via dynamic QR codes. You can also scan your existing payment QR box to auto-fill these details.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.mutedInk,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: storeDetailUpiVpaKey,
                  controller: _vpaController,
                  decoration: const InputDecoration(
                    labelText: 'UPI ID (VPA)',
                    hintText: 'e.g. store@icici or mobile@upi',
                    prefixIcon: Icon(Icons.alternate_email),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: storeDetailUpiNameKey,
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Store / Payee Name',
                    hintText: 'e.g. Sharma Supermarket',
                    prefixIcon: Icon(Icons.store),
                    border: OutlineInputBorder(),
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
                        label: const Text('Scan QR'),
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
                            : const Text('Save UPI'),
                      ),
                    ),
                  ],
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
              title: const Text('Scan payment QR'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Expanded(
              child: CameraDisclosureGate(
                purpose: 'scan a payment QR code',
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
