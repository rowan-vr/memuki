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
/// the given scheme; "apple" signs in with Apple and answers with the ID token.
class AuthSession: NSObject, ASWebAuthenticationPresentationContextProviding,
  ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding
{
  private var session: ASWebAuthenticationSession?
  private var apple: FlutterResult?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "authenticate":
      guard let url = (args["url"] as? String).flatMap(URL.init(string:)),
        let scheme = args["scheme"] as? String
      else { return result(FlutterError(code: "failed", message: "bad arguments", details: nil)) }
      authenticate(url, scheme: scheme, result: result)
    case "apple":
      apple?(FlutterError(code: "cancelled", message: "another sign-in started", details: nil))
      apple = result
      let request = ASAuthorizationAppleIDProvider().createRequest()
      // The server's nonce, as is: Apple puts it in the token unchanged.
      request.nonce = args["nonce"] as? String
      let controller = ASAuthorizationController(authorizationRequests: [request])
      controller.delegate = self
      controller.presentationContextProvider = self
      controller.performRequests()
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func authenticate(_ url: URL, scheme: String, result: @escaping FlutterResult) {
    session?.cancel()
    let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) {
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

  func authorizationController(
    controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization
  ) {
    let token = (authorization.credential as? ASAuthorizationAppleIDCredential)?.identityToken
    apple?(token.flatMap { String(data: $0, encoding: .utf8) } as Any)
    apple = nil
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
    let cancelled = (error as? ASAuthorizationError)?.code == .canceled
    apple?(FlutterError(code: cancelled ? "cancelled" : "failed", message: error.localizedDescription, details: nil))
    apple = nil
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    window()
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    window()
  }

  private func window() -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow }
      .first ?? ASPresentationAnchor()
  }
}
