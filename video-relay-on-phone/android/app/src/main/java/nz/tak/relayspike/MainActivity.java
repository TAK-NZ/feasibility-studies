package nz.tak.relayspike;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.widget.TextView;

import relay.Relay;

/** Starts the relay with the URLs in the "rtsp" and "srt" extras and shows its status. */
public class MainActivity extends Activity {
    private final Handler handler = new Handler(Looper.getMainLooper());
    private TextView text;

    private final Runnable refresh = new Runnable() {
        @Override
        public void run() {
            text.setText(Relay.status());
            handler.postDelayed(this, 1000);
        }
    };

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        text = new TextView(this);
        text.setPadding(32, 160, 32, 32);
        setContentView(text);
        start(getIntent());
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        start(intent);
    }

    private void start(Intent intent) {
        String rtsp = intent.getStringExtra("rtsp");
        String srt = intent.getStringExtra("srt");
        if (rtsp == null || srt == null) {
            return;
        }
        startForegroundService(new Intent(this, RelayService.class).putExtra("rtsp", rtsp).putExtra("srt", srt));
    }

    @Override
    protected void onResume() {
        super.onResume();
        refresh.run();
    }

    @Override
    protected void onPause() {
        super.onPause();
        handler.removeCallbacks(refresh);
    }
}
