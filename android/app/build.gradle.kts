plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "de.fabs.dreamfall"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "de.fabs.dreamfall"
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

    val releaseKeystorePath: String? = System.getenv("DREAMFALL_KEYSTORE_PATH")
    val hasReleaseKeystore = !releaseKeystorePath.isNullOrBlank() && file(releaseKeystorePath).exists()

    signingConfigs {
        create("release") {
            if (hasReleaseKeystore) {
                storeFile = file(releaseKeystorePath!!)
                storeType = "pkcs12"
                storePassword = System.getenv("DREAMFALL_STORE_PASSWORD")
                keyAlias = System.getenv("DREAMFALL_KEY_ALIAS")
                keyPassword = System.getenv("DREAMFALL_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Fester Release-Key (D3), wenn per Env vorhanden; sonst Debug-Fallback für lokale Builds.
            // Review R1-12: Fallback darf nicht still passieren — sonst lässt sich die APK später
            // nicht über eine regulär signierte Version installieren (Android verweigert das Update).
            // Review R3-05: In der CI (CI=true) gibt es keinen Fallback — dort bricht der Build ab,
            // damit nie eine debug-signierte „Release“-APK entstehen kann. Lokal bleibt der laute
            // Warnhinweis, weil ohne Keystore sonst gar kein Release-Build möglich wäre.
            val inCi = !System.getenv("CI").isNullOrBlank()
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else if (inCi) {
                throw GradleException(
                    "FEHLER: Kein Release-Keystore gesetzt (DREAMFALL_KEYSTORE_PATH fehlt oder Datei " +
                        "fehlt) — in der CI (CI=true) wird bewusst KEIN debug-signierter Release-Build " +
                        "erzeugt (Review R3-05). Secrets im Workflow prüfen."
                )
            } else {
                logger.warn(
                    "WARNUNG: Kein Release-Keystore gesetzt (DREAMFALL_KEYSTORE_PATH fehlt) — " +
                        "dieser Release-Build ist mit dem DEBUG-Schlüssel signiert und kann NICHT " +
                        "über eine reguläre Dreamfall-Installation installiert werden (Review R1-12)."
                )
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
