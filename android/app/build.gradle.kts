import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "cu.lenier.cashrapido"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    androidResources {
        // El patrón por defecto de AAPT excluye los archivos que empiezan por
        // punto, incluido .env. Sin esto, la app release no encuentra el asset
        // y falla al arrancar al llamar a dotenv.load().
        ignoreAssetsPattern =
            "!.svn:!.git:!.ds_store:!*.scc:<dir>_*:!CVS:!thumbs.db:!picasa.ini:!*~"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlin {
        compilerOptions {
            jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        }
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cu.lenier.cashrapido"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String
        }
    }

 buildTypes {
    getByName("debug") {
        // Firma el debug con el MISMO keystore de release para poder alternar
        // entre `flutter run` (debug) y builds de release sin desinstalar la
        // app. Sin esto, instalar uno sobre el otro falla con
        // INSTALL_FAILED_UPDATE_INCOMPATIBLE y obliga a borrar los datos.
        signingConfig = signingConfigs.getByName("release")
    }
    getByName("release") {
        signingConfig = signingConfigs.getByName("release")
        isMinifyEnabled = true
        isShrinkResources = true
        proguardFiles(
            getDefaultProguardFile("proguard-android-optimize.txt"),
            "proguard-rules.pro"
        )
    }
}
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// Android 15+ requires 16 KB page-size support (Play Store policy).
// Transitive SDKs shipped 4 KB-aligned .so files, so force minimum versions
// that ship 16 KB-aligned native libraries:
//  - ML Kit barcode-scanning 17.3.0 (libbarhopper_v3.so aligned to 16 KB)
//  - CameraX 1.4.2 (libimage_processing_util_jni.so aligned to 16 KB)
configurations.all {
    resolutionStrategy {
        force(
            "com.google.mlkit:barcode-scanning:17.3.0",
            "androidx.camera:camera-core:1.4.2",
            "androidx.camera:camera-camera2:1.4.2",
            "androidx.camera:camera-lifecycle:1.4.2",
        )
    }
}
