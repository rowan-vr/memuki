package net.memuki.memuki

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Circle
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.outlined.Code
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Layers
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import io.flutter.plugin.common.MethodChannel

// The system tab bar Flutter asks for on the "memuki/tabs" channel (see
// NativeTabBar in lib/presentation/shell/native_tab_bar.dart): "show" with
// the tabs, the selected one and the app's colours, or "hide". Answers
// with "select" when a tab is tapped and "inset" with the bar's height.
class NativeTabs {
    private class Tabs(
        val icons: List<String>,
        val labels: List<String>,
        val selected: Int,
        val dark: Boolean,
        val accent: Color,
        val background: Color,
        val text: Color,
    )

    private var tabs by mutableStateOf<Tabs?>(null)
    private var channel: MethodChannel? = null
    private var inset = -1f

    fun attach(channel: MethodChannel) {
        this.channel = channel
        channel.setMethodCallHandler { call, result ->
            tabs = if (call.method == "show") {
                val list = call.argument<List<Map<String, String>>>("tabs")!!
                Tabs(
                    icons = list.map { it["icon"]!! },
                    labels = list.map { it["label"]!! },
                    selected = call.argument<Int>("selected")!!,
                    dark = call.argument<Boolean>("dark")!!,
                    accent = argb(call.argument<Number>("accent")!!),
                    background = argb(call.argument<Number>("background")!!),
                    text = argb(call.argument<Number>("text")!!),
                )
            } else null
            result.success(null)
        }
    }

    // Colours come as ARGB, which a Long carries when the top bit is set.
    private fun argb(n: Number) = Color(n.toLong().toInt())

    private fun report(height: Float) {
        if (height == inset) return
        inset = height
        channel?.invokeMethod("inset", height.toDouble())
    }

    @Composable
    fun Bar() {
        val tabs = tabs
        if (tabs == null) {
            SideEffect { report(0f) }
            return
        }
        val density = LocalDensity.current
        val base = if (tabs.dark) darkColorScheme() else lightColorScheme()
        MaterialTheme(colorScheme = base.copy(primary = tabs.accent)) {
            NavigationBar(
                containerColor = tabs.background,
                modifier = Modifier.onSizeChanged { report(it.height / density.density) },
            ) {
                tabs.labels.forEachIndexed { i, label ->
                    val selected = i == tabs.selected
                    NavigationBarItem(
                        selected = selected,
                        onClick = {
                            // Moves at once; Flutter's next "show" confirms it.
                            this@NativeTabs.tabs = Tabs(tabs.icons, tabs.labels, i, tabs.dark, tabs.accent, tabs.background, tabs.text)
                            channel?.invokeMethod("select", i)
                        },
                        icon = { Icon(icon(tabs.icons[i], selected), contentDescription = null) },
                        label = { Text(label) },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = tabs.accent,
                            selectedTextColor = tabs.accent,
                            indicatorColor = tabs.accent.copy(alpha = 0.16f),
                            unselectedIconColor = tabs.text,
                            unselectedTextColor = tabs.text,
                        ),
                    )
                }
            }
        }
    }

    private fun icon(name: String, selected: Boolean): ImageVector = when (name) {
        "home" -> if (selected) Icons.Filled.Home else Icons.Outlined.Home
        "decks" -> if (selected) Icons.Filled.Layers else Icons.Outlined.Layers
        "browse" -> if (selected) Icons.Filled.Search else Icons.Outlined.Search
        "stats" -> if (selected) Icons.Filled.BarChart else Icons.Outlined.BarChart
        "settings" -> if (selected) Icons.Filled.Settings else Icons.Outlined.Settings
        "developer" -> if (selected) Icons.Filled.Code else Icons.Outlined.Code
        else -> if (selected) Icons.Filled.Circle else Icons.Outlined.Circle
    }
}
