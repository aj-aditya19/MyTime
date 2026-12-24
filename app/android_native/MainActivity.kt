// Replace android/app/src/main/kotlin/<your/package>/MainActivity.kt with this file.
// IMPORTANT: the first line must match YOUR package. Open your existing MainActivity.kt,
// copy its `package ...` line and use it here instead of the line below.
package com.example.time_tracker

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "time_tracker/usage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(hasPermission())
                    "getDeviceId" -> result.success(
                        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
                    )
                    "openSettings" -> {
                        val base = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try {
                            // jumps straight to this app's switch on newer Android versions
                            startActivity(Intent(base).setData(Uri.parse("package:$packageName")))
                        } catch (e: Exception) {
                            startActivity(base)
                        }
                        result.success(null)
                    }
                    "getUsage" -> {
                        val start = (call.argument<Number>("start") ?: 0).toLong()
                        val end = (call.argument<Number>("end") ?: 0).toLong()
                        Thread {
                            val data = try {
                                queryUsage(start, end)
                            } catch (e: Exception) {
                                emptyList()
                            }
                            runOnUiThread { result.success(data) }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = appOps.checkOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName
        )
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            checkCallingOrSelfPermission(android.Manifest.permission.PACKAGE_USAGE_STATS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    /** Foreground time per app between start and end, from usage events. */
    private fun queryUsage(start: Long, end: Long): List<Map<String, Any>> {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val events = usm.queryEvents(start, end)
        val ev = UsageEvents.Event()
        val open = HashMap<String, Long>()
        val total = HashMap<String, Long>()

        fun close(pkg: String, at: Long) {
            val s = open.remove(pkg) ?: return
            if (at > s) total[pkg] = (total[pkg] ?: 0L) + (at - s)
        }

        while (events.hasNextEvent()) {
            events.getNextEvent(ev)
            val pkg = ev.packageName ?: continue
            when (ev.eventType) {
                1 -> open[pkg] = ev.timeStamp                 // moved to foreground / resumed
                2, 23 -> close(pkg, ev.timeStamp)             // moved to background / paused / stopped
                16, 26 -> for (p in open.keys.toList()) close(p, ev.timeStamp) // screen off / shutdown
            }
        }
        for (p in open.keys.toList()) close(p, end)

        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val skip = packageManager.queryIntentActivities(home, 0)
            .map { it.activityInfo.packageName }
            .toMutableSet()
        skip.add("com.android.systemui")

        val pm = packageManager
        val out = ArrayList<Map<String, Any>>()
        for ((pkg, ms) in total) {
            if (ms < 5000 || skip.contains(pkg)) continue
            val label = try {
                pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
            } catch (e: Exception) {
                pkg
            }
            out.add(mapOf("package" to pkg, "label" to label, "ms" to ms))
        }
        return out
    }
}
