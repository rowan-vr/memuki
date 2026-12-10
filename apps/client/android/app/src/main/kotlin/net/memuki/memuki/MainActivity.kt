package net.memuki.memuki

import android.content.Intent
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent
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
        // the URL the page sends back to the app's scheme.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "memuki/auth")
            .setMethodCallHandler { call, result ->
                if (call.method != "authenticate") return@setMethodCallHandler result.notImplemented()
                pending?.error("cancelled", "another sign-in started", null)
                pending = result
                away = false
                CustomTabsIntent.Builder().build()
                    .launchUrl(this, Uri.parse(call.argument<String>("url")))
            }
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
