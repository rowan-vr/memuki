package net.memuki.memuki

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.widget.FrameLayout
import android.os.CancellationSignal
import androidx.browser.customtabs.CustomTabsIntent
import androidx.credentials.CredentialManager
import androidx.credentials.CreateCredentialResponse
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import androidx.compose.ui.platform.ComposeView
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity (not FlutterActivity), so Compose finds the lifecycle
// and saved-state owners it needs for the tab bar.
class MainActivity : FlutterFragmentActivity() {
    // The sign-in waiting for the browser to come back, and whether the
    // browser has covered the app since it opened.
    private var pending: MethodChannel.Result? = null
    private var away = false

    private val tabs = NativeTabs()
    private val topBar = NativeTopBar()
    private val dialogs = NativeDialogs()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Over Flutter's view, along the bottom; Flutter pads its pages by the bar's height.
        addContentView(
            ComposeView(this).apply { setContent { tabs.Bar() } },
            FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM),
        )
        addContentView(
            ComposeView(this).apply { setContent { topBar.Bar() } },
            FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.TOP),
        )
        // Over everything, for menus to open where Flutter's control is; taps
        // pass through where there is no menu.
        addContentView(
            ComposeView(this).apply { setContent { dialogs.Content() } },
            FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tabs.attach(MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "memuki/tabs"))
        topBar.attach(MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "memuki/topbar"))
        dialogs.attach(MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "memuki/dialogs"))
        // "authenticate" opens a sign-in page in a Custom Tab and answers with
        // the URL the page sends back to the app's scheme. "google" signs in
        // with Credential Manager and answers with the ID token. "passkey"
        // creates or uses a passkey for WebAuthn options in JSON and answers
        // with the credential in JSON.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "memuki/auth")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "authenticate" -> {
                        pending?.error("cancelled", "another sign-in started", null)
                        pending = result
                        away = false
                        CustomTabsIntent.Builder().build()
                            .launchUrl(this, Uri.parse(call.argument<String>("url")))
                    }
                    "google" -> google(call.argument<String>("clientId")!!, call.argument<String>("nonce")!!, result)
                    "passkeyAvailable" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
                    "passkey" -> passkey(call.argument<Boolean>("create")!!, call.argument<String>("options")!!, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun passkey(create: Boolean, options: String, result: MethodChannel.Result) {
        val manager = CredentialManager.create(this)
        if (create) {
            manager.createCredentialAsync(
                this, CreatePublicKeyCredentialRequest(options), CancellationSignal(), mainExecutor,
                object : CredentialManagerCallback<CreateCredentialResponse, CreateCredentialException> {
                    override fun onResult(response: CreateCredentialResponse) {
                        val json = (response as? CreatePublicKeyCredentialResponse)?.registrationResponseJson
                        if (json != null) result.success(mapOf("credential" to json))
                        else result.error("failed", "not a passkey: ${response.type}", null)
                    }

                    override fun onError(e: CreateCredentialException) {
                        val code = if (e is CreateCredentialCancellationException) "cancelled" else "failed"
                        result.error(code, e.message ?: e.type, null)
                    }
                },
            )
            return
        }
        manager.getCredentialAsync(
            this, GetCredentialRequest(listOf(GetPublicKeyCredentialOption(options))), CancellationSignal(), mainExecutor,
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) {
                    val credential = response.credential
                    if (credential is PublicKeyCredential) {
                        result.success(mapOf("credential" to credential.authenticationResponseJson))
                    } else {
                        result.error("failed", "not a passkey: ${credential.type}", null)
                    }
                }

                override fun onError(e: GetCredentialException) {
                    val code = if (e is GetCredentialCancellationException) "cancelled" else "failed"
                    result.error(code, e.message ?: e.type, null)
                }
            },
        )
    }

    private fun google(serverClientId: String, nonce: String, result: MethodChannel.Result) {
        val request = GetCredentialRequest.Builder()
            .addCredentialOption(GetSignInWithGoogleOption.Builder(serverClientId).setNonce(nonce).build())
            .build()
        CredentialManager.create(this).getCredentialAsync(
            this, request, CancellationSignal(), mainExecutor,
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(response: GetCredentialResponse) {
                    val credential = response.credential
                    if (credential is CustomCredential &&
                        credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
                    ) {
                        result.success(GoogleIdTokenCredential.createFrom(credential.data).idToken)
                    } else {
                        result.error("failed", "not a Google ID token: ${credential.type}", null)
                    }
                }

                override fun onError(e: GetCredentialException) {
                    val code = if (e is GetCredentialCancellationException) "cancelled" else "failed"
                    result.error(code, e.message ?: e.type, null)
                }
            },
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val uri = intent.data ?: return
        if (uri.scheme != CallbackActivity.SCHEME) return
        pending?.success(uri.toString())
        pending = null
    }

    override fun onPause() {
        super.onPause()
        if (pending != null) away = true
    }

    override fun onResume() {
        super.onResume()
        // Back without a callback: the user closed the tab.
        if (away) {
            pending?.error("cancelled", "closed", null)
            pending = null
            away = false
        }
    }
}
