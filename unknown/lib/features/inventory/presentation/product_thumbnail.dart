import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';

typedef _ThumbKey = ({String productId, String imageId});

/// Thumbnail bytes per image, kept once fetched so list scrolling and
/// rebuilds never refetch. A failed fetch is not kept, so the next build
/// tries again.
final _thumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List, _ThumbKey>((ref, key) async {
      final bytes = await ref
          .read(productImageRepositoryProvider)
          .fetch(key.productId, key.imageId, thumbnail: true);
      ref.keepAlive();
      return bytes;
    });

/// A product's primary photo at list size. While loading, and when the photo
/// cannot be fetched or decoded, it shows [fallback] instead.
class ProductThumbnail extends ConsumerWidget {
  const ProductThumbnail({
    super.key,
    required this.productId,
    required this.imageId,
    required this.fallback,
  });

  static const size = 48.0;

  final String productId;
  final String imageId;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnail = ref.watch(
      _thumbnailProvider((productId: productId, imageId: imageId)),
    );
    final bytes = thumbnail.asData?.value;
    if (bytes == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: 96,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
