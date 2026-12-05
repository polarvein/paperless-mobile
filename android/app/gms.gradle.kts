// Google Play services dependencies, only applied when building with
// -PpaperlessGms=true (see build.gradle.kts). Default builds (GitHub releases,
// F-Droid) never apply this file and contain no Google Play services code.
dependencies {
    "implementation"("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
}
