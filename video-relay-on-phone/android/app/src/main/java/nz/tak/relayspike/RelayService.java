package nz.tak.relayspike;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.wifi.WifiManager;
import android.os.BatteryManager;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.util.Log;

import relay.Relay;

/** Keeps the relay running with the screen off: foreground service, wake lock and Wi-Fi lock. */
public class RelayService extends Service {
    private PowerManager.WakeLock wakeLock;
    private WifiManager.WifiLock wifiLock;
    private final Handler handler = new Handler(Looper.getMainLooper());

    /** Puts the screen and power state in the log, as evidence for a screen-off run. */
    private final Runnable report = new Runnable() {
        @Override
        public void run() {
            PowerManager power = getSystemService(PowerManager.class);
            Log.i("RelaySpike", "interactive=" + power.isInteractive()
                    + " idle=" + power.isDeviceIdleMode()
                    + " charging=" + getSystemService(BatteryManager.class).isCharging()
                    + " " + Relay.status());
            handler.postDelayed(this, 30_000);
        }
    };

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        NotificationChannel channel = new NotificationChannel("relay", "Relay", NotificationManager.IMPORTANCE_LOW);
        getSystemService(NotificationManager.class).createNotificationChannel(channel);
        Notification notification = new Notification.Builder(this, "relay")
                .setContentTitle("Relaying video")
                .setSmallIcon(android.R.drawable.stat_sys_upload)
                .build();
        startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE);

        if (wakeLock == null) {
            wakeLock = getSystemService(PowerManager.class)
                    .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "relayspike:relay");
            wakeLock.acquire();
            wifiLock = getSystemService(WifiManager.class)
                    .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "relayspike:relay");
            wifiLock.acquire();
        }

        if (intent != null) {
            try {
                Relay.stop();
                Relay.start(intent.getStringExtra("rtsp"), intent.getStringExtra("srt"));
                Log.i("RelaySpike", "started");
                handler.removeCallbacks(report);
                report.run();
            } catch (Exception e) {
                Log.e("RelaySpike", "start failed", e);
            }
        }
        return START_NOT_STICKY;
    }

    @Override
    public void onDestroy() {
        handler.removeCallbacks(report);
        Relay.stop();
        if (wakeLock != null) {
            wakeLock.release();
            wifiLock.release();
        }
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
