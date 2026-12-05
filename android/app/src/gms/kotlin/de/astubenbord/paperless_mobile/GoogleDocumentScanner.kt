package de.astubenbord.paperless_mobile

import android.app.Activity
import androidx.activity.ComponentActivity
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Google Play services implementation of the "Google document scanner"
 * channel, backed by the ML Kit document scanner.
 *
 * Only compiled when the app is built with `-PpaperlessGms=true` (see
 * `android/app/gms.gradle.kts`). The default build uses the stub in
 * `src/foss`, which keeps GitHub/F-Droid builds free of Google Play services.
 *
 * Must be constructed while the activity is being created (e.g. as a property
 * initializer), because it registers an activity result launcher.
 */
class GoogleDocumentScanner(private val activity: ComponentActivity) {
    private var pendingResult: MethodChannel.Result? = null

    private val launcher =
        activity.registerForActivityResult(
            ActivityResultContracts.StartIntentSenderForResult(),
        ) { activityResult ->
            val result = pendingResult ?: return@registerForActivityResult
            pendingResult = null
            if (activityResult.resultCode != Activity.RESULT_OK) {
                // User cancelled.
                result.success(null)
                return@registerForActivityResult
            }
            val scanResult =
                GmsDocumentScanningResult.fromActivityResultIntent(activityResult.data)
            val paths = scanResult?.pages?.mapNotNull { it.imageUri.path } ?: emptyList()
            result.success(paths)
        }

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(isAvailable())
                "scan" ->
                    scan(
                        pageLimit = call.argument<Int>("pageLimit") ?: 1,
                        allowGalleryImport = call.argument<Boolean>("allowGalleryImport") ?: true,
                        result = result,
                    )
                else -> result.notImplemented()
            }
        }
    }

    private fun isAvailable(): Boolean =
        GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(activity) ==
            ConnectionResult.SUCCESS

    private fun scan(
        pageLimit: Int,
        allowGalleryImport: Boolean,
        result: MethodChannel.Result,
    ) {
        if (pendingResult != null) {
            result.error("IN_PROGRESS", "A scan is already in progress", null)
            return
        }
        val options =
            GmsDocumentScannerOptions
                .Builder()
                .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
                .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
                .setGalleryImportAllowed(allowGalleryImport)
                .setPageLimit(pageLimit)
                .build()
        pendingResult = result
        GmsDocumentScanning
            .getClient(options)
            .getStartScanIntent(activity)
            .addOnSuccessListener { intentSender ->
                launcher.launch(IntentSenderRequest.Builder(intentSender).build())
            }.addOnFailureListener { e ->
                pendingResult = null
                result.error("UNAVAILABLE", e.message, null)
            }
    }

    companion object {
        const val CHANNEL = "paperless_mobile/google_document_scanner"
    }
}
