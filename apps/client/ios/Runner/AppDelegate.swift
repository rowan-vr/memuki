import AuthenticationServices
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let auth = AuthSession()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "MemukiAuth")!.messenger()
    FlutterMethodChannel(name: "memuki/auth", binaryMessenger: messenger)
      .setMethodCallHandler(auth.handle)
  }
}

/// Answers the "memuki/auth" channel: "authenticate" opens a sign-in page in
/// the system sign-in sheet and answers with the URL the page sends back to
/// the app's scheme.
class AuthSession: NSObject, ASWebAuthenticationPresentationContextProviding {
  private var session: ASWebAuthenticationSession?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "authenticate",
      let args = call.arguments as? [String: Any],
      let url = (args["url"] as? String).flatMap(URL.init(string:))
    else {
      return result(FlutterMethodNotImplemented)
    }
    session?.cancel()
    let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "net.memuki.memuki") {
      callback, error in
      if let callback {
        result(callback.absoluteString)
      } else {
        result(FlutterError(code: "cancelled", message: error?.localizedDescription, details: nil))
      }
    }
    session.presentationContextProvider = self
    // Shares Safari's cookies and passkeys, so a signed-in provider needs no new sign-in.
    session.prefersEphemeralWebBrowserSession = false
    self.session = session
    session.start()
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow }
      .first ?? ASPresentationAnchor()
  }
}
