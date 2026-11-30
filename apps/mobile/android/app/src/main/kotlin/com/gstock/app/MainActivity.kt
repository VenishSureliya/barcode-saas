package com.gstock.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The native half of the in-app updater: read the installed version, hand Dart
 * a cache directory, and open Android's installer for a verified APK.
 *
 * A method channel rather than a plugin: it is three calls, and the Android
 * install intent stays in the one place that can grant it.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> result.success(version())
                    "cacheDir" -> result.success(cacheDir.absolutePath)
                    "install" -> install(call.argument<String>("path"), result)
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun version(): Map<String, Any> {
        val info = packageManager.getPackageInfo(packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode.toInt()
        } else {
            info.versionCode
        }
        return mapOf("name" to (info.versionName ?: ""), "code" to code)
    }

    /**
     * Android refuses an install from a sideloaded app until the person allows
     * this app as a source. That grant is one-time and per app, so the updater
     * asks for it once and the Dart side retries by itself on return.
     */
    private fun install(path: String?, result: MethodChannel.Result) {
        val file = path?.let(::File)
        if (file == null || !file.exists()) {
            result.error("missing", "The downloaded update is gone.", null)
            return
        }

        // API 26 replaced the global "unknown sources" switch with a per-app
        // grant; before that the installer handles it without asking us.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            // Reply first: the settings screen takes focus immediately.
            result.success("permission")
            openInstallPermissionSettings()
            return
        }

        try {
            val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success("launched")
        } catch (error: Exception) {
            result.error("install", error.message, null)
        }
    }

    private fun openInstallPermissionSettings() {
        val perApp = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:$packageName"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(perApp)
        } catch (_: ActivityNotFoundException) {
            // Some OEM skins (MIUI included) rename that screen. The app's own
            // details page always exists and links to the same switch.
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
