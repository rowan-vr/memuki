package net.memuki.memuki

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/** Receives the sign-in redirect and hands it to the running MainActivity. */
class CallbackActivity : Activity() {
    companion object {
        const val SCHEME = "net.memuki.memuki"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(this, MainActivity::class.java)
                .setData(intent.data)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        finish()
    }
}
