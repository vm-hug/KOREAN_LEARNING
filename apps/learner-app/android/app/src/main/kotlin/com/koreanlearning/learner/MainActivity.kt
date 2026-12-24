package com.koreanlearning.learner

import android.graphics.BitmapFactory
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hoc_han/ocr")
            .setMethodCallHandler { call, result ->
                if (call.method != "recognize") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.arguments as? ByteArray
                val bitmap = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
                if (bitmap == null) {
                    result.error("INVALID_IMAGE", "Không đọc được ảnh.", null)
                    return@setMethodCallHandler
                }

                val recognizer = TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
                recognizer.process(InputImage.fromBitmap(bitmap, 0))
                    .addOnSuccessListener { text -> result.success(text.text) }
                    .addOnFailureListener { result.error("OCR_UNAVAILABLE", "Chưa nhận diện được ảnh này.", null) }
                    .addOnCompleteListener {
                        recognizer.close()
                        bitmap.recycle()
                    }
            }
    }
}
