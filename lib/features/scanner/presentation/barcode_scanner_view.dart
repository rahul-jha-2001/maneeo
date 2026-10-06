import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:unknown/features/scanner/application/scan_gate.dart';

class BarcodeScannerView extends StatefulWidget {
  const BarcodeScannerView({
    required this.onDetected,
    this.compact = false,
    super.key,
  });

  final ValueChanged<String> onDetected;
  final bool compact;

  @override
  State<BarcodeScannerView> createState() => _BarcodeScannerViewState();
}

class _BarcodeScannerViewState extends State<BarcodeScannerView> {
  late final MobileScannerController _controller;
  final _gate = ScanGate();

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 500,
      formats: const [
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
        BarcodeFormat.code39,
        BarcodeFormat.code93,
        BarcodeFormat.codabar,
        BarcodeFormat.itf14,
        BarcodeFormat.dataMatrix,
        BarcodeFormat.qrCode,
        BarcodeFormat.dataBar,
        BarcodeFormat.dataBarExpanded,
        BarcodeFormat.dataBarLimited,
      ],
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleCapture(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && _gate.accept(value, DateTime.now().toUtc())) {
        widget.onDetected(value.trim());
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scanner = ClipRRect(
      borderRadius: BorderRadius.circular(widget.compact ? 16 : 24),
      child: MobileScanner(
        controller: _controller,
        onDetect: _handleCapture,
        tapToFocus: true,
        placeholderBuilder: (_) => const ColoredBox(
          color: Colors.black,
          child: Center(
            child: Text(
              'Requesting camera permission…',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ),
        errorBuilder: (context, error) => _ScannerError(
          permissionDenied:
              error.errorCode == MobileScannerErrorCode.permissionDenied,
          onRetry: () async {
            _gate.reset();
            await _controller.start();
          },
        ),
        overlayBuilder: (context, constraints) => IgnorePointer(
          child: Center(
            child: Container(
              width: constraints.maxWidth * 0.78,
              height: widget.compact ? 92 : constraints.maxHeight * 0.34,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.compact) {
      return SizedBox(height: 180, width: double.infinity, child: scanner);
    }
    return AspectRatio(aspectRatio: 3 / 4, child: scanner);
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.permissionDenied, required this.onRetry});

  final bool permissionDenied;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, size: 40),
              const SizedBox(height: 12),
              Text(
                permissionDenied
                    ? 'Camera permission denied'
                    : 'Camera unavailable',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                permissionDenied
                    ? 'Allow camera access in system settings, then return and try again.'
                    : 'Check that another app is not using the camera, then try again.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
