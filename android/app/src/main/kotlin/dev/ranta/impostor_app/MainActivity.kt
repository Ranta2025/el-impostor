package dev.ranta.impostor_app

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Bridges the in-app updater (S14) and the system share sheet. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "impostor/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appVersion" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode.toInt()
                        } else {
                            @Suppress("DEPRECATION")
                            info.versionCode
                        }
                        result.success(mapOf("name" to (info.versionName ?: ""), "code" to code))
                    }
                    "cacheDir" -> result.success(cacheDir?.absolutePath)
                    "deviceInfo" -> result.success(
                        "${Build.MANUFACTURER} ${Build.MODEL} · Android ${Build.VERSION.RELEASE}"
                    )
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("bad_args", "path is required", null)
                        } else {
                            result.success(installApk(File(path)))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "impostor/share")
            .setMethodCallHandler { call, result ->
                val text = call.argument<String>("text") ?: ""
                when (call.method) {
                    "shareText" -> result.success(shareText(text))
                    "shareImage" -> {
                        val png = call.argument<ByteArray>("png")
                        if (png == null) {
                            result.error("bad_args", "png is required", null)
                        } else {
                            result.success(shareImage(png, text))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun shareText(text: String): Boolean =
        openShareSheet(
            Intent(Intent.ACTION_SEND)
                .setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, text)
        )

    /** Writes the image to the cache and lends it to whichever app is chosen. */
    private fun shareImage(png: ByteArray, text: String): Boolean {
        val uri = try {
            val folder = File(cacheDir, "shares").apply { mkdirs() }
            val file = File(folder, "resultado.png").apply { writeBytes(png) }
            FileProvider.getUriForFile(this, "$packageName.updates", file)
        } catch (e: Exception) {
            return false
        }
        val send = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .putExtra(Intent.EXTRA_TEXT, text)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(null, uri)
        return openShareSheet(send)
    }

    private fun openShareSheet(send: Intent): Boolean =
        try {
            startActivity(Intent.createChooser(send, null))
            true
        } catch (e: Exception) {
            false
        }

    /** Opens the system installer, or the permission screen the first time. */
    private fun installApk(apk: File): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
            )
            return "permission"
        }
        return try {
            val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
            startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            "started"
        } catch (e: Exception) {
            "error"
        }
    }
}
