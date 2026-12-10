import AuthenticationServices
import CryptoKit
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
/// the given scheme; "apple" signs in with Apple and answers with the ID token;
/// "passkey" creates or uses a passkey for WebAuthn options in JSON and
/// answers with the credential in JSON and the PRF output.
class AuthSession: NSObject, ASWebAuthenticationPresentationContextProviding,
  ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding
{
  private var session: ASWebAuthenticationSession?
  // The Apple or passkey request in progress; one at a time.
  private var pending: FlutterResult?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "authenticate":
      guard let url = (args["url"] as? String).flatMap(URL.init(string:)),
        let scheme = args["scheme"] as? String
      else { return result(FlutterError(code: "failed", message: "bad arguments", details: nil)) }
      authenticate(url, scheme: scheme, result: result)
    case "apple":
      let request = ASAuthorizationAppleIDProvider().createRequest()
      // The server's nonce, as is: Apple puts it in the token unchanged.
      request.nonce = args["nonce"] as? String
      perform(request, result: result)
    case "passkeyAvailable":
      if #available(iOS 16.0, *) { result(true) } else { result(false) }
    case "passkey":
      guard #available(iOS 16.0, *) else {
        return result(FlutterError(code: "unavailable", message: "passkeys need iOS 16", details: nil))
      }
      guard let json = args["options"] as? String,
        let request = passkeyRequest(create: args["create"] as? Bool ?? false, json: json)
      else { return result(FlutterError(code: "failed", message: "bad passkey options", details: nil)) }
      perform(request, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func perform(_ request: ASAuthorizationRequest, result: @escaping FlutterResult) {
    pending?(FlutterError(code: "cancelled", message: "another sign-in started", details: nil))
    pending = result
    let controller = ASAuthorizationController(authorizationRequests: [request])
    controller.delegate = self
    controller.presentationContextProvider = self
    controller.performRequests()
  }

  /// The request for WebAuthn options as the server sends them ("publicKey"),
  /// with the app's PRF salt under extensions.
  @available(iOS 16.0, *)
  private func passkeyRequest(create: Bool, json: String) -> ASAuthorizationRequest? {
    guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
      let options = object as? [String: Any],
      let challenge = (options["challenge"] as? String).flatMap(Data.init(base64URL:))
    else { return nil }
    let rp = create ? (options["rp"] as? [String: Any])?["id"] as? String : options["rpId"] as? String
    guard let rp else { return nil }
    let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rp)
    let prf = (options["extensions"] as? [String: Any])?["prf"] as? [String: Any]
    let salt = ((prf?["eval"] as? [String: Any])?["first"] as? String).flatMap(Data.init(base64URL:))
    func descriptors(_ key: String) -> [ASAuthorizationPlatformPublicKeyCredentialDescriptor] {
      ((options[key] as? [[String: Any]]) ?? [])
        .compactMap { ($0["id"] as? String).flatMap(Data.init(base64URL:)) }
        .map { ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0) }
    }
    if create {
      guard let user = options["user"] as? [String: Any],
        let id = (user["id"] as? String).flatMap(Data.init(base64URL:))
      else { return nil }
      let request = provider.createCredentialRegistrationRequest(
        challenge: challenge, name: user["name"] as? String ?? "Memuki account", userID: id)
      request.userVerificationPreference = .required
      if #available(iOS 17.4, *) { request.excludedCredentials = descriptors("excludeCredentials") }
      if #available(iOS 18.0, *) {
        request.prf = salt.map { .inputValues(.init(saltInput1: $0)) } ?? .checkForSupport
      }
      return request
    }
    let request = provider.createCredentialAssertionRequest(challenge: challenge)
    request.userVerificationPreference = .required
    request.allowedCredentials = descriptors("allowCredentials")
    if #available(iOS 18.0, *), let salt { request.prf = .inputValues(.init(saltInput1: salt)) }
    return request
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
    let result = pending
    pending = nil
    if let apple = authorization.credential as? ASAuthorizationAppleIDCredential {
      result?(apple.identityToken.flatMap { String(data: $0, encoding: .utf8) } as Any)
      return
    }
    guard #available(iOS 16.0, *) else {
      result?(nil)
      return
    }
    var response: [String: Any]
    var id = Data()
    var prf: SymmetricKey?
    if let c = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration {
      id = c.credentialID
      response = [
        "clientDataJSON": c.rawClientDataJSON.base64URL,
        "attestationObject": (c.rawAttestationObject ?? Data()).base64URL,
        "transports": ["internal", "hybrid"],
      ]
      if #available(iOS 18.0, *) { prf = c.prf?.first }
    } else if let c = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion {
      id = c.credentialID
      response = [
        "clientDataJSON": c.rawClientDataJSON.base64URL,
        "authenticatorData": c.rawAuthenticatorData.base64URL,
        "signature": c.signature.base64URL,
        "userHandle": c.userID.base64URL,
      ]
      if #available(iOS 18.0, *) { prf = c.prf?.first }
    } else {
      result?(FlutterError(code: "failed", message: "unexpected credential", details: nil))
      return
    }
    let credential: [String: Any] = [
      "id": id.base64URL, "rawId": id.base64URL, "type": "public-key",
      "authenticatorAttachment": "platform", "clientExtensionResults": [String: Any](),
      "response": response,
    ]
    let json = (try? JSONSerialization.data(withJSONObject: credential)).flatMap { String(data: $0, encoding: .utf8) }
    result?(["credential": json as Any, "prf": prf.map { $0.withUnsafeBytes { Data($0) }.base64URL } as Any])
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
    let cancelled = (error as? ASAuthorizationError)?.code == .canceled
    pending?(FlutterError(code: cancelled ? "cancelled" : "failed", message: error.localizedDescription, details: nil))
    pending = nil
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

extension Data {
  init?(base64URL s: String) {
    var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    b += String(repeating: "=", count: (4 - b.count % 4) % 4)
    self.init(base64Encoded: b)
  }

  var base64URL: String {
    base64EncodedString().replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
  }
}
