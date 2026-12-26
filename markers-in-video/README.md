# Markers in video

Can map markers be drawn into a video using only its MISB 0601 telemetry? See [REPORT.md](REPORT.md).

## Reproduce

Needs Python 3 and ffmpeg. The downloads are about 270 MB of video and a few MB of imagery. Run these from this folder.

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt

mkdir -p data
curl -sS -o data/day.mpg 'https://samples.ffmpeg.org/MPEG2/mpegts-klv/Day%20Flight.mpg'
curl -sS -o data/night.mpg 'https://samples.ffmpeg.org/MPEG2/mpegts-klv/Night%20Flight%20IR.mpg'

.venv/bin/python scripts/imagery.py 54.7491 -110.0465 18 2 helipad
.venv/bin/python scripts/imagery.py 54.6712 -110.0949 15 3 lake

.venv/bin/python scripts/frames.py
.venv/bin/python scripts/evaluate.py
```

`evaluate.py` rewrites `results/`. The imagery is Esri World Imagery (Esri, Maxar, Earthstar Geographics) and may be updated by Esri, so check the landmark positions if the numbers change.

The excluded night rows in `landmarks.csv` use a third mosaic: `scripts/imagery.py 54.7892 -110.0560 17 2 night_wide`.

## Files

| File | What it does |
|---|---|
| `landmarks.csv` | Each landmark sighting: pixel in the frame, pixel in the imagery, packet, tuning or test |
| `scripts/klv.py` | Reads the MISB 0601 packets from the transport stream |
| `scripts/camera.py` | Calculates where a ground point falls in the frame |
| `scripts/geo.py`, `scripts/imagery.py` | Map imagery and its coordinates |
| `scripts/frames.py` | Extracts the video frames |
| `scripts/register.py` | Moves lake positions onto the damaged frame at the packet time |
| `scripts/evaluate.py` | Errors, the fitted correction and the summary |
