import Flutter
import UIKit
import Vision
import firebase_messaging

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    FLTFirebaseMessagingPlugin.configureNotificationCenterDelegate()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let ocr = FlutterMethodChannel(name: "hoc_han/ocr", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    ocr.setMethodCallHandler { call, result in
      guard call.method == "recognize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let image = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "INVALID_IMAGE", message: "Không đọc được ảnh.", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        do {
          let languages = try request.supportedRecognitionLanguages()
          guard let korean = languages.first(where: { $0.hasPrefix("ko") }) else {
            DispatchQueue.main.async {
              result(FlutterError(code: "OCR_UNAVAILABLE", message: "Phiên bản iOS này chưa hỗ trợ chữ Hàn.", details: nil))
            }
            return
          }
          request.recognitionLanguages = [korean]
          try VNImageRequestHandler(data: image.data).perform([request])
          let text = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n") ?? ""
          DispatchQueue.main.async { result(text) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "OCR_UNAVAILABLE", message: "Chưa nhận diện được ảnh này.", details: nil))
          }
        }
      }
    }
  }
}
