plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Clave de Google Maps para Android: se lee al compilar de `.secrets/maps.txt`
// (raíz del repositorio, ignorado por git), línea `android=...`. Sin el archivo
// queda el marcador y el mapa no carga, pero la app compila igual.
fun claveMapsAndroid(): String {
    val archivo = rootProject.file("../../../.secrets/maps.txt")
    if (!archivo.exists()) return "TU_API_KEY_DE_GOOGLE_MAPS"
    return archivo.readLines()
        .map { it.trim() }
        .firstOrNull { it.startsWith("android=") }
        ?.removePrefix("android=")
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
        ?: "TU_API_KEY_DE_GOOGLE_MAPS"
}

android {
    namespace = "co.transporteu.movil"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "co.transporteu.movil"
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
        manifestPlaceholders["MAPS_API_KEY"] = claveMapsAndroid()
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
