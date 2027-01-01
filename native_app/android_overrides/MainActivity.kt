// Actividad principal de Android para Native Notes.
// Expone el canal `com.nativenotes.app/startup_metrics` para reportar el tiempo
// real transcurrido desde que Android creó el proceso (`Process.getStartElapsedRealtime`)
// hasta la apertura de la actividad y el primer fotograma de Flutter.
package __PACKAGE_NAME__

import android.os.Build
import android.os.Bundle
import android.os.Process
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var activityCreateElapsedMs: Long = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        activityCreateElapsedMs = SystemClock.elapsedRealtime()
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.nativenotes.app/startup_metrics",
        ).setMethodCallHandler { call, result ->
            if (call.method == "getStartupTimings") {
                val now = SystemClock.elapsedRealtime()
                val processStart = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    Process.getStartElapsedRealtime()
                } else {
                    activityCreateElapsedMs
                }
                val data = hashMapOf<String, Any>(
                    "processToActivityMs" to (activityCreateElapsedMs - processStart).coerceAtLeast(0L),
                    "processToNowMs" to (now - processStart).coerceAtLeast(0L),
                    "sdkInt" to Build.VERSION.SDK_INT,
                    "deviceLabel" to "${Build.MANUFACTURER} ${Build.MODEL}".trim(),
                    "primaryAbi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown"),
                )
                result.success(data)
            } else {
                result.notImplemented()
            }
        }
    }
}
