package nz.tak.relayspike;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Base64;
import android.view.WindowManager;
import android.widget.TextView;

import relay.Relay;

/**
 * Starts the relay with the URLs in the "rtsp" and "srt" extras and shows its status. An extra may
 * be given as "b64:" and Base64, to get "&" through a shell unharmed.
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
        String rtsp = decode(intent.getStringExtra("rtsp"));
        String srt = decode(intent.getStringExtra("srt"));
        if (rtsp == null || srt == null) {
            return;
        }
        startForegroundService(new Intent(this, RelayService.class).putExtra("rtsp", rtsp).putExtra("srt", srt));
    }

    private static String decode(String value) {
        if (value == null || !value.startsWith("b64:")) {
            return value;
        }
        return new String(Base64.decode(value.substring(4), Base64.DEFAULT));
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
