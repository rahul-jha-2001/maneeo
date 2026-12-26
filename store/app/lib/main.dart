import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/app.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/inventory/data/image_picker_photo_capture.dart';
import 'package:maneeo/firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    ProviderScope(
      overrides: [
        photoCaptureProvider.overrideWithValue(imagePickerPhotoCapture),
      ],
      child: const ManeeoApp(),
    ),
  );
}
