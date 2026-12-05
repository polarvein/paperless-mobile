package de.astubenbord.paperless_mobile

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    // Created at construction time: it registers an activity result launcher,
    // which is only allowed before the activity is started.
    private val googleDocumentScanner = GoogleDocumentScanner(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        googleDocumentScanner.attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}
