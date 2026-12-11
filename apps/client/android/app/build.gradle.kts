import java.util.Base64

plugins {
    id("com.android.application")
    // Compose for the native tab bar (MainActivity).
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// MEMUKI_CHANNEL from the --dart-define flags, which Flutter hands Gradle
// base64-encoded and comma-separated.
val channel = (findProperty("dart-defines") as String?).orEmpty().split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .firstOrNull { it.startsWith("MEMUKI_CHANNEL=") }
    ?.substringAfter("=").orEmpty()

android {
    namespace = "net.memuki.memuki"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "net.memuki.memuki"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Each channel has its own launcher icon (tool/generate_icons.sh);
        // local builds, without a channel, a grey one.
        manifestPlaceholders["appIcon"] = when (channel) {
            "release" -> "@mipmap/ic_launcher"
            "preview" -> "@mipmap/ic_launcher_preview"
            "dev" -> "@mipmap/ic_launcher_dev"
            "beta", "rc" -> "@mipmap/ic_launcher_beta"
            else -> "@mipmap/ic_launcher_local"
        }
    }

    // The upload key, from the environment in CI (release-client.yml). Play
    // App Signing re-signs with the app key. Without it, release builds use
    // the debug key, so `flutter run --release` works locally.
    val uploadKeystore = System.getenv("MEMUKI_UPLOAD_KEYSTORE")
    signingConfigs {
        if (uploadKeystore != null) {
            create("upload") {
                storeFile = file(uploadKeystore)
                storePassword = System.getenv("MEMUKI_UPLOAD_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("MEMUKI_UPLOAD_KEY_ALIAS")
                keyPassword = System.getenv("MEMUKI_UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (uploadKeystore != null) "upload" else "debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Custom Tabs for sign-in (MainActivity).
    implementation("androidx.browser:browser:1.8.0")
    // Sign in with Google (MainActivity).
    implementation("androidx.credentials:credentials:1.5.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.5.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
    // The native tab bar (MainActivity).
    implementation(platform("androidx.compose:compose-bom:2025.06.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
}
