# Video relay on a phone

## Question

Can an iOS or Android app take a drone controller's local, unencrypted RTSP stream (H.264 with
MISB KLV telemetry) and send it on as encrypted SRT, with the telemetry intact, while the screen
is locked?

## Pass/fail criteria

Fixed before the first run. A failed run stays recorded; a change of setup is added as a new
condition.

SRT latency is 1000 ms in every run. The test stream is about 1.5 Mbit/s of H.264 at 30 frames/s
with 10 KLV packets/s. Each KLV packet carries a sequence number.

| ID | Criterion | Pass |
|---|---|---|
| C1 | The relay builds into an app and starts on a real phone | on iOS and on Android |
| C2 | 10 minutes, screen on, unshaped network | at least 99.9% of KLV packets and of video frames arrive, KLV byte-identical, no SRT reconnect |
| C3 | 30 minutes, screen locked (iOS: location background mode on; Android: foreground service) | same as C2 |
| C4 | 10 minutes, shaped uplink: 2 Mbit/s, 100 ms delay, 2% loss | at least 99% of KLV packets and of video frames arrive, no SRT reconnect |
| C5 | Size the relay adds to the app, compressed, one architecture | at most 10 MB |

C3 control: the same iOS run with the location background mode off. If that stream also survives,
the test setup keeps the phone awake and C3 is not judged.

Percentages count from the first to the last item that arrived, and a run must cover at least 95%
of its planned length.

## Not covered

A real controller, push (the controller connecting to the phone), a phone hotspot, a wired
Ethernet adapter, the local network permission prompts, and App Store review.
