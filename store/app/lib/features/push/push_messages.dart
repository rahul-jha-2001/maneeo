import 'package:firebase_messaging/firebase_messaging.dart';

/// The order a push points at, or null when it is not a new-order push.
String? orderIdFromPush(Map<String, dynamic> data) {
  if (data['type'] != 'order_placed') return null;
  final id = data['order_id'];
  return id is String && id.isNotEmpty ? id : null;
}

/// The store a WhatsApp-connected push is about, or null for any other push.
String? connectedStoreFromPush(Map<String, dynamic> data) {
  if (data['type'] != 'whatsapp_connected') return null;
  final id = data['store_id'];
  return id is String && id.isNotEmpty ? id : null;
}

/// Push messages reduced to their data payload. Keeps Firebase out of tests.
abstract interface class PushMessageSource {
  /// The message that launched the app from a notification tap, if any.
  Future<Map<String, dynamic>?> initialMessage();

  /// A notification tapped while the app was in the background.
  Stream<Map<String, dynamic>> get onOpened;

  /// A message received while the app is open.
  Stream<Map<String, dynamic>> get onForeground;
}

class FirebasePushMessageSource implements PushMessageSource {
  @override
  Future<Map<String, dynamic>?> initialMessage() async =>
      (await FirebaseMessaging.instance.getInitialMessage())?.data;

  @override
  Stream<Map<String, dynamic>> get onOpened =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Stream<Map<String, dynamic>> get onForeground =>
      FirebaseMessaging.onMessage.map((m) => m.data);
}
