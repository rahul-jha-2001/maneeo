# ONNX Runtime Java classes are reached from native code (JNI); R8 must not strip or rename them.
-keep class ai.onnxruntime.** { *; }
# ML Kit's Firebase-hosted model path references legacy Instance ID.
# Maneeo uses the default on-device object detector.
-dontwarn com.google.firebase.iid.FirebaseInstanceId
