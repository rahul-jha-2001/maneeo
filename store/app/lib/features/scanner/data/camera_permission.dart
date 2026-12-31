import 'package:permission_handler/permission_handler.dart';

/// The phone's camera permission. Keeps the plugin out of tests.
abstract interface class CameraPermission {
  Future<bool> isGranted();

  /// Shows the system prompt (when Android still allows it) and returns
  /// whether the camera may be used.
  Future<bool> request();
}

final class PluginCameraPermission implements CameraPermission {
  const PluginCameraPermission();

  @override
  Future<bool> isGranted() => Permission.camera.isGranted;

  @override
  Future<bool> request() async => (await Permission.camera.request()).isGranted;
}
