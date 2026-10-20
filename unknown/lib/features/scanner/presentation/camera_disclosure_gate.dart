import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';

/// The English in-app disclosure copy required before the camera prompt.
///
/// Kept as a reference for tests; the screen renders the localized
/// `scannerDisclosureCopy`, whose English text must stay identical.
const cameraDisclosureCopy =
    'This app uses your camera to scan barcodes and product labels. '
    'Barcode scanning happens on your device. '
    'When you tap Suggest and on-device matching is unavailable, a cropped '
    'product image may be sent securely to your store service to find matches. '
    'The image is not added to your product catalog.';

/// Gates camera-backed UI behind a prominent in-app disclosure.
///
/// Google Play requires apps to disclose how they use a sensitive permission,
/// in its own UI and separate from the privacy policy, *before* requesting that
/// permission. This widget renders [child] — the widget that actually starts the
/// camera and therefore triggers the system prompt — only once the user has
/// explicitly acknowledged the disclosure.
///
/// The acknowledgment is remembered, so the disclosure appears once per install
/// rather than on every scan.
class CameraDisclosureGate extends ConsumerStatefulWidget {
  const CameraDisclosureGate({
    super.key,
    required this.child,
    this.purpose = 'scan barcodes and product labels',
    this.onDeclined,
  });

  /// Built only after the disclosure has been acknowledged.
  final Widget child;

  /// Describes why the camera is used. No longer rendered: the declined state
  /// shows a fixed localized sentence instead of splicing this English phrase
  /// into it. Callers may be migrated to drop it.
  final String purpose;

  /// Called when the user declines. When null, an inline "camera off" state with
  /// a retry affordance is shown instead.
  final VoidCallback? onDeclined;

  @override
  ConsumerState<CameraDisclosureGate> createState() =>
      _CameraDisclosureGateState();
}

class _CameraDisclosureGateState extends ConsumerState<CameraDisclosureGate> {
  bool? _acknowledged;
  bool _declined = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var acknowledged = false;
    try {
      acknowledged = await ref
          .read(cameraDisclosurePreferencesProvider)
          .hasAcknowledgedCameraDisclosure();
    } catch (error) {
      // Storage unavailable: show the disclosure rather than silently starting
      // the camera without one.
      debugPrint('Could not read camera disclosure preference: $error');
    }
    if (mounted) setState(() => _acknowledged = acknowledged);
  }

  Future<void> _accept() async {
    setState(() {
      _acknowledged = true;
      _declined = false;
    });
    try {
      await ref
          .read(cameraDisclosurePreferencesProvider)
          .markCameraDisclosureAcknowledged();
    } catch (error) {
      debugPrint('Could not save camera disclosure preference: $error');
    }
  }

  void _decline() {
    setState(() => _declined = true);
    widget.onDeclined?.call();
  }

  @override
  Widget build(BuildContext context) {
    return switch (_acknowledged) {
      null => const ColoredBox(
        color: AppColors.ink,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      true => widget.child,
      false => _CameraDisclosure(
        declined: _declined && widget.onDeclined == null,
        onAccept: _accept,
        onDecline: _decline,
      ),
    };
  }
}

class _CameraDisclosure extends StatelessWidget {
  const _CameraDisclosure({
    required this.declined,
    required this.onAccept,
    required this.onDecline,
  });

  final bool declined;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.ink,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The scanner renders into as little as 180 logical pixels of height,
          // so the disclosure has a condensed variant instead of overflowing.
          final condensed = constraints.maxHeight < 300;
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: condensed ? 16 : 24,
              vertical: condensed ? 12 : 20,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.photo_camera_outlined,
                        color: Colors.white,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          declined
                              ? context.l10n.scannerDisclosureDeclinedTitle
                              : context.l10n.scannerDisclosureTitle,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: condensed ? 8 : 12),
                  Text(
                    declined
                        ? context.l10n.scannerDisclosureDeclinedMessage
                        : context.l10n.scannerDisclosureCopy,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFFD8DBE0),
                      height: 1.35,
                    ),
                  ),
                  SizedBox(height: condensed ? 12 : 20),
                  Row(
                    children: [
                      if (!declined)
                        TextButton(
                          onPressed: onDecline,
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFB9C2CF),
                          ),
                          child: Text(context.l10n.scannerDisclosureNotNow),
                        ),
                      if (!declined) const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: onAccept,
                          child: Text(
                            declined
                                ? context.l10n.scannerDisclosureTurnOn
                                : context.l10n.scannerDisclosureAllow,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
