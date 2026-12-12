package com.gaansecdashboard.gaan_secure_dashboard

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Service de premier plan : garde le processus (et donc la connexion temps
 * réel de l'app) actif quand l'app est en arrière-plan ou l'écran éteint.
 */
class KeepAliveService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra("title") ?: "GAAN Secure"
        val text = intent?.getStringExtra("text") ?: ""
        val n = GaanBackground.builder(this, GaanBackground.CH_SERVICE)
            .setSmallIcon(R.drawable.ic_stat_gaan)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setContentIntent(GaanBackground.openAppIntent(this, 0))
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(GaanBackground.SERVICE_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(GaanBackground.SERVICE_ID, n)
        }
        if (wakeLock == null) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "gaan:realtime").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }
}
