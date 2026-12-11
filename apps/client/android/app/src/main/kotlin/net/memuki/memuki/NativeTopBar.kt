package net.memuki.memuki

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.automirrored.filled.DriveFileMove
import androidx.compose.material.icons.automirrored.filled.Label
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.PauseCircle
import androidx.compose.material.icons.filled.School
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import io.flutter.plugin.common.MethodChannel

// The system top bar Flutter asks for on the "memuki/topbar" channel (see
// NativeTopBar in lib/presentation/shell/native_top_bar.dart): "show" with
// the page's title, back button and actions, or "hide". Answers with
// "back", "action" and "menu" for taps, and "inset" with the bar's height.
class NativeTopBar {
    private class Page(val args: Map<String, Any?>) {
        val title = args["title"] as String
        val subtitle = args["subtitle"] as String?
        val back = args["back"] as Boolean
        val close = args["close"] as Boolean
        @Suppress("UNCHECKED_CAST")
        val actions = args["actions"] as List<Map<String, Any?>>
        val dark = args["dark"] as Boolean
        val accent = argb(args["accent"] as Number)
        val background = argb(args["background"] as Number)
        val surface = argb(args["surface"] as Number)
        val text = argb(args["text"] as Number)
    }

    private var page by mutableStateOf<Page?>(null)

    // Content under the bar: it takes the surface colour, as the tab bar has.
    private var scrolled by mutableStateOf(false)

    // A Flutter dialog's barrier colour while one is open, else transparent.
    private var scrim by mutableStateOf(Color.Transparent)
    // How long it takes to fade to [scrim], with Flutter's barrier.
    private var scrimMs by mutableStateOf(0)
    private var channel: MethodChannel? = null
    private var inset = -1f

    fun attach(channel: MethodChannel) {
        this.channel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                @Suppress("UNCHECKED_CAST")
                "show" -> page = Page(call.arguments as Map<String, Any?>)
                "scrolled" -> scrolled = call.arguments as Boolean
                "scrim" -> {
                    scrimMs = call.argument<Int>("ms")!!
                    scrim = Color(call.argument<Number>("color")!!.toLong().toInt())
                }
                else -> page = null
            }
            result.success(null)
        }
    }

    private fun report(height: Float) {
        if (height == inset) return
        inset = height
        channel?.invokeMethod("inset", height.toDouble())
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    fun Bar() {
        val page = page
        if (page == null) {
            SideEffect { report(0f) }
            return
        }
        val density = LocalDensity.current
        val scrim by animateColorAsState(scrim, tween(scrimMs), label = "scrim")
        val base = if (page.dark) darkColorScheme() else lightColorScheme()
        MaterialTheme(colorScheme = base.copy(primary = page.accent), typography = AppFonts.typography()) {
            Box(Modifier.onSizeChanged { report(it.height / density.density) }) {
                TopAppBar(
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = if (scrolled) page.surface else page.background,
                        titleContentColor = page.text,
                        navigationIconContentColor = page.text,
                        actionIconContentColor = page.text,
                    ),
                    title = {
                        androidx.compose.foundation.layout.Column {
                            Text(page.title, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            page.subtitle?.let {
                                Text(it, style = MaterialTheme.typography.bodySmall, color = page.text.copy(alpha = 0.7f))
                            }
                        }
                    },
                    navigationIcon = {
                        if (page.back) {
                            IconButton(onClick = { channel?.invokeMethod("back", null) }) {
                                Icon(
                                    if (page.close) Icons.Filled.Close else Icons.AutoMirrored.Filled.ArrowBack,
                                    contentDescription = null,
                                )
                            }
                        }
                    },
                    actions = { page.actions.forEach { Action(it, page.accent) } },
                )
                // A Flutter dialog is open: dim the bar and take its taps.
                if (scrim.alpha > 0f) {
                    Box(
                        Modifier.matchParentSize()
                            .background(scrim)
                            .pointerInput(Unit) { detectTapGestures {} },
                    )
                }
            }
        }
    }

    @Composable
    private fun Action(action: Map<String, Any?>, accent: Color) {
        val id = (action["id"] as Number).toInt()
        val label = action["label"] as String
        val enabled = action["enabled"] as Boolean
        @Suppress("UNCHECKED_CAST")
        val menu = action["menu"] as List<Map<String, Any?>>?
        val icon = nativeIcon(action["icon"] as String?)
        if (menu != null) {
            var open by remember { mutableStateOf(false) }
            Box {
                IconButton(onClick = { open = true }) { Icon(Icons.Filled.MoreVert, contentDescription = label) }
                DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    menu.forEach { entry ->
                        if (entry["separator"] == true) {
                            HorizontalDivider()
                            return@forEach
                        }
                        val destructive = entry["destructive"] == true
                        DropdownMenuItem(
                            text = {
                                Text(
                                    entry["label"] as String,
                                    color = if (destructive) MaterialTheme.colorScheme.error else Color.Unspecified,
                                )
                            },
                            leadingIcon = nativeIcon(entry["icon"] as String?)?.let { { Icon(it, contentDescription = null) } },
                            enabled = entry["enabled"] as Boolean,
                            onClick = {
                                open = false
                                channel?.invokeMethod("menu", listOf(id, (entry["id"] as Number).toInt()))
                            },
                        )
                    }
                }
            }
        } else if (icon != null && action["prominent"] != true) {
            IconButton(enabled = enabled, onClick = { channel?.invokeMethod("action", id) }) {
                Icon(icon, contentDescription = label)
            }
        } else {
            TextButton(enabled = enabled, onClick = { channel?.invokeMethod("action", id) }) {
                Text(label, color = if (enabled) accent else Color.Unspecified)
            }
        }
    }
}

// Colours come as ARGB, which a Long carries when the top bit is set.
internal fun argb(n: Number) = Color(n.toLong().toInt())

// Our icon names (see nativeIconName in native_top_bar.dart) to Material icons.
internal fun nativeIcon(name: String?): ImageVector? = when (name) {
    "add" -> Icons.Filled.Add
    "delete" -> Icons.Filled.Delete
    "edit" -> Icons.Filled.Edit
    "more" -> Icons.Filled.MoreVert
    "close" -> Icons.Filled.Close
    "search" -> Icons.Filled.Search
    "burned" -> Icons.Filled.LocalFireDepartment
    "settings" -> Icons.Filled.Settings
    "stats" -> Icons.Filled.BarChart
    "undo" -> Icons.AutoMirrored.Filled.Undo
    "study" -> Icons.Filled.School
    "history" -> Icons.Filled.History
    "decks" -> Icons.Filled.Layers
    "suspend" -> Icons.Filled.PauseCircle
    "bury" -> Icons.Filled.VisibilityOff
    "move" -> Icons.AutoMirrored.Filled.DriveFileMove
    "tag" -> Icons.AutoMirrored.Filled.Label
    else -> null
}
