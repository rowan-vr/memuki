package net.memuki.memuki

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.os.Bundle

/** Receives the sign-in redirect and hands it to the running MainActivity. */
class CallbackActivity : Activity() {
    companion object {
        const val SCHEME = "net.memuki.memuki"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val main = Intent(this, MainActivity::class.java)
            .setData(intent.data)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        // The browser opens this in a task of its own, where starting
        // MainActivity would make a second one. Start it in the task the
        // app is in instead, closing the sign-in tab over it.
        val task = getSystemService(ActivityManager::class.java).appTasks
            .firstOrNull { it.taskInfo.baseActivity?.className == MainActivity::class.java.name }
        if (task != null) {
            // Brings the task forward too. Not moveToFront first: MainActivity
            // would resume before the redirect reached it, and take the
            // sign-in for one the user closed.
            task.startActivity(this, main, null)
        } else {
            startActivity(main.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        finish()
    }
}
