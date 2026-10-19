# ONNX Runtime Java classes are reached from native code (JNI); R8 must not strip or rename them.
-keep class ai.onnxruntime.** { *; }
