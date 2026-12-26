# Video on the map: can a phone say accurately enough where its camera is pointing?

Study folder: `video-on-map` in the feasibility-studies repository.

**Status: criteria proposed, not yet agreed. No test recording has been scored.** Section 3 is frozen once agreed, before the first scored recording.

## 1. Question

Someone films from a helicopter or light plane with a phone running CloudTAK GoLive. Can CloudTAK draw that video on the map, over the ground it shows, accurately enough to be useful? The answer decides whether to build it. The study does not build it.

Drawing the video needs the map position of the frame's four corners. A phone has to work those out from its GPS position, its height above the ground, the direction the camera points (heading, tilt, roll) and the lens's field of view. The open question is how wrong the result is, above all in an aircraft: the metal airframe can disturb the compass, and in a turn the phone can mistake the combination of gravity and acceleration for "down".

## 2. Background

- **CloudTAK GoLive today** publishes the compass heading, an assumed field of view and a fixed range of 100 m. It publishes no tilt or roll.
- **TAK ICU does not solve this.** One phone was measured (app version and model not recorded). Its stream carried MISB 0601 KLV with four corner coordinates, but they formed the same rectangle, 123 m wide and reaching 100 to 200 m ahead, while the camera moved between pointing at the floor and pointing level. Neither the KLV nor the phone's map marker carried tilt or roll. No other TAK ICU version or setting was tried.
- **Transport is not tested here.** MediaMTX 1.22.1 passes KLV from a stream to WebRTC readers on a data channel. Its source has no path for receiving KLV from a browser publisher, so GoLive would need one. That is engineering work whose outcome is not in doubt in the way accuracy is.

## 3. Pass/fail criteria (proposed, awaiting agreement)

### What is measured

In a recorded video frame, pick a **landmark** on the ground (a road junction, a building corner) whose true position is known from LINZ aerial imagery. From the logged position and angles, calculate where on the ground the pixel showing that landmark would be drawn.

- **Miss** = the horizontal distance between the drawn point and the true point, divided by the horizontal distance from the phone to the true point. A 10% miss is 60 m at 600 m.
- The calculation assumes **flat ground** at the terrain height under the centre of the frame, which is what a four-corner overlay does. The miss against a terrain model is also reported, to show how much of the error comes from hills, but it does not decide the result.
- Only landmarks seen at least 10° below the horizontal are scored. The overlay would be cut off above that.

### Tests

Run on at least one iPhone and one Android phone. Each phone is scored separately, with its model, OS and browser recorded.

| # | Test | Pass when | Class |
|---|---|---|---|
| T1 | The phone records what is needed | A 2 minute recording saves a video that plays and a log holding orientation and motion at 10 samples per second or more, and a position with altitude at least every 5 seconds while moving | Blocker |
| T2 | High viewpoint, standing still | Median miss 10% or less and 90th percentile 20% or less, over at least 30 landmark sightings, from at least 3 recordings covering at least 4 compass directions | Blocker |
| T3 | Flight, straight and level | The same limits, over at least 30 sightings from at least 3 passes | Blocker |
| T4 | Flight, turning or orbiting at about 15° to 30° of bank | The same limits, over at least 30 sightings from at least 3 orbits | Condition (work item: correct the phone's "down" for the turn, using GPS speed and track with the logged motion data) |

### Verdict rule

- **Go:** T1 to T4 pass with no manual adjustment.
- **Go with conditions:** T1 passes, and T2 and T3 pass either as recorded or after **one alignment per recording**: a single heading and tilt correction taken from the first landmark sighting, scored on the remaining ones. The work items are the manual alignment, and the turn correction if T4 fails.
- **No-go:** T1 fails, or T2 or T3 fails even with the alignment.

### Tuning and test recordings

Anything fitted to data is fitted on **tuning recordings** only: the bench check and one viewpoint session. That covers each lens's real field of view, the time offset between video and sensors, and any filtering of the sensor values. The criteria are scored on **other recordings**, from other places or flights.

A failure is recorded as it is and the criteria are not edited. A turn correction tried on the same recordings is added as a new row marked "condition re-run".

## 4. Results

None yet.

## 5. What this study cannot show

- The page records through the phone's browser. CloudTAK's iOS and Android apps read the compass through a native plugin, which is not tested.
- A verdict applies to the phone models and aircraft tested. Another airframe can disturb the compass differently.
- Nothing about sending video from an aircraft: mobile coverage and bandwidth in flight are a separate question.
- Nothing about how a draped video looks or performs on the map.
