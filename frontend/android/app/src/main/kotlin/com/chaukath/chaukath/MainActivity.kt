package com.chaukath.chaukath

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Session
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.chaukath.room_scanner"
    private val MEDIA_CHANNEL = "com.chaukath.media"
    private val AR_MEASURE_REQ = 4102
    private var pendingScanResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImageBytes" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "chaukath_${System.currentTimeMillis()}.jpg"
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        result.success(saveImageToGallery(bytes, fileName))
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkCapabilities" -> {
                        result.success(detectArCoreCapabilities())
                    }
                    "startNativeScan" -> {
                        if (pendingScanResult != null) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        pendingScanResult = result
                        val intent = Intent(this, ArMeasureActivity::class.java)
                        startActivityForResult(intent, AR_MEASURE_REQ)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == AR_MEASURE_REQ) {
            val cb = pendingScanResult
            pendingScanResult = null
            if (cb == null) return
            if (resultCode == Activity.RESULT_OK && data != null) {
                val arr = data.getFloatArrayExtra("measurementsFt") ?: floatArrayOf()
                cb.success(
                    mapOf(
                        "sensorType" to (data.getStringExtra("sensorType") ?: "arcore_depth"),
                        "lengthFt" to data.getDoubleExtra("lengthFt", 0.0),
                        "widthFt" to data.getDoubleExtra("widthFt", 0.0),
                        "heightFt" to data.getDoubleExtra("heightFt", 0.0),
                        "measurementsFt" to arr.map { it.toDouble() },
                    )
                )
            } else {
                cb.success(null)
            }
        }
    }

    private fun detectArCoreCapabilities(): Map<String, Any> {
        val hasArFeature = packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_AR)
        val availability = try {
            ArCoreApk.getInstance().checkAvailability(this)
        } catch (_: Throwable) {
            ArCoreApk.Availability.UNKNOWN_ERROR
        }
        val arSupported = availability.isSupported
        var depthSupported = false
        if (arSupported) {
            var session: Session? = null
            try {
                session = Session(this)
                depthSupported = session.isDepthModeSupported(Config.DepthMode.AUTOMATIC)
            } catch (_: Throwable) {
                // Camera permission or Play Services for AR install may be pending
            } finally {
                try {
                    session?.close()
                } catch (_: Throwable) {}
            }
        }
        val statusMsg = when {
            depthSupported ->
                "ARCore Depth API supported on this device. Guided 4-Wall capture active (point-to-point AR measurement coming in Phase C2)."
            arSupported ->
                "ARCore supported (no automatic Depth API). Using Guided 4-Wall Capture for accurate openings."
            hasArFeature ->
                "AR hardware detected — install Google Play Services for AR to enable ARCore. Using Guided 4-Wall Capture."
            else ->
                "Standard Android camera (no LiDAR / ARCore). Using Guided 4-Wall Capture with exact opening math."
        }
        return mapOf(
            "platform" to "android",
            "hasLiDAR" to false,
            "arCoreSupported" to arSupported,
            "depthApiSupported" to depthSupported,
            "statusMessage" to statusMsg,
        )
    }

    private fun saveImageToGallery(bytes: ByteArray, fileName: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                    put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Chaukath")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return false
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return false
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                true
            } else {
                @Suppress("DEPRECATION")
                val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Chaukath")
                if (!dir.exists()) dir.mkdirs()
                val file = File(dir, fileName)
                FileOutputStream(file).use { it.write(bytes) }
                true
            }
        } catch (_: Throwable) {
            false
        }
    }
}
