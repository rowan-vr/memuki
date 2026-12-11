package net.memuki.memuki

import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import io.flutter.FlutterInjector

// The app's own fonts (see pubspec.yaml and memuki_type.dart), read from
// Flutter's assets, so the native bars match the pages: headings in Zen
// Maru Gothic, everything else in Noto Sans JP.
object AppFonts {
    private fun key(asset: String) =
        FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)

    @OptIn(ExperimentalTextApi::class)
    @Composable
    fun typography(): Typography {
        val assets = LocalContext.current.assets
        return remember(assets) {
            val noto = key("assets/fonts/NotoSansJP/NotoSansJP-Variable.ttf")
            val body = FontFamily(
                listOf(400, 500, 600, 700).map { w ->
                    Font(noto, assets, FontWeight(w), variationSettings = FontVariation.Settings(FontVariation.weight(w)))
                },
            )
            val heading = FontFamily(
                Font(key("assets/fonts/ZenMaruGothic/ZenMaruGothic-Bold.ttf"), assets, FontWeight.Bold),
            )
            fun TextStyle.inBody() = copy(fontFamily = body)
            val t = Typography()
            t.copy(
                // The top bar's title.
                titleLarge = t.titleLarge.copy(fontFamily = heading, fontWeight = FontWeight.Bold),
                bodyLarge = t.bodyLarge.inBody(),
                bodyMedium = t.bodyMedium.inBody(),
                bodySmall = t.bodySmall.inBody(),
                labelLarge = t.labelLarge.inBody(),
                labelMedium = t.labelMedium.inBody(),
                labelSmall = t.labelSmall.inBody(),
            )
        }
    }
}
