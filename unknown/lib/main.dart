import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/data/image_picker_photo_capture.dart';
import 'package:unknown/firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    ProviderScope(
      overrides: [
        photoCaptureProvider.overrideWithValue(imagePickerPhotoCapture),
      ],
      child: const UnknownApp(),
    ),
  );
}
