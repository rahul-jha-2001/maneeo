import java.io.FileInputStream
import java.util.Base64
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing material lives in android/key.properties, which is git-ignored.
// Without it the release build falls back to the debug key so local
// `flutter run --release` keeps working; that artifact is NOT publishable.
// See docs/compliance/android-release-signing.md for how to generate it.
val keystorePropertiesFile = rootProject.file(
    providers.gradleProperty("maneeoKeyPropertiesFile").orNull ?: "key.properties",
)
val hasReleaseSigning = keystorePropertiesFile.exists()
val keystoreProperties = Properties().apply {
    if (hasReleaseSigning) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

val releaseBundleRequested = gradle.startParameter.taskNames.any { taskName ->
    taskName.substringAfterLast(':').equals("bundleRelease", ignoreCase = true)
}

if (releaseBundleRequested) {
    val dartDefines = providers.gradleProperty("dart-defines").orNull
        ?.split(',')
        ?.filter { it.isNotBlank() }
        ?.associate { encoded ->
            val decoded = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
            val separator = decoded.indexOf('=')
            if (separator < 1) decoded to "" else decoded.substring(0, separator) to decoded.substring(separator + 1)
        }
        .orEmpty()
    val apiBaseUrl = dartDefines["API_BASE_URL"]
    if (apiBaseUrl.isNullOrBlank()) {
        throw GradleException(
            "Play bundle requires --dart-define=API_BASE_URL=https://...",
        )
    }
    if (!apiBaseUrl.startsWith("https://")) {
        throw GradleException(
            "Play bundle requires an HTTPS API_BASE_URL; got $apiBaseUrl",
        )
    }
    if (!hasReleaseSigning) {
        throw GradleException(
            "Play bundle requires android/key.properties and an upload keystore",
        )
    }
    val missingSigningProperties = listOf(
        "keyAlias",
        "keyPassword",
        "storeFile",
        "storePassword",
    ).filter { keystoreProperties.getProperty(it).isNullOrBlank() }
    if (missingSigningProperties.isNotEmpty()) {
        throw GradleException(
            "Play bundle signing configuration is missing: " +
                missingSigningProperties.joinToString(", "),
        )
    }
}

android {
    namespace = "com.maneeo.store"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.maneeo.store"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile")
                require(!storeFilePath.isNullOrBlank()) {
                    "key.properties is missing 'storeFile'."
                }
                val resolvedStoreFile = file(storeFilePath)
                require(resolvedStoreFile.exists()) {
                    "key.properties 'storeFile' does not exist: $storeFilePath"
                }
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = resolvedStoreFile
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // Play requires an artifact signed with a real upload key tied to
            // Play App Signing. Debug signing is a local-development fallback only.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

// ML Kit's linkfirebase pulls the legacy firebase-iid, whose classes
// firebase-messaging already bundles; keeping both fails the duplicate-class check.
configurations.all {
    exclude(group = "com.google.firebase", module = "firebase-iid")
}
