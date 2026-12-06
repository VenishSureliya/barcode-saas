package com.gstock.app

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The native half of the in-app updater and of the startup permission sheet:
 * read the installed version, hand Dart a cache directory, open Android's
 * installer for a verified APK, and report or request the one grant updates
 * need.
 *
 * Method channels rather than plugins: a handful of calls, and the Android
 * screens stay in the one place that can open them.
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
        // The startup permission sheet. Updates need a Settings switch, while
        // the barcode scanner needs Android's runtime camera dialog; "request"
        // starts whichever one applies and returns, and the platform owns the
        // answer. The camera is only ever used after a scan button is tapped.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/permissions")
            .setMethodCallHandler { call, result ->
                val id = call.argument<String>("id").orEmpty()
                when (call.method) {
                    "status" -> result.success(permissionStatus(id))
                    "request" -> {
                        try {
                            requestPermission(id)
                        } catch (_: Exception) {
                            // No settings screen on this shell; the update flow
                            // still asks in context when one is waiting.
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Android 8 replaced the global "unknown sources" switch with a per-app
     * grant. Before that the installer handles it without asking us, so the
     * permission counts as granted.
     */
    private fun canInstallUpdates(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()

    private fun permissionStatus(id: String): String = when (id) {
        "installUpdates" -> if (canInstallUpdates()) "granted" else "denied"
        "camera" -> if (canUseCamera()) "granted" else "denied"
        else -> "unsupported"
    }

    private fun requestPermission(id: String) {
        when (id) {
            "installUpdates" -> if (!canInstallUpdates()) openInstallPermissionSettings()
            "camera" -> if (!canUseCamera()) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.CAMERA),
                    CAMERA_REQUEST,
                )
            }
        }
    }

    private fun canUseCamera(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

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

        // The same grant the startup sheet asks for. If it is missing, send the
        // person there once and retry from Dart when they come back.
        if (!canInstallUpdates()) {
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

    private companion object {
        const val CAMERA_REQUEST = 4102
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
