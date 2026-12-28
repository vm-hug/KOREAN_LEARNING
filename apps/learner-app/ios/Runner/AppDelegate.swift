import Flutter
import GoogleSignIn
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
    let messenger = engineBridge.applicationRegistrar.messenger()
    let googleSignIn = FlutterMethodChannel(name: "hoc_han/google_sign_in", binaryMessenger: messenger)
    googleSignIn.setMethodCallHandler { call, result in
      guard call.method == "signIn" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let windowScene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      guard let presenter = windowScene?.keyWindow?.rootViewController else {
        result(FlutterError(code: "GOOGLE_SIGN_IN_UNAVAILABLE", message: "Chưa mở được cửa sổ đăng nhập Google.", details: nil))
        return
      }

      let google = GIDSignIn.sharedInstance
      google.signOut()
      google.signIn(withPresenting: presenter) { signIn, error in
        if let error = error as NSError?, error.domain == kGIDSignInErrorDomain,
          error.code == GIDSignInError.canceled.rawValue {
          result(nil)
          return
        }
        guard let token = signIn?.user.idToken?.tokenString, !token.isEmpty else {
          result(FlutterError(code: "GOOGLE_SIGN_IN_FAILED", message: "Chưa đăng nhập được bằng Google. Hãy thử lại.", details: nil))
          return
        }
        result(token)
      }
    }
    let ocr = FlutterMethodChannel(name: "hoc_han/ocr", binaryMessenger: messenger)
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
