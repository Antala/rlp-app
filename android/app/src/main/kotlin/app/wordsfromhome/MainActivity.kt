package app.wordsfromhome

import android.net.ConnectivityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.wordsfromhome/network")
            .setMethodCallHandler { call, result ->
                if (call.method != "isMetered") return@setMethodCallHandler result.notImplemented()
                result.success(getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered)
            }
    }
}
