import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/features/scanner/application/scan_gate.dart';
import 'package:maneeo/features/scanner/application/scan_intake_coordinator.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scan_window.dart';

class BarcodeScannerView extends StatefulWidget {
  const BarcodeScannerView({
    required this.onDetected,
    this.controller,
    this.analysisEnabled = true,
    this.compact = false,
    this.cameraFirst = false,
    this.enableFeedback = true,
    this.acceptsBarcode,
    this.onPermissionDenied,
    super.key,
  });

  final AsyncBarcodeHandler onDetected;
  final MobileScannerController? controller;
  final bool analysisEnabled;
  final bool compact;
  final bool cameraFirst;
  final bool enableFeedback;
  final bool Function(String barcode)? acceptsBarcode;
  final VoidCallback? onPermissionDenied;

  @override
  State<BarcodeScannerView> createState() => _BarcodeScannerViewState();
}

class _BarcodeScannerViewState extends State<BarcodeScannerView> {
  final _gate = ScanGate();
  late final ScanIntakeCoordinator _intake;
  var _scannerGeneration = 0;

  @override
  void initState() {
    super.initState();
    _intake = ScanIntakeCoordinator(
      gate: _gate,
      isEnabled: () => widget.analysisEnabled,
      acceptsBarcode: widget.acceptsBarcode,
      onAccepted: (barcode) async {
        // Feedback belongs to an accepted dispatch only: dropped or duplicate
        // frames must stay silent.
        if (widget.enableFeedback) {
          HapticFeedback.mediumImpact();
          SystemSound.play(SystemSoundType.click);
        }
        await widget.onDetected(barcode);
      },
    );
  }

  @override
  void didUpdateWidget(BarcodeScannerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysisEnabled && !widget.analysisEnabled) {
      _intake.clear();
    }
  }

  @override
  void dispose() {
    _intake.clear();
    super.dispose();
  }

  void _handleCapture(BarcodeCapture capture) {
    if (!widget.analysisEnabled) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null || value.trim().isEmpty) continue;
      unawaited(
        _intake.submit(value).catchError((Object error) {
          debugPrint('BarcodeScannerView scan failed: $error');
        }),
      );
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scanner = LayoutBuilder(
      builder: (context, constraints) {
        final layoutSize = constraints.biggest;
        final scanWindow = calculateBarcodeScanWindow(
          layoutSize,
          layout: widget.cameraFirst
              ? BarcodeScanWindowLayout.cameraFirst
              : widget.compact
              ? BarcodeScanWindowLayout.compact
              : BarcodeScanWindowLayout.standard,
        );

        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.compact ? 16 : 24),
          child: MobileScanner(
            key: ValueKey(_scannerGeneration),
            controller: widget.controller,
            scanWindow: scanWindow,
            onDetect: _handleCapture,
            tapToFocus: true,
            placeholderBuilder: (context) => ColoredBox(
              color: Colors.black,
              child: Center(
                child: Text(
                  context.l10n.scannerRequestingPermission,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
            errorBuilder: (context, error) {
              final isDenied =
                  error.errorCode == MobileScannerErrorCode.permissionDenied;
              if (isDenied && widget.onPermissionDenied != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  widget.onPermissionDenied?.call();
                });
              }
              return _ScannerError(
                permissionDenied: isDenied,
                onRetry: () {
                  _intake.clear();
                  _gate.reset();
                  setState(() => _scannerGeneration++);
                },
              );
            },
            overlayBuilder: (context, constraints) => IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fromRect(
                    rect: scanWindow,
                    child: widget.cameraFirst
                        ? const CornerScanFrame()
                        : Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white, width: 2),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.add,
                                color: Colors.white70,
                                size: 28,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    // The disclosure is owned by the host workspace so it covers both scanner
    // implementations exactly once.
    if (widget.compact && !widget.cameraFirst) {
      return SizedBox(height: 180, width: double.infinity, child: scanner);
    }
    if (widget.cameraFirst) return scanner;
    return AspectRatio(aspectRatio: 3 / 4, child: scanner);
  }
}

class CornerScanFrame extends StatelessWidget {
  const CornerScanFrame({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _CornerScanFramePainter());
  }
}

class _CornerScanFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const length = 28.0;
    const radius = 14.0;
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(0, length)
      ..lineTo(0, radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..lineTo(length, 0)
      ..moveTo(size.width - length, 0)
      ..lineTo(size.width - radius, 0)
      ..quadraticBezierTo(size.width, 0, size.width, radius)
      ..lineTo(size.width, length)
      ..moveTo(size.width, size.height - length)
      ..lineTo(size.width, size.height - radius)
      ..quadraticBezierTo(
        size.width,
        size.height,
        size.width - radius,
        size.height,
      )
      ..lineTo(size.width - length, size.height)
      ..moveTo(length, size.height)
      ..lineTo(radius, size.height)
      ..quadraticBezierTo(0, size.height, 0, size.height - radius)
      ..lineTo(0, size.height - length);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
                    ? context.l10n.scannerPermissionDeniedTitle
                    : context.l10n.scannerUnavailableTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                permissionDenied
                    ? context.l10n.scannerPermissionDeniedMessage
                    : context.l10n.scannerUnavailableMessage,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(context.l10n.scannerTryAgain),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
