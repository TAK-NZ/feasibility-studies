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

## Condition added during the study

31 December 2026, after short trial runs and before any iOS run counted: AWS Device Farm iPhones
cannot be locked. Appium's `mobile: lock` times out, and three power-button and lock-key HID events
did nothing. **C3 cannot be judged on iOS.** Added:

| ID | Criterion | Pass |
|---|---|---|
| C3b | iOS, 30 minutes with another app in front (relay app in the background, screen on; location background mode on) | same as C2 |

C3b control: the same for 10 minutes with the location background mode off. If that stream also
survives, C3b is not judged. C3b does not show that the relay survives a locked screen.

## Verdict

**Go, with two conditions.** Both phones relayed the stream with the KLV byte-identical.

1. **Screen lock on an iPhone must be tested on a real one.** Device Farm could only show that the
   relay keeps running behind another app.
2. **A locked Android phone on battery must be tested.** The Device Farm phone was charging the
   whole time, so Android's battery saving (Doze) never engaged.

| ID | iPhone 17 Pro, iOS 26.3.1 | Pixel 9 Pro XL, Android 17 |
|---|---|---|
| C1 | Pass | Pass |
| C2 | Pass | Pass |
| C3 | Not judged (phone cannot be locked) | Pass, while charging |
| C3b | Pass | Not run |
| C4 | Pass | Pass |
| C5 | Pass: whole test app 3.1 MB | Pass: relay library 3.1 MB |

## Results

Run on 31 December 2026. "KLV" and "frames" are what arrived out of what was sent between the
first and last item that arrived. No KLV packet that arrived differed from the one sent.

| Phone | Run | Length | KLV | Video frames | Publisher sessions |
|---|---|---|---|---|---|
| iPhone | C2 screen on | 600 s | 6126 / 6126 | 18378 / 18378 | 1 |
| iPhone | C3b behind another app | 1800 s | 18306 / 18306 | 54917 / 54918 | 1 |
| iPhone | C3b control, location off | 600 s | stream stopped after 25 s | | 1 |
| iPhone | C4 shaped uplink | 600 s | 6124 / 6124 | 18374 / 18372 | 1 |
| Pixel | C2 screen on | 600 s | 6111 / 6111 | 18334 / 18333 | 1 |
| Pixel | C3 screen off | 1800 s | 18195 / 18196 | 54586 / 54588 | 1 |
| Pixel | C4 shaped uplink | 600 s | 6111 / 6111 | 18335 / 18333 | 1 |

Frame counts a little above the number sent come from how the expected count is worked out (three
frames per KLV packet).

The control stopped when the other app came to the front, so the location background mode is what
kept the iPhone relay running in C3b.

The locked Pixel run had one silence of 2.2 s, and the relay reported 37 SRT packets it gave up
on. SRT resends, as a share of the packets sent: the iPhone 0% unshaped and 4.6% shaped, the Pixel
5 to 6% unshaped and 4.9% shaped. The cause of the Pixel's resends on an unshaped link is not known.

## Changes made while running

- **iPhones could not be locked**, so C3b was added (above).
- **Shaping** was done by a UDP forwarder on the test server (`testbench/cmd/shaper`), on the SRT
  uplink only. Device Farm's own network shaping applies only to its automated runs.
- **The analysis was corrected after its first output.** It counted a 2 s session from the end of
  the iOS control run (the app reconnecting when brought back to the front) as part of the next
  phase, and showed C2 on iOS as failed with 98.1%. That session ended 23 s before C2 began.
  `scripts/analyse.py` now ignores sessions that ended before a phase started.

## What the test does not show

- **A real controller.** The source was our own program sending H.264 and asynchronous KLV as
  MPEG-TS over RTSP. The relay passes that transport stream on untouched. If a controller sends
  video and KLV as separate RTP streams instead, the relay has to build the transport stream
  itself, which was not written or tested.
- **Synchronous KLV.** The risk at the media server is unchanged.
- **The local side.** The phones pulled from a public address over Wi-Fi. Not tried: a hotspot, a
  wired Ethernet adapter, the local network permission prompts, cellular upload.
- **Push**, where the controller connects to the phone.
- **Battery use and heat.**
- **App Store review and the encryption declaration.** The app carries its own SRT encryption.
- **Running inside CloudTAK.** These are stand-alone test apps.
