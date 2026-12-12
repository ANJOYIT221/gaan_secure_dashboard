package com.gaansecdashboard.gaan_secure_dashboard

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Pont Dart ↔ Android : service de premier plan, notifications, autorisations. */
object GaanBackground {
    const val CH_SERVICE = "gaan_service"
    const val CH_CALL = "gaan_call"
    const val CH_EMERGENCY = "gaan_emergency"
    const val CH_ALERT = "gaan_alert"
    const val SERVICE_ID = 1

    var activity: Activity? = null

    fun attach(ctx: Context, engine: FlutterEngine) {
        createChannels(ctx)
        MethodChannel(engine.dartExecutor.binaryMessenger, "gaan/background").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        val i = Intent(ctx, KeepAliveService::class.java)
                            .putExtra("title", call.argument<String>("title"))
                            .putExtra("text", call.argument<String>("text"))
                        if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
                        result.success(true)
                    }
                    "stop" -> {
                        ctx.stopService(Intent(ctx, KeepAliveService::class.java))
                        result.success(true)
                    }
                    "notify" -> {
                        notify(
                            ctx,
                            call.argument<Int>("id") ?: 100,
                            call.argument<String>("kind") ?: "alert",
                            call.argument<String>("title") ?: "",
                            call.argument<String>("body") ?: "",
                        )
                        result.success(true)
                    }
                    "cancel" -> {
                        nm(ctx).cancel(call.argument<Int>("id") ?: 0)
                        result.success(true)
                    }
                    "bringToFront" -> result.success(bringToFront(ctx))
                    "status" -> result.success(status(ctx))
                    "requestNotifications" -> {
                        val a = activity
                        if (Build.VERSION.SDK_INT >= 33 && a != null) {
                            a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 41)
                        } else {
                            openSettings(ctx, appNotificationSettings(ctx))
                        }
                        result.success(true)
                    }
                    "openBattery" -> {
                        @SuppressLint("BatteryLife")
                        val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${ctx.packageName}"))
                        openSettings(ctx, i)
                        result.success(true)
                    }
                    "openOverlay" -> {
                        openSettings(ctx, Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${ctx.packageName}")))
                        result.success(true)
                    }
                    "openFullScreen" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            openSettings(ctx, Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:${ctx.packageName}")))
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("bg", e.message, null)
            }
        }
    }

    private fun nm(ctx: Context) = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun createChannels(ctx: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val m = nm(ctx)
        fun ch(id: String, name: String, importance: Int, vibrate: Boolean) =
            NotificationChannel(id, name, importance).apply {
                // L'app joue elle-même la sonnerie et l'alarme en boucle.
                setSound(null, null)
                enableVibration(vibrate)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setBypassDnd(id == CH_EMERGENCY)
            }
        m.createNotificationChannels(
            listOf(
                ch(CH_SERVICE, "Connexion active", NotificationManager.IMPORTANCE_LOW, false),
                ch(CH_CALL, "Visiteurs à l'accueil", NotificationManager.IMPORTANCE_HIGH, true),
                ch(CH_EMERGENCY, "Alerte de secours", NotificationManager.IMPORTANCE_HIGH, true),
                ch(CH_ALERT, "Alertes sécurité", NotificationManager.IMPORTANCE_HIGH, true),
            )
        )
    }

    fun openAppIntent(ctx: Context, requestCode: Int): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        return PendingIntent.getActivity(ctx, requestCode, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    @Suppress("DEPRECATION")
    fun builder(ctx: Context, channel: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, channel) else Notification.Builder(ctx)

    @Suppress("DEPRECATION")
    private fun notify(ctx: Context, id: Int, kind: String, title: String, body: String) {
        val channel = when (kind) {
            "call" -> CH_CALL
            "emergency" -> CH_EMERGENCY
            else -> CH_ALERT
        }
        val urgent = kind == "call" || kind == "emergency"
        val b = builder(ctx, channel)
            .setSmallIcon(R.drawable.ic_stat_gaan)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(openAppIntent(ctx, id))
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(if (kind == "call") Notification.CATEGORY_CALL else Notification.CATEGORY_ALARM)
        if (Build.VERSION.SDK_INT < 26) b.setPriority(Notification.PRIORITY_MAX)
        if (kind == "emergency") b.setColor(0xFFD32F2F.toInt())
        if (urgent) {
            b.setOngoing(true)
            // Écran verrouillé ou éteint : ouvre l'app directement.
            b.setFullScreenIntent(openAppIntent(ctx, id + 5000), true)
        }
        nm(ctx).notify(id, b.build())
    }

    /** Ramène l'app au premier plan (autorisé si « Superposition » est accordée). */
    private fun bringToFront(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(ctx)) return false
        return try {
            ctx.startActivity(
                Intent(ctx, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            )
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun status(ctx: Context): Map<String, Boolean> {
        val notif = if (Build.VERSION.SDK_INT >= 33)
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        else nm(ctx).areNotificationsEnabled()
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        val battery = Build.VERSION.SDK_INT < 23 || pm.isIgnoringBatteryOptimizations(ctx.packageName)
        val overlay = Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(ctx)
        val fullScreen = Build.VERSION.SDK_INT < 34 || nm(ctx).canUseFullScreenIntent()
        return mapOf("notifications" to notif, "battery" to battery, "overlay" to overlay, "fullScreen" to fullScreen)
    }

    private fun appNotificationSettings(ctx: Context): Intent =
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)

    private fun openSettings(ctx: Context, i: Intent) {
        val a = activity
        if (a != null) a.startActivity(i) else ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
