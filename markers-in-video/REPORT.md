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
