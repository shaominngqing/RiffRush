import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = rootProject.file(System.getenv("RIFFRUSH_ANDROID_SIGNING_PROPERTIES") ?: "key.properties")
val releaseKeys = Properties().apply {
    if (signingFile.isFile) signingFile.inputStream().use { load(it) }
}

android {
    namespace = "app.riffrush.riffrush"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Isolated native audio checks must never replace the user's installed game.
        val playlistPreview = System.getenv("RIFFRUSH_PLAYLIST_PREVIEW") == "1"
        applicationId = when {
            playlistPreview -> "app.riffrush.playlistpreview"
            System.getenv("RIFFRUSH_AUDIO_PROBE") == "1" -> "app.riffrush.audio_probe"
            else -> "app.riffrush.riffrush"
        }
        manifestPlaceholders["appLabel"] = if (playlistPreview) "RiffRush 歌单体验" else "RiffRush"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseKeys.getProperty("storeFile")?.let { rootProject.file(it) }
            storePassword = releaseKeys.getProperty("storePassword")
            keyAlias = releaseKeys.getProperty("keyAlias")
            keyPassword = releaseKeys.getProperty("keyPassword")
        }
    }
    buildTypes.getByName("release").signingConfig = signingConfigs.getByName("release")
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        check(listOf("storeFile", "storePassword", "keyAlias", "keyPassword").all {
            !releaseKeys.getProperty(it).isNullOrBlank()
        }) { "Android release signing requires storeFile, storePassword, keyAlias and keyPassword in $signingFile. See mobile/README.md." }
    }
}

flutter {
    source = "../.."
}
