import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// A second copy of the app, "Together 2", that stands beside the first on the same
// phone, so that one person can try both sides of a pair:
//   flutter build apk --release -P secondCopy=true
val secondCopy = providers.gradleProperty("secondCopy").orNull == "true"

android {
    namespace = "com.example.together"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.together"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // local_auth, geolocator and flutter_foreground_task need API 23+.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the -P force-version-code-ignoring-abi=true
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        manifestPlaceholders["appLabel"] = if (secondCopy) "Together 2" else "Together"
        if (secondCopy) applicationIdSuffix = ".second"
    }

    // The same logo on another colour, to tell the two apart.
    if (secondCopy) {
        sourceSets.getByName("debug").res.srcDir("src/second/res")
        sourceSets.getByName("release").res.srcDir("src/second/res")
    }

    buildTypes {
        release {
            val keyProperties = Properties()
            val keyPropertiesFile = rootProject.file("key.properties")
            if (keyPropertiesFile.exists()) {
                keyPropertiesFile.inputStream().use { keyProperties.load(it) }
            }
            val keystoreFile = rootProject.file(keyProperties.getProperty("storeFile", ""))

            val ksAlias = keyProperties.getProperty("keyAlias", "")
            val ksStorePassword = keyProperties.getProperty("storePassword", "")
            val ksKeyPassword = keyProperties.getProperty("keyPassword", "")

            // This block is evaluated for EVERY build (also debug). Only fail
            // when a release build is actually requested, so `flutter run`
            // keeps working on a machine without the upload key.
            val releaseRequested = gradle.startParameter.taskNames.any {
                it.contains("release", ignoreCase = true)
            }
            val signingProblem = when {
                !keyPropertiesFile.exists() ->
                    "android/key.properties is missing. Create it with storeFile, keyAlias, storePassword, and keyPassword."
                !keystoreFile.isFile ->
                    "keystore file not found at ${keystoreFile.absolutePath}. Create android/together-upload-key.jks."
                ksAlias.isEmpty() || ksStorePassword.isEmpty() || ksKeyPassword.isEmpty() ->
                    "key.properties is missing keyAlias, storePassword, or keyPassword. Fill in all values in android/key.properties."
                else -> null
            }

            if (signingProblem == null) {
                signingConfig = signingConfigs.create("release") {
                    storeFile = keystoreFile
                    keyAlias = ksAlias
                    storePassword = ksStorePassword
                    keyPassword = ksKeyPassword
                }
            } else if (releaseRequested) {
                throw GradleException("Release signing not configured: $signingProblem")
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
