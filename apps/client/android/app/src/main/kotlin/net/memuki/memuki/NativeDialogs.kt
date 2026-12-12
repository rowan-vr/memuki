package net.memuki.memuki

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import io.flutter.plugin.common.MethodChannel

// The system dialogs and menus Flutter asks for on the "memuki/dialogs"
// channel (see NativeDialogs in lib/presentation/shell/native_dialogs.dart):
// "alert" answers with the button tapped and the field's text, or null when
// dismissed; "menu" answers at once and sends "picked" with its token and
// the entry tapped; "progress" shows or updates an alert without buttons
// until "dismiss".
class NativeDialogs {
    private class Alert(val args: Map<String, Any?>, val result: MethodChannel.Result)

    private var alert by mutableStateOf<Alert?>(null)
    private var menu by mutableStateOf<Map<String, Any?>?>(null)
    private var progress by mutableStateOf<Map<String, Any?>?>(null)
    private var channel: MethodChannel? = null

    fun attach(channel: MethodChannel) {
        this.channel = channel
        channel.setMethodCallHandler { call, result ->
            @Suppress("UNCHECKED_CAST")
            val args = call.arguments as Map<String, Any?>?
            when (call.method) {
                "alert" -> {
                    // One at a time: a new one cancels the last.
                    alert?.result?.success(null)
                    alert = Alert(args!!, result)
                    return@setMethodCallHandler
                }
                "menu" -> menu = args
                "progress" -> progress = args
                "dismiss" -> progress = null
            }
            result.success(null)
        }
    }

    private fun answer(action: Int?, text: String = "") {
        val alert = alert ?: return
        this.alert = null
        alert.result.success(action?.let { mapOf("action" to it, "text" to text) })
    }

    @Composable
    private fun Themed(args: Map<String, Any?>, content: @Composable () -> Unit) {
        val base = if (args["dark"] == true) darkColorScheme() else lightColorScheme()
        val surface = argb(args["surface"] as Number)
        val muted = argb(args["textMuted"] as Number)
        MaterialTheme(
            // The app's colours, not Material's tinted defaults: menus use
            // surfaceContainer, dialogs surfaceContainerHigh.
            colorScheme = base.copy(
                primary = argb(args["accent"] as Number),
                surface = surface,
                surfaceContainer = surface,
                surfaceContainerHigh = surface,
                onSurface = argb(args["text"] as Number),
                onSurfaceVariant = muted,
                outlineVariant = argb(args["border"] as Number),
                error = argb(args["danger"] as Number),
            ),
            typography = AppFonts.typography(),
            content = content,
        )
    }

    @Composable
    fun Content() {
        alert?.let { a -> key(a) { Themed(a.args) { AlertContent(a.args) } } }
        menu?.let { m -> key(m["token"]) { Themed(m) { MenuContent(m) } } }
        progress?.let { p -> Themed(p) { ProgressContent(p) } }
    }

    @Composable
    private fun AlertContent(args: Map<String, Any?>) {
        @Suppress("UNCHECKED_CAST")
        val actions = args["actions"] as List<Map<String, Any?>>
        @Suppress("UNCHECKED_CAST")
        val field = args["field"] as Map<String, Any?>?
        val initial = field?.get("text") as String? ?: ""
        var text by remember { mutableStateOf(TextFieldValue(initial, TextRange(0, initial.length))) }
        val focus = remember { FocusRequester() }
        val sheet = args["sheet"] == true
        val indexed = actions.withIndex()
        val cancel = indexed.filter { it.value["style"] == "cancel" }
        val rest = indexed.filter { it.value["style"] != "cancel" }

        @Composable
        fun ActionButton(i: Int, action: Map<String, Any?>) {
            val needsText = field != null && action["style"] == "preferred"
            TextButton(
                enabled = action["enabled"] != false && !(needsText && text.text.isBlank()),
                onClick = { answer(i, text.text) },
            ) {
                Text(
                    action["label"] as String,
                    color = if (action["style"] == "destructive") MaterialTheme.colorScheme.error else Color.Unspecified,
                )
            }
        }

        AlertDialog(
            onDismissRequest = { answer(null) },
            title = { Text(args["title"] as String) },
            text = when {
                sheet -> {
                    {
                        // A list to pick from, as a list dialog has.
                        Column {
                            rest.forEach { (i, action) ->
                                val enabled = action["enabled"] != false
                                ListItem(
                                    headlineContent = { Text(action["label"] as String) },
                                    colors = ListItemDefaults.colors(
                                        containerColor = Color.Transparent,
                                        headlineColor = MaterialTheme.colorScheme.onSurface.copy(alpha = if (enabled) 1f else 0.38f),
                                    ),
                                    modifier = Modifier.fillMaxWidth().clickable(enabled = enabled) { answer(i) },
                                )
                            }
                        }
                    }
                }
                field != null -> {
                    {
                        OutlinedTextField(
                            value = text,
                            onValueChange = { text = it },
                            label = { Text(field["label"] as String) },
                            singleLine = true,
                            modifier = Modifier.focusRequester(focus),
                        )
                        LaunchedEffect(Unit) { focus.requestFocus() }
                    }
                }
                args["message"] is String -> {
                    { Text(args["message"] as String) }
                }
                else -> null
            },
            confirmButton = {
                if (!sheet) {
                    rest.lastOrNull()?.let { (i, action) -> ActionButton(i, action) }
                }
            },
            dismissButton = {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    cancel.forEach { (i, action) -> ActionButton(i, action) }
                    // Between Cancel and the main button, as on the desktop.
                    if (!sheet) rest.dropLast(1).forEach { (i, action) -> ActionButton(i, action) }
                }
            },
        )
    }

    @Composable
    private fun MenuContent(args: Map<String, Any?>) {
        val token = (args["token"] as Number).toInt()
        val rect = (args["rect"] as List<*>).map { (it as Number).toFloat() }
        @Suppress("UNCHECKED_CAST")
        val items = args["items"] as List<Map<String, Any?>>
        val icons = items.any { nativeIcon(it["icon"] as String?) != null }
        // Flutter's logical pixels are dp, from the same top-left corner.
        // The view's root fills it whatever its size says: the anchor goes
        // inside, where it can be the control's size.
        Box(Modifier.fillMaxSize()) {
            Box(Modifier.offset(rect[0].dp, rect[1].dp).size(rect[2].dp, rect[3].dp)) {
                DropdownMenu(expanded = true, onDismissRequest = { menu = null }) {
                    items.forEach { item ->
                        when {
                            item["separator"] == true -> HorizontalDivider()
                            item["heading"] is String -> Text(
                                item["heading"] as String,
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                            )
                            else -> MenuEntry(item, token, icons)
                        }
                    }
                }
            }
        }
    }

    @Composable
    private fun MenuEntry(item: Map<String, Any?>, token: Int, icons: Boolean) {
        val destructive = item["destructive"] == true
        val description = item["description"] as String?
        DropdownMenuItem(
            text = {
                Column {
                    Text(
                        item["label"] as String,
                        color = if (destructive) MaterialTheme.colorScheme.error else Color.Unspecified,
                    )
                    description?.let {
                        Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            },
            // A blank where others have an icon, so the labels line up.
            leadingIcon = nativeIcon(item["icon"] as String?)?.let { { Icon(it, contentDescription = null) } }
                ?: if (icons) { { Spacer(Modifier.size(24.dp)) } } else null,
            trailingIcon = if (item["selected"] == true) {
                { Icon(Icons.Filled.Check, contentDescription = null) }
            } else null,
            enabled = item["enabled"] != false,
            onClick = {
                menu = null
                channel?.invokeMethod("picked", listOf(token, (item["id"] as Number).toInt()))
            },
        )
    }

    @Composable
    private fun ProgressContent(args: Map<String, Any?>) {
        val fraction = (args["fraction"] as Number?)?.toFloat()
        AlertDialog(
            onDismissRequest = {},
            properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false),
            title = { Text(args["title"] as String) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(args["message"] as String)
                    if (fraction != null) {
                        LinearProgressIndicator(progress = { fraction }, modifier = Modifier.fillMaxWidth())
                    } else {
                        LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
                    }
                }
            },
            confirmButton = {},
        )
    }
}
