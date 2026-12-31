# video-relay-on-phone

Can a phone take a drone controller's RTSP stream with KLV telemetry and send it on as encrypted
SRT? [REPORT.md](REPORT.md) has the criteria, verdict and numbers.

| Folder | What it is |
|---|---|
| `relay/` | The relay, in Go: pulls MPEG-TS over RTSP, sends it over SRT |
| `android/`, `ios/` | Minimal apps around it |
| `testbench/` | Test source, verifier, lossy-link forwarder and media server config |
| `scripts/` | Device Farm driver and analysis |
| `results/` | What the report quotes |

## 1. Test server

A Linux host that the phones can reach on TCP 8554 and UDP 8890 and 8891. Nothing else may be open
to the internet. With Go 1.27 (add `GOARCH=arm64` for an ARM host):

```sh
cd testbench
CGO_ENABLED=0 go build ./cmd/source ./cmd/verify ./cmd/shaper
ffmpeg -f lavfi -i testsrc2=size=1280x720:rate=30 -t 20 -vf noise=alls=12:allf=t -c:v libx264 \
  -preset veryfast -b:v 1500k -maxrate 1500k -bufsize 1500k -bf 0 -g 30 -pix_fmt yuv420p \
  -bsf:v h264_metadata=aud=insert video.h264
```

Copy `source`, `verify`, `shaper`, `video.h264`, your filled-in `mediamtx.yml` and the
[MediaMTX 1.22.1](https://github.com/bluenviron/mediamtx/releases/tag/v1.22.1) binary to the host:

```sh
./mediamtx mediamtx.yml &
./source -address :8554 -video video.h264 -user reader -pass "$SOURCE_PASSWORD" &
./shaper -listen :8891 -dest 127.0.0.1:8890 &
for p in ios android; do
  ./verify -url "rtsp://reader:$READ_PASSWORD@127.0.0.1:18654/$p" > "verify-$p.jsonl" &
done
```

## 2. Apps

Android, with the Android SDK and NDK 29:

```sh
cd relay
go install golang.org/x/mobile/cmd/gomobile golang.org/x/mobile/cmd/gobind
mkdir -p ../android/app/libs
gomobile bind -target=android/arm64 -androidapi 26 -ldflags="-s -w" -o ../android/app/libs/relay.aar .
cd ../android && ./gradlew assembleDebug
```

iOS needs no Mac: a push to the `video-relay-on-phone` branch runs
`.github/workflows/video-relay-ios.yml`, which leaves the unsigned app as the artifact
`relay-spike-ipa`.

## 3. Run on AWS Device Farm

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
export RTSP_URL="rtsp://reader:$SOURCE_PASSWORD@$HOST:8554/drone"
export SRT_URL="srt://$HOST:8890?streamid=publish:ios:publisher:$PUBLISH_PASSWORD&passphrase=$SRT_PASSPHRASE"

# iOS: control, screen on, behind another app
.venv/bin/python scripts/devicefarm.py --platform ios --project "$PROJECT_ARN" --device "$DEVICE_ARN" \
  --app RelaySpike-unsigned.ipa --out ios.json \
  control:600:background:off screenon:600:on:on background:1800:background:on
```

For Android use `--platform android`, the `android` path in `SRT_URL` and
`screenon:600:on:on locked:1800:locked:on`. For the shaped run, change the SRT port to 8891 and run
`shaped:600:on:on`. The session token Device Farm returns is in the script's error messages, so do
not publish its raw output.

## 4. Analyse

Copy the `verify-*.jsonl` files back, then:

```sh
python3 scripts/analyse.py ios.json verify-ios.jsonl android.json verify-android.jsonl
```
