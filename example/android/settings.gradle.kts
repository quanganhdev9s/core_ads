pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.0.1" apply false
    id("org.jetbrains.kotlin.android") version "2.3.20" apply false
}

// core_ads chỉ chạy với GMA Next-Gen SDK trên Android: luôn bật USE_NEXT_GEN_SDK cho google_mobile_ads, kể cả khi
// chạy từ IDE hay quên --dart-define. Flutter truyền dart-define cho Gradle qua property `dart-defines` (mỗi mục mã
// hoá base64, cách nhau bởi dấu phẩy); thêm mục này vào trước khi build script của từng project chạy.
gradle.beforeProject {
    val nextGen = java.util.Base64.getEncoder().encodeToString("USE_NEXT_GEN_SDK=true".toByteArray())
    val defines = findProperty("dart-defines")?.toString().orEmpty()
    if (nextGen !in defines.split(',')) {
        extensions.extraProperties["dart-defines"] = if (defines.isEmpty()) nextGen else "$defines,$nextGen"
    }
}

include(":app")
