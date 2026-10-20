import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/photo_quality.dart';
import 'package:unknown/features/inventory/application/product_photos_controller.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';

const addProductPhotoKey = ValueKey('add-product-photo'),
    retryProductPhotoKey = ValueKey('retry-product-photo'),
    deleteProductPhotoKey = ValueKey('delete-product-photo'),
    useAnywayPhotoKey = ValueKey('use-anyway-photo'),
    makePrimaryProductPhotoKey = ValueKey('make-primary-product-photo'),
    productPhotoTileKey = ValueKey('product-photo-tile');

const _tileSize = 72.0;

/// Optional photos of the product: a row of thumbnails plus an Add tile.
///
/// Without [canWrite] it only shows the thumbnails.
class ProductPhotosSection extends ConsumerStatefulWidget {
  const ProductPhotosSection({
    required this.controller,
    required this.canWrite,
    super.key,
  });

  final ProductPhotosController controller;
  final bool canWrite;

  @override
  ConsumerState<ProductPhotosSection> createState() =>
      _ProductPhotosSectionState();
}

class _ProductPhotosSectionState extends ConsumerState<ProductPhotosSection> {
  var _busy = false;

  ProductPhotosController get _photos => widget.controller;

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _setBusy(bool busy) {
    if (mounted) setState(() => _busy = busy);
  }

  Future<void> _onAdd(PhotoCapture capture) async {
    final camera = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(context.l10n.inventoryTakePhoto),
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(context.l10n.inventoryChooseGallery),
              onTap: () => Navigator.of(sheetContext).pop(false),
            ),
          ],
        ),
      ),
    );
    if (camera == null || !mounted) return;
    await _captureAndAdd(capture, camera: camera);
  }

  Future<void> _captureAndAdd(
    PhotoCapture capture, {
    required bool camera,
  }) async {
    while (mounted) {
      final Uint8List? bytes;
      try {
        bytes = await capture(camera: camera);
      } on Object {
        if (mounted) {
          _say(
            camera
                ? context.l10n.inventoryCameraUnavailable
                : context.l10n.inventoryPhotosUnavailable,
          );
        }
        return;
      }
      if (bytes == null || !mounted) return;

      _setBusy(true);
      final assessment = await _photos.assess(bytes);
      _setBusy(false);
      if (!mounted) return;

      if (!assessment.isAcceptable) {
        final useAnyway = await _showQualityWarning(
          assessment.issues,
          camera: camera,
        );
        if (useAnyway == null || !mounted) return;
        if (!useAnyway) continue;
      }

      _setBusy(true);
      try {
        await _photos.add(bytes);
      } finally {
        _setBusy(false);
      }
      return;
    }
  }

  /// True for Use anyway, false for Retake, null when dismissed.
  Future<bool?> _showQualityWarning(
    Set<PhotoIssue> issues, {
    required bool camera,
  }) {
    final l10n = context.l10n;
    final problems = [
      if (issues.contains(PhotoIssue.blurry)) l10n.inventoryIssueBlurry,
      if (issues.contains(PhotoIssue.tooDark)) l10n.inventoryIssueDark,
      if (issues.contains(PhotoIssue.tooBright)) l10n.inventoryIssueBright,
    ];
    final problemText = problems.isEmpty
        ? ''
        : problems
              .skip(1)
              .fold(
                problems.first,
                (joined, next) => l10n.inventoryIssueJoin(joined, next),
              );
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.inventoryPhotoLooks(problemText)),
        content: Text(l10n.inventoryPhotoAdvice),
        actions: [
          TextButton(
            key: useAnywayPhotoKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.inventoryUseAnyway),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              camera ? l10n.inventoryRetake : l10n.inventoryChooseAnother,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _makePrimary(PhotoSlot slot) async {
    final ok = await _photos.makePrimary(slot);
    if (!ok && mounted) _say(context.l10n.inventoryMainPhotoFailed);
  }

  /// [slot] is resolved again by identity after the dialog, so a row that
  /// shifted meanwhile cannot make this delete another photo.
  Future<void> _confirmDelete(PhotoSlot slot) async {
    if (slot.status == PhotoSlotStatus.uploaded) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.l10n.inventoryDeletePhotoTitle),
          content: Text(context.l10n.inventoryDeletePhotoBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.l10n.inventoryCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(context.l10n.inventoryDelete),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _photos.remove(slot);
  }

  @override
  Widget build(BuildContext context) {
    final capture = ref.watch(photoCaptureProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: _photos,
      builder: (context, _) {
        final slots = _photos.slots;
        final showAdd = widget.canWrite && _photos.hasRoom && capture != null;
        final error = _photos.lastError;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(context.l10n.inventoryPhotos),
            const SizedBox(height: 4),
            Text(
              context.l10n.inventoryPhotosHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            if (slots.isEmpty && !showAdd)
              Text(
                context.l10n.inventoryNoPhotos,
                style: theme.textTheme.bodyMedium,
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final slot in slots) ...[
                      _PhotoTile(
                        key: ValueKey(('product-photo', slot.id)),
                        slot: slot,
                        controller: _photos,
                        canWrite: widget.canWrite,
                        onRetry: () => _photos.retry(slot),
                        onDelete: () => _confirmDelete(slot),
                        onMakePrimary:
                            widget.canWrite && _photos.canMakePrimary(slot)
                            ? () => _makePrimary(slot)
                            : null,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (showAdd)
                      _AddPhotoTile(
                        busy: _busy || _photos.isLoading,
                        onTap: () => _onAdd(capture),
                      ),
                  ],
                ),
              ),
            if (error != null) ...[
              const SizedBox(height: 4),
              Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(8);
    return Semantics(
      button: true,
      label: context.l10n.inventoryAddPhotoSemantics,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: addProductPhotoKey,
          borderRadius: radius,
          onTap: busy ? null : onTap,
          child: Container(
            width: _tileSize,
            height: _tileSize,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: scheme.outline),
            ),
            child: busy
                ? const Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_a_photo_outlined, color: scheme.primary),
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.inventoryAddShort,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.slot,
    required this.controller,
    required this.canWrite,
    required this.onRetry,
    required this.onDelete,
    this.onMakePrimary,
    super.key,
  });

  final PhotoSlot slot;
  final ProductPhotosController controller;
  final bool canWrite;
  final VoidCallback onRetry;
  final VoidCallback onDelete;

  /// Set only when this uploaded photo can become the main one.
  final VoidCallback? onMakePrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failed = slot.status == PhotoSlotStatus.failed;

    final Widget image = switch ((slot.bytes, slot.info)) {
      (final bytes?, _) => Image.memory(
        bytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      ),
      (_, final info?) => _RemoteThumbnail(
        future: controller.thumbnail(info.id),
      ),
      _ => const SizedBox.shrink(),
    };

    return SizedBox(
      key: productPhotoTileKey,
      width: _tileSize,
      child: Column(
        children: [
          SizedBox.square(
            dimension: _tileSize,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: Semantics(
                        image: true,
                        label: context.l10n.inventoryProductPhotoSemantics,
                        child: image,
                      ),
                    ),
                  ),
                ),
                if (slot.status == PhotoSlotStatus.uploading)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.scrim.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  ),
                if (failed && canWrite)
                  Center(
                    child: IconButton.filledTonal(
                      key: retryProductPhotoKey,
                      tooltip: context.l10n.inventoryRetryUploadTooltip,
                      icon: const Icon(Icons.refresh),
                      onPressed: onRetry,
                    ),
                  ),
                if (onMakePrimary case final makePrimary?)
                  Positioned(
                    bottom: 2,
                    left: 2,
                    child: IconButton(
                      key: makePrimaryProductPhotoKey,
                      tooltip: context.l10n.inventoryMakeMainTooltip,
                      onPressed: makePrimary,
                      icon: const Icon(Icons.star_outline, size: 16),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surface.withValues(alpha: 0.85),
                        minimumSize: const Size.square(28),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                if (canWrite && slot.status != PhotoSlotStatus.uploading)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: IconButton(
                      key: deleteProductPhotoKey,
                      tooltip: context.l10n.inventoryDeletePhotoTooltip,
                      onPressed: onDelete,
                      icon: const Icon(Icons.close, size: 16),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surface.withValues(alpha: 0.85),
                        minimumSize: const Size.square(28),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (failed) ...[
            const SizedBox(height: 4),
            Text(
              context.l10n.inventoryNotUploaded,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _RemoteThumbnail extends StatelessWidget {
  const _RemoteThumbnail({required this.future});

  final Future<Uint8List> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.data case final bytes?) {
          return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
        }
        if (snapshot.hasError) {
          return Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}
