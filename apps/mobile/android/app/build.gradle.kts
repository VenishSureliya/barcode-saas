import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// `key.properties` is written by CI (from repository secrets) and, on a
// developer machine, points at the same keystore. A release must use it: the
// debug key is public and per machine, so a debug-signed "release" cannot
// update the installed app, and anyone can sign a payload the phone would
// accept as the same app. Pass -PallowDebugSigning=true only for a throwaway
// build you will never install over a real one.
val keyProperties = Properties()
val keyPropertiesFile = rootProject.file("key.properties")
val allowDebugSigning = providers.gradleProperty("allowDebugSigning")
    .map(String::toBoolean)
    .getOrElse(false)
if (keyPropertiesFile.exists()) {
    keyPropertiesFile.inputStream().use(keyProperties::load)
}

gradle.taskGraph.whenReady {
    val packagesRelease = allTasks.any { task ->
        task.name.startsWith("package") && task.name.contains("Release")
    }
    if (packagesRelease && !keyPropertiesFile.exists() && !allowDebugSigning) {
        throw GradleException(
            "No apps/mobile/android/key.properties, so a release APK would be " +
                "signed with the debug key. That build can never be updated and " +
                "is signed with a key anyone has. Write key.properties (see " +
                "docs/RELEASING.md), or pass -PallowDebugSigning=true for a " +
                "throwaway build.",
        )
    }
}

android {
    namespace = "com.gstock.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The package name is the app's identity to Android: a new value is a
        // different app and cannot update the one already installed. Changing
        // it costs one uninstall + reinstall per phone, so it is a release
        // decision, not a rename. `namespace` only scopes generated R class
        // names and can change freely.
        applicationId = "com.gstock.app"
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
        if (keyPropertiesFile.exists()) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The guard above aborts before packaging unless key.properties
            // exists or debug signing was asked for by name.
            signingConfig = if (keyPropertiesFile.exists()) {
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
