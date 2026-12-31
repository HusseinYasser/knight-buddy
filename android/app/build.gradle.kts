plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.husseinyasser.knightbuddy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent: with another ID, phones treat it as a different app.
        applicationId = "io.github.husseinyasser.knightbuddy"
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

    buildTypes {
        release {
            // Your own builds get this computer's debug key, so they can be
            // installed. Releases are built unsigned and signed afterwards.
            val unsigned = providers.gradleProperty("unsigned").isPresent
            signingConfig = if (unsigned) null else signingConfigs.getByName("debug")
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

// The board library (chessground) ships about 40 piece sets and many board
// pictures. The app offers these sets and draws its own board, so the rest is
// left out of the app. Keep in step with `offeredPieceSets` in
// lib/widgets/piece_style.dart (test/bundled_piece_sets_test.dart checks it).
val bundledPieceSets = listOf("merida", "cburnett", "celtic", "fantasy", "rhosgfx", "mpchess")

tasks.withType<com.flutter.gradle.tasks.CopyFlutterAssetsTask>().configureEach {
    val keep = bundledPieceSets
    inputs.property("bundledPieceSets", keep)
    doLast {
        val art = destinationDir.get().asFile.resolve("flutter_assets/packages/chessground/assets")
        art.resolve("boards").deleteRecursively()
        val sets = art.resolve("piece_sets")
        check(keep.all { sets.resolve(it).isDirectory }) { "A bundled piece set is missing in $sets" }
        sets.listFiles()?.filter { it.name !in keep }?.forEach { it.deleteRecursively() }
    }
}
