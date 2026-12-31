import 'package:flutter/material.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';

/// The camera disclosure as a dialog, shown once after sign-in. Returns true
/// when the user taps Allow.
Future<bool> showCameraOfferDialog(BuildContext context) async {
  final allowed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.photo_camera_outlined),
      title: Text(context.l10n.scannerDisclosureTitle),
      content: Text(context.l10n.scannerDisclosureCopy),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.l10n.scannerDisclosureNotNow),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(context.l10n.scannerDisclosureAllow),
        ),
      ],
    ),
  );
  return allowed ?? false;
}
