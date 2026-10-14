import 'package:flutter/foundation.dart';
import 'package:unknown/features/inventory/application/photo_quality.dart';
import 'package:unknown/features/inventory/data/product_image_repository.dart';
import 'package:unknown/features/inventory/domain/product_image.dart';

enum PhotoSlotStatus { pending, uploading, uploaded, failed }

final class PhotoSlot {
  PhotoSlot({required this.status, this.bytes, this.info});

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
  _Entry(this.status, {this.bytes, this.info});

  PhotoSlotStatus status;
  Uint8List? bytes;
  ProductImageInfo? info;

  PhotoSlot get snapshot => PhotoSlot(status: status, bytes: bytes, info: info);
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
  }) : _assess = assess ?? _assessInBackground,
       _prepare = prepare ?? _prepareInBackground;

  static const maxPhotos = 5;

  final ProductImageRepository _repository;
  final PhotoAssessor _assess;
  final PhotoPreparer _prepare;
  String? _productId;
  final List<_Entry> _entries = [];
  final Map<String, Future<Uint8List>> _thumbnails = {};
  String? _lastError;
  var _disposed = false;

  List<PhotoSlot> get slots =>
      List.unmodifiable(_entries.map((entry) => entry.snapshot));

  bool get canAdd => _entries.length < maxPhotos;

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
    try {
      final images = [...await _repository.list(productId)]
        ..sort((a, b) => a.position.compareTo(b.position));
      _entries
        ..removeWhere((entry) => entry.status == PhotoSlotStatus.uploaded)
        ..insertAll(0, [
          for (final info in images)
            _Entry(PhotoSlotStatus.uploaded, info: info),
        ]);
      _lastError = null;
    } on Object {
      _lastError = 'Could not load photos.';
    }
    _notify();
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
    final entry = _Entry(PhotoSlotStatus.pending, bytes: prepared);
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

  Future<void> retry(int index) async {
    if (index < 0 || index >= _entries.length) return;
    final entry = _entries[index];
    if (entry.status != PhotoSlotStatus.failed || _productId == null) return;
    await _upload(entry);
  }

  Future<void> remove(int index) async {
    if (index < 0 || index >= _entries.length) return;
    final entry = _entries[index];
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
        } on Object {
          _lastError = 'Could not delete the photo. Try again.';
        }
    }
    _notify();
  }

  Future<void> _upload(_Entry entry) async {
    final productId = _productId;
    final bytes = entry.bytes;
    if (productId == null || bytes == null) return;
    entry.status = PhotoSlotStatus.uploading;
    _notify();
    try {
      final info = await _repository.upload(productId, bytes);
      entry
        ..status = PhotoSlotStatus.uploaded
        ..info = info
        ..bytes = null;
      // Show what was just uploaded without fetching it back.
      _thumbnails[info.id] = Future.value(bytes);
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
