package nz.co.antala.rlp_app

import android.net.ConnectivityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nz.co.antala.rlp_app/network")
            .setMethodCallHandler { call, result ->
                if (call.method != "isMetered") return@setMethodCallHandler result.notImplemented()
                result.success(getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered)
            }
    }
}
