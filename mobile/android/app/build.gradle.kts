import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Flavors (docs/UPGRADE_PLAN.md, Phase 0; lib/core/config/flavor.dart):
//   dev      com.bhet.bhet.dev      "BHET Dev"   your laptop over plain HTTP
//   staging  com.bhet.bhet.staging  "BHET Beta"  public staging API, HTTPS only
//   prod     com.bhet.bhet          "BHET"       production API, HTTPS only
// Build with e.g. `flutter run --flavor dev --dart-define-from-file=config/dev.json`.
val flavorAppIds = mapOf(
    "dev" to "com.bhet.bhet.dev",
    "staging" to "com.bhet.bhet.staging",
    "prod" to "com.bhet.bhet",
)

// Push notifications are optional. Firebase is configured only when the
// project's google-services.json has been copied here (see README, "Push
// notifications"); without it the app builds and runs with local
// notifications only. The file must list each flavor's application id
// (register the app in the Firebase console, then download the file again);
// a flavor it doesn't list builds without push instead of failing.
val googleServicesFile = file("google-services.json")
val firebasePackages: Set<String> =
    if (googleServicesFile.exists()) {
        Regex("\"package_name\"\\s*:\\s*\"([^\"]+)\"")
            .findAll(googleServicesFile.readText())
            .map { it.groupValues[1] }
            .toSet()
    } else {
        emptySet()
    }
if (googleServicesFile.exists()) {
    apply(plugin = "com.google.gms.google-services")
    flavorAppIds.filterValues { it !in firebasePackages }.forEach { (flavor, appId) ->
        logger.warn(
            "BHET: google-services.json has no app \"$appId\", so the $flavor build " +
                "has no push notifications. Add that Android app in the Firebase " +
                "console and download google-services.json again.",
        )
        val variantPrefix = "process" + flavor.replaceFirstChar { it.uppercase() }
        tasks.matching {
            it.name.startsWith(variantPrefix) && it.name.endsWith("GoogleServices")
        }.configureEach { enabled = false }
    }
}

// Release signing (README, "Release APK"; docs/RELEASE.md): android/key.properties
// points at your own upload keystore. It and every *.jks/*.keystore are
// git-ignored. Without it, dev release builds fall back to the debug key;
// staging and prod release builds stop with an error (see the end of this file).
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}
val hasReleaseKey = keystorePropertiesFile.exists()

android {
    namespace = "com.bhet.bhet"
    // flutter_local_notifications 23 needs compileSdk 37 (Flutter's default is 36).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications on older Android versions.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.bhet.bhet"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appName"] = "BHET Dev"
            // The dev API runs on your laptop over plain HTTP (http://<laptop-ip>:4000).
            manifestPlaceholders["usesCleartextTraffic"] = "true"
        }
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            manifestPlaceholders["appName"] = "BHET Beta"
            manifestPlaceholders["usesCleartextTraffic"] = "false"
        }
        create("prod") {
            dimension = "environment"
            manifestPlaceholders["appName"] = "BHET"
            manifestPlaceholders["usesCleartextTraffic"] = "false"
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Version from the flutter_local_notifications README.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

// Staging and prod release builds must be signed with the real upload key:
// a build signed with the debug key can't be updated by a properly signed one.
gradle.taskGraph.whenReady {
    val needsReleaseKey = allTasks.any {
        Regex("^(assemble|bundle|package)(Staging|Prod)Release$").matches(it.name)
    }
    if (needsReleaseKey && !hasReleaseKey) {
        throw GradleException(
            "Staging and prod release builds need android/key.properties " +
                "(your upload keystore; see docs/RELEASE.md). Dev builds work without it.",
        )
    }
}
