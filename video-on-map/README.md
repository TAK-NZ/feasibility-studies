# video-on-map

Can a phone's sensors place its live video on the map accurately enough to build into CloudTAK, including from an aircraft? The question, pass/fail criteria and results are in [REPORT.md](REPORT.md).

## The recorder page

[scripts/recorder.html](scripts/recorder.html) records video from the back camera together with orientation, motion and GPS, and saves both as files on the phone. It sends nothing anywhere: its content security policy blocks all network requests.

Open it on the phone at <https://tak.nz/feasibility-studies/video-on-map/scripts/recorder.html> (GitHub Pages for this repository). The camera and sensors only work over HTTPS or from `localhost`, so any other copy needs the same. Once loaded it needs no connection, so load it before take-off and keep the tab open and in the foreground. A phone may reload a background tab and lose an unsaved recording.

## Recording

1. Open the page and type the phone model, place and how the phone is held in the note.
2. Press **Start camera and sensors** and allow the camera, location and motion prompts.
3. Check the readout. It must not say `NO ORIENTATION DATA` or `NO GPS FIX`, and the angle below the horizon must follow the phone as you tilt it.
4. Choose the scenario and press **Record**. Keep each recording to 1 to 3 minutes: the video stays in memory until saved, at roughly 40 MB a minute.
5. Press **Stop**, then save the video and the sensor log before recording again.

| Scenario | What to record |
|---|---|
| Bench check | At home: tilt and turn the phone through a full circle. Checks T1 |
| High viewpoint | From a hill or tall building, with landmarks 200 m to 2 km away and well below you. Hold on each landmark for a few seconds |
| Flight, straight and level | Landmarks to one side, about 1,000 ft above ground |
| Flight, turning | Orbit a landmark-rich spot |

In an aircraft, get the pilot's agreement first, do not put the phone outside without it, and use a wrist strap.

## Data

Copy the files into `video-on-map/data/`, which git ignores. Recordings show where you were and what you saw, so keep the raw files out of the repository. Only scores and figures go into `results/`.

The scoring script is not written yet. It follows once the criteria are agreed and there is a tuning recording to build it against.

## Checking the page

`scripts/check-recorder.cjs` runs the page in headless Chromium with a fake camera, a mocked position and synthetic sensor events, then checks the saved files. It does not replace a test on a real phone.

```bash
cd video-on-map/scripts
npm install --no-save playwright && npx playwright install chromium
node check-recorder.cjs
```
