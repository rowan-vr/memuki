package net.memuki.memuki

import android.content.Intent
import android.net.Uri
import android.os.CancellationSignal
import androidx.browser.customtabs.CustomTabsIntent
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // The sign-in waiting for the browser to come back, and whether the
    // browser has covered the app since it opened.
    private var pending: MethodChannel.Result? = null
    private var away = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // "authenticate" opens a sign-in page in a Custom Tab and answers with
        // the URL the page sends back to the app's scheme. "google" signs in
        // with Credential Manager and answers with the ID token.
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
                    else -> result.notImplemented()
                }
            }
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
