import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/features/scanner/application/indian_retail_barcode_policy.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:maneeo/features/scanner/presentation/camera_disclosure_gate.dart';

typedef InventoryScannerBuilder = Widget Function(
  ValueChanged<String> onDetected,
);

final inventoryScannerBuilderProvider = Provider<InventoryScannerBuilder>((
  ref,
) {
  return (onDetected) => BarcodeScannerView(
    acceptsBarcode: acceptsIndianRetailBarcode,
    onDetected: (code) async => onDetected(code),
  );
});

class BarcodeCapturePage extends ConsumerStatefulWidget {
  const BarcodeCapturePage({this.title, super.key});

  /// Overrides the default "Scan barcode" app bar title.
  final String? title;

  @override
  ConsumerState<BarcodeCapturePage> createState() => _BarcodeCapturePageState();
}

class _BarcodeCapturePageState extends ConsumerState<BarcodeCapturePage> {
  var _handled = false;

  void _handleScan(String rawCode) {
    if (_handled) return;
    final trimmed = rawCode.trim();
    if (trimmed.isEmpty) return;
    _handled = true;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final scannerBuilder = ref.watch(inventoryScannerBuilderProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? context.l10n.inventoryScanBarcodeTitle),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        // The disclosure must appear before the system camera prompt, so it
        // gates the widget that actually starts the camera.
        child: CameraDisclosureGate(
          purpose: context.l10n.inventoryScanPurpose,
          child: scannerBuilder(_handleScan),
        ),
      ),
    );
  }
}
