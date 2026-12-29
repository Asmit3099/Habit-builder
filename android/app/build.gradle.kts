import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: create android/key.properties (never commit it):
//   storePassword=...
//   keyPassword=...
//   keyAlias=upload
//   storeFile=C:/path/to/upload-keystore.jks
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.asmit.habit_builder"
    // flutter_local_notifications 23 requires compileSdk 37.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Play Store package name. It can never change after the first upload.
        applicationId = "com.asmit.habitbuilder"
        // Android 8.0 (API 26) and above.
        minSdk = 26
        // Latest API level Google Play requires.
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two apps from the same code. "dev" has its own package name, so it is
    // installed next to the app from Google Play, with its own data. Its name
    // and icon are in src/dev/res.
    flavorDimensions += "app"
    productFlavors {
        create("prod") {
            dimension = "app"
        }
        create("dev") {
            dimension = "app"
            applicationIdSuffix = ".dev"
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Falls back to debug keys when key.properties is missing so local
            // release builds still work. Play only accepts the upload key.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // Lists in home screen widgets.
    implementation("androidx.core:core-remoteviews:1.1.0")
    // Google Play's own rating card. It talks to the Play Store app, so
    // Habit Builder still needs no internet permission.
    implementation("com.google.android.play:review:2.0.2")
    // Google Play's own update page, for mandatory updates. Also through the
    // Play Store app, without internet permission.
    implementation("com.google.android.play:app-update:2.1.0")
    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}
