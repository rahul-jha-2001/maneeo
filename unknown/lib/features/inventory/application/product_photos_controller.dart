import 'package:flutter/foundation.dart';
import 'package:unknown/features/inventory/application/photo_quality.dart';
import 'package:unknown/features/inventory/data/product_image_repository.dart';
import 'package:unknown/features/inventory/domain/product_image.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

enum PhotoSlotStatus { pending, uploading, uploaded, failed }

final class PhotoSlot {
  PhotoSlot({required this.id, required this.status, this.bytes, this.info});

  /// Stable local identity of the slot. Actions take the slot, not its
  /// index, so a list that shifts underneath (a finishing load) cannot make
  /// them hit another photo.
  final int id;

  final PhotoSlotStatus status;

  /// Local bytes while pending, uploading or failed.
  final Uint8List? bytes;

  /// Set once uploaded.
  final ProductImageInfo? info;
}

typedef PhotoAssessor = Future<PhotoAssessment> Function(Uint8List bytes);
typedef PhotoPreparer = Future<Uint8List> Function(Uint8List bytes);

// Both decode full-size JPEGs, so by default they run off the UI isolate.
Future<PhotoAssessment> _assessInBackground(Uint8List bytes) =>
    compute(assessPhoto, bytes);

Future<Uint8List> _prepareInBackground(Uint8List bytes) =>
    compute(preparePhotoForUpload, bytes);

final class _Entry {
  _Entry(this.id, this.status, {this.bytes, this.info});

  final int id;
  PhotoSlotStatus status;
  Uint8List? bytes;
  ProductImageInfo? info;

  PhotoSlot get snapshot =>
      PhotoSlot(id: id, status: status, bytes: bytes, info: info);
}

/// Photos of one product in the product form.
///
/// A new product keeps its photos pending until [uploadPending] runs after the
/// first save; an existing product uploads each photo as it is added. Nothing
/// here throws into the UI: failures become failed slots or [lastError].
class ProductPhotosController extends ChangeNotifier {
  ProductPhotosController({
    required this._repository,
    this._productId,
    PhotoAssessor? assess,
    PhotoPreparer? prepare,
    this.invalidateDatasets,
  }) : _assess = assess ?? _assessInBackground,
       _prepare = prepare ?? _prepareInBackground;

  static const maxPhotos = 5;

  final ProductImageRepository _repository;
  final PhotoAssessor _assess;
  final PhotoPreparer _prepare;

  /// Marks the datasets a confirmed image mutation affects as stale (spec
  /// §12.4). Optional so photo-only unit tests can omit it.
  final void Function(Set<SyncDataset> datasets)? invalidateDatasets;
  String? _productId;
  final List<_Entry> _entries = [];
  final Map<String, Future<Uint8List>> _thumbnails = {};
  String? _lastError;
  var _disposed = false;
  var _nextLocalId = 0;
  var _loads = 0;

  List<PhotoSlot> get slots =>
      List.unmodifiable(_entries.map((entry) => entry.snapshot));

  /// Fewer than [maxPhotos] photos, so an Add tile belongs in the row.
  bool get hasRoom => _entries.length < maxPhotos;

  /// While the existing photos are still loading the count is unknown, so
  /// adding waits for the load.
  bool get canAdd => hasRoom && !isLoading;

  bool get isLoading => _loads > 0;

  bool get hasFailures =>
      _entries.any((entry) => entry.status == PhotoSlotStatus.failed);

  bool get hasPending =>
      _entries.any((entry) => entry.status == PhotoSlotStatus.pending);

  /// What last went wrong outside an upload (loading or deleting), if anything.
  String? get lastError => _lastError;

  /// Checks a captured photo. A failed check never blocks the photo: it
  /// reports no issues.
  Future<PhotoAssessment> assess(Uint8List bytes) async {
    try {
      return await _assess(bytes);
    } on Object {
      return const PhotoAssessment({});
    }
  }

  /// The thumbnail of an uploaded photo, fetched once per image.
  Future<Uint8List> thumbnail(String imageId) {
    return _thumbnails.putIfAbsent(
      imageId,
      () => _repository.fetch(_productId!, imageId, thumbnail: true),
    );
  }

  Future<void> load() async {
    final productId = _productId;
    if (productId == null) return;
    // Uploaded slots known before the request; one of these missing from the
    // answer was deleted elsewhere. Anything uploaded while the request was
    // in flight is newer than the answer and is kept.
    final knownBefore = {
      for (final entry in _entries)
        if (entry.status == PhotoSlotStatus.uploaded) entry,
    };
    _loads++;
    _notify();
    try {
      final images = await _repository.list(productId);
      _mergeServerImages(images, dropMissing: knownBefore);
      _lastError = null;
    } on Object {
      _lastError = 'Could not load photos.';
    } finally {
      _loads--;
    }
    _notify();
  }

  /// Puts the server's photos first, in its order, reusing the slots already
  /// showing them. Uploaded slots the server did not mention are dropped only
  /// when in [dropMissing]; every other slot keeps its relative order after.
  void _mergeServerImages(
    List<ProductImageInfo> images, {
    required Set<_Entry> dropMissing,
  }) {
    final sorted = [...images]
      ..sort((a, b) => a.position.compareTo(b.position));
    final byImageId = {
      for (final entry in _entries)
        if (entry.status == PhotoSlotStatus.uploaded) entry.info!.id: entry,
    };
    final serverEntries = [
      for (final info in sorted)
        (byImageId[info.id]?..info = info) ??
            _Entry(_nextLocalId++, PhotoSlotStatus.uploaded, info: info),
    ];
    final serverIds = {for (final info in sorted) info.id};
    final rest = [
      for (final entry in _entries)
        if (entry.status != PhotoSlotStatus.uploaded ||
            (!serverIds.contains(entry.info!.id) &&
                !dropMissing.contains(entry)))
          entry,
    ];
    _entries
      ..clear()
      ..addAll(serverEntries)
      ..addAll(rest);
  }

  _Entry? _find(PhotoSlot slot) {
    for (final entry in _entries) {
      if (entry.id == slot.id) return entry;
    }
    return null;
  }

  Future<void> add(Uint8List original) async {
    if (!canAdd) return;
    Uint8List prepared;
    try {
      prepared = await _prepare(original);
    } on Object {
      prepared = original;
    }
    // Another add may have filled the last slot while this one was prepared.
    if (!canAdd || _disposed) return;
    final entry = _Entry(
      _nextLocalId++,
      PhotoSlotStatus.pending,
      bytes: prepared,
    );
    _entries.add(entry);
    _notify();
    if (_productId != null) await _upload(entry);
  }

  /// Uploads every pending or failed photo to the product saved as
  /// [productId]. Never throws.
  Future<void> uploadPending(String productId) async {
    _productId = productId;
    try {
      for (final entry in List.of(_entries)) {
        if (entry.status == PhotoSlotStatus.pending ||
            entry.status == PhotoSlotStatus.failed) {
          await _upload(entry);
        }
      }
    } on Object {
      // _upload already records failures per slot.
    }
  }

  /// Uploads a failed [slot] again. Does nothing if the slot is gone.
  Future<void> retry(PhotoSlot slot) async {
    final entry = _find(slot);
    if (entry == null ||
        entry.status != PhotoSlotStatus.failed ||
        _productId == null) {
      return;
    }
    await _upload(entry);
  }

  /// Removes [slot]; an uploaded photo is deleted on the server. Does nothing
  /// if the slot is gone.
  Future<void> remove(PhotoSlot slot) async {
    final entry = _find(slot);
    if (entry == null) return;
    switch (entry.status) {
      case PhotoSlotStatus.uploading:
        // Wait for the upload to settle; removing now would orphan it.
        return;
      case PhotoSlotStatus.pending || PhotoSlotStatus.failed:
        _entries.remove(entry);
      case PhotoSlotStatus.uploaded:
        final info = entry.info!;
        try {
          await _repository.delete(info.productId, info.id);
          _entries.remove(entry);
          _thumbnails.remove(info.id);
          _lastError = null;
          // The removed image's vector is gone from the embedding index too.
          invalidateDatasets?.call({
            SyncDataset.catalog,
            SyncDataset.embeddings,
          });
        } on Object {
          _lastError = 'Could not delete the photo. Try again.';
        }
    }
    _notify();
  }

  /// Whether [slot] is uploaded but not the product's main (first) photo.
  bool canMakePrimary(PhotoSlot slot) {
    final uploaded = _entries.where(
      (entry) => entry.status == PhotoSlotStatus.uploaded,
    );
    return slot.status == PhotoSlotStatus.uploaded &&
        uploaded.isNotEmpty &&
        uploaded.first.id != slot.id;
  }

  /// Makes [slot] the main photo, keeping the others in their order. Returns
  /// false, changing nothing, when it is not possible or the server refuses.
  Future<bool> makePrimary(PhotoSlot slot) async {
    final productId = _productId;
    final entry = _find(slot);
    if (productId == null ||
        entry == null ||
        entry.status != PhotoSlotStatus.uploaded) {
      return false;
    }
    final uploaded = [
      for (final e in _entries)
        if (e.status == PhotoSlotStatus.uploaded) e,
    ];
    final ordered = [
      entry.info!.id,
      for (final e in uploaded)
        if (!identical(e, entry)) e.info!.id,
    ];
    try {
      final images = await _repository.reorder(productId, ordered);
      _mergeServerImages(images, dropMissing: uploaded.toSet());
      _notify();
      // Reordering changes image order, not which images exist or their
      // vectors: only the catalogue is affected.
      invalidateDatasets?.call({SyncDataset.catalog});
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> _upload(_Entry entry) async {
    final productId = _productId;
    final bytes = entry.bytes;
    if (productId == null || bytes == null) return;
    entry.status = PhotoSlotStatus.uploading;
    _notify();
    try {
      final info = await _repository.upload(productId, bytes);
      final alreadyShown = _entries.any(
        (other) => !identical(other, entry) && other.info?.id == info.id,
      );
      if (alreadyShown) {
        // The server already had this exact photo (same bytes): one tile.
        _entries.remove(entry);
      } else {
        entry
          ..status = PhotoSlotStatus.uploaded
          ..info = info
          ..bytes = null;
        // Show what was just uploaded without fetching it back.
        _thumbnails[info.id] = Future.value(bytes);
        // A new image can add a new vector to the embedding index.
        invalidateDatasets?.call({SyncDataset.catalog, SyncDataset.embeddings});
      }
    } on Object {
      entry.status = PhotoSlotStatus.failed;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
