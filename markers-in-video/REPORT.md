# Markers in video

**Question:** if CloudTAK drew map markers into a video using only the stream's KLV (MISB 0601) telemetry, would they land close enough to the things they mark to be useful?

## Pass/fail criteria

Written and committed before any marker position was calculated.

Error is the distance, in one video frame, between where the calculation puts a landmark and where the landmark is in the picture. It is given as a share of the frame width.

| | Criterion | Pass |
|---|---|---|
| C1 | Typical error: median over the test landmarks | 5% of frame width or less |
| C2 | Worst cases: 90th percentile | 10% of frame width or less |
| C3 | A landmark seen in the picture is also calculated to be inside the picture | 90% or more |

At 1280 px wide, 5% is 64 px. In a 400 px wide window on a phone it is 20 px, about the size of a marker icon.

**Sample:** at least 20 landmark sightings in the test set, from at least 4 frames and at least 3 different views.

**Tuning and test sets:** frames are split before measuring. Anything fitted (for example a fixed heading offset) is fitted on the tuning frames only.

**Verdict:**

- **Go:** C1 to C3 pass on the test set with the telemetry as sent.
- **Go with conditions:** they fail as sent, but pass after one correction fitted on the tuning frames that a CloudTAK user could apply.
- **No-go:** otherwise.

**Already known when these were written:** earlier screenshots of the video-on-map feature, made with simplified telemetry, showed the picture roughly but not exactly in place on the map.

## Verdict

**No verdict: the sample is too small. This study does not support building the feature yet.** The criteria ask for three different views, and only two could be measured. On those two, the telemetry as sent fails C1 and C2.

Test set: 23 sightings, 4 frames, 2 views.

| | Pass | As sent | After the correction |
|---|---|---|---|
| C1, median error | 5% or less | **9.8%**, fail | 1.5% |
| C2, 90th percentile | 10% or less | **11.1%**, fail | 6.2% |
| C3, calculated inside the picture | 90% or more | 23 of 23 | 22 of 23 |

The correction is a fixed nudge of the aim (turn -0.034°, tilt +0.013°) fitted on the 12 tuning sightings. The corrected figures pass all three numbers, but they do not make this a "go with conditions":

- The sample rule is not met.
- 17 of the 23 test sightings are of the helipad, the only view in the tuning set, so they carry the result.
- The nudge does nothing for the lake, whose median stays at 6.2%.

## Results by view

| View | Picture width (angle) | Range | Sightings (test + tune) | Median error as sent | Median error corrected |
|---|---|---|---|---|---|
| Helipad, daylight camera | 0.37° | 8 to 11 km | 17 + 12 | 10.1% test, about 6 m on the ground | 1.3% test, about 1 m |
| Lake, infrared | 26.7° | 2.4 km | 6 + 0 | 6.3%, about 72 m on the ground | 6.2%, about 71 m |
| Road at night, infrared | 5.4° | 1.0 to 1.3 km | none | not measured | not measured |

The 29 helipad sightings are of 8 ground points, each seen in several frames. The 6 lake sightings are of 6 points.

### Helipad: a steady offset

Every calculated point is shifted the same way, by about 10% of the frame. At this zoom the picture covers only some tens of metres of ground, so 10% is about 6 m. One nudge removes almost all of it. This study cannot say where the offset comes from: sensor position, camera mounting and the alignment of the map imagery would each look like this.

The 1.3% after correction is optimistic. The tuning and test frames are from the same view, mostly seconds apart.

### Lake: the telemetry assumed the wrong ground height

The lake packet's frame centre position and slant range put the ground at 700 m above sea level. That is the height at the helipad, which the camera had been watching. The terrain model gives 587 m at the lake. With the ground 113 m too high, the reported frame centre falls about 300 m short of where the camera was looking. The on-screen range 7 seconds later (2728 m, against 2424 m in the packet) is consistent with the sensor having corrected itself by then.

### Night: nothing to measure

The frames with a junction and a bend in the road are wide views from between two packets, and both packets describe a zoomed-in view. At all the night packet times, the frames show vehicles, tracks in the ground, road edges or a distant tree line, with no fixed point that can be found on the map.

### Tried after seeing the results

This is not part of the verdict. Aiming from the gimbal angles (tags 18 and 19) and a terrain height, instead of from the reported frame centre, gives:

| View | Median error | Worst | Inside the picture |
|---|---|---|---|
| Lake | 2.7% | 5.0% | 6 of 6 |
| Helipad | 12.6% | 19.8% | 26 of 29 |

It fixes the lake and is worse for the helipad, with no correction fitted in either case. CloudTAK has terrain data, so this is worth testing on a new sample with the method fixed in advance.

## Telemetry in this sample

- Full telemetry packets are rare: 6 in the 195 s day clip and 18 in the 371 s night clip. The other data payloads are empty. This study says nothing about how markers would behave while the camera moves.
- Position in the file does not line up video and telemetry. In the day clip they differ by 6 to 23 s. The study matches them by the clock burned into the picture, which a live overlay could not do.
- Tag 25 (frame centre height) is below sea level, and tag 18 (sensor azimuth) holds the true bearing instead of the bearing relative to the aircraft. Code cannot assume every tag is sent as MISB 0601 defines it.

## Method

- **Data:** the "Day Flight" and "Night Flight IR" MISB samples from samples.ffmpeg.org, recorded in June 2009. Ground truth is Esri World Imagery.
- **Landmarks:** picked by eye from the picture and the imagery, and committed with the tuning and test split before any position was calculated ([landmarks.csv](landmarks.csv)). To find the right places on the map, the telemetry's frame centres were marked on the imagery first.
- **Camera:** at the sensor position, aimed at the frame centre position, horizon level, field of view as sent. The height difference to the frame centre comes from the slant range, because tag 25 is unusable. See [camera.py](scripts/camera.py).
- **Lake frame:** the video is damaged below the top 165 rows at the packet's time (16:56:35). The landmarks were picked on a clean frame from 16:56:42 and moved back by matching picture features in the two frames (146 matches, median mismatch 1.8 px). The matched features are all in the top third, so the positions lower down are extrapolated. Without the move, the lake median is 10.5% instead of 6.3%. One lake point falls outside the picture at the packet time and is left out.
- **Every error:** [results/errors.csv](results/errors.csv) and [results/summary.txt](results/summary.txt).

## What this test cannot show

- Whether markers stay in place while the camera pans or zooms, or how far video and telemetry drift apart on a live stream.
- How current drones and gimbals perform. The clips are from 2009 and from one aircraft.
- How accurate the map imagery is. Its alignment was not checked against survey points, and an error of a few metres would matter at the helipad's zoom.
- How repeatable the landmark picking is. One AI agent picked them once.

## What would settle it

A recording from an aircraft that CloudTAK users fly, with frequent telemetry, several views at different zooms, and landmarks with surveyed positions. The first thing to check is whether those aircraft send MISB telemetry at all, which this study did not look at.
