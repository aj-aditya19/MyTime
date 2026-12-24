
package com.example.time_tracker

import android.app.AppOpsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CHANNEL = "time_tracker/usage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "hasPermission" -> {
                    result.success(hasUsagePermission())
                }

                "openSettings" -> {
                    try {
                        val appSettingsIntent =
                            Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                                data = Uri.fromParts("package", packageName, null)
                            }
                        try {
                            startActivity(appSettingsIntent)
                        } catch (_: Exception) {
                            startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.message, null)
                    }
                }

                "getUsage" -> {
                    try {
                        if (!hasUsagePermission()) {
                            result.error(
                                "NO_PERMISSION",
                                "Usage access not granted",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        val start = call.argument<Long>("start") ?: 0L
                        val end = call.argument<Long>("end") ?: 0L

                        val manager = getSystemService(
                            Context.USAGE_STATS_SERVICE
                        ) as UsageStatsManager

                        val stats = manager.queryUsageStats(
                            UsageStatsManager.INTERVAL_DAILY,
                            start,
                            end
                        )

                        val output = stats
                            .filter { it.totalTimeInForeground > 0 }
                            .map {
                                mapOf(
                                    "package" to it.packageName,
                                    "label" to it.packageName,
                                    "ms" to it.totalTimeInForeground
                                )
                            }

                        result.success(output)

                    } catch (e: Exception) {
                        result.error("USAGE_ERROR", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun hasUsagePermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE)
                as AppOpsManager

        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }

        return mode == AppOpsManager.MODE_ALLOWED
    }
}
