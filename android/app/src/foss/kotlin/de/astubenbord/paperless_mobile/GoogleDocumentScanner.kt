package de.astubenbord.paperless_mobile

import androidx.activity.ComponentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Default (FOSS) implementation of the "Google document scanner" channel:
 * always reports the scanner as unavailable, so the app only offers its
 * built-in scanner. The Google Play services implementation lives in
 * `src/gms` and is only compiled with `-PpaperlessGms=true`.
 */
@Suppress("UNUSED_PARAMETER")
class GoogleDocumentScanner(activity: ComponentActivity) {
    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(false)
                "scan" -> result.error("UNAVAILABLE", "Not included in this build", null)
                else -> result.notImplemented()
            }
        }
    }

    companion object {
        const val CHANNEL = "paperless_mobile/google_document_scanner"
    }
}
