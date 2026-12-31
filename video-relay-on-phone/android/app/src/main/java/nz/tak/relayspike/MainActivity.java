package nz.tak.relayspike;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.util.Base64;
import android.view.WindowManager;
import android.widget.TextView;

import relay.Relay;

/**
 * Starts the relay from a link and shows its status. The link is relayspike://start/ followed by
 * URL-safe Base64 of the RTSP URL, a newline and the SRT URL, so that no shell sees an "&".
 */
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
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        start(getIntent());
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        start(intent);
    }

    private void start(Intent intent) {
        Uri link = intent.getData();
        Log.i("RelaySpike", "activity: link " + (link != null));
        if (link == null) {
            return;
        }
        String[] urls = new String(Base64.decode(link.getLastPathSegment(), Base64.URL_SAFE)).split("\n");
        startForegroundService(new Intent(this, RelayService.class).putExtra("rtsp", urls[0]).putExtra("srt", urls[1]));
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
