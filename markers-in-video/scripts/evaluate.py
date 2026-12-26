"""Compare where the telemetry puts each landmark with where it is in the picture.

Reads landmarks.csv and writes results/errors.csv and results/summary.txt.
Needs the clips and imagery in data/, and numpy and opencv-python-headless for the
lake frame (see register.py).
"""
import csv
import math
import pathlib
import statistics

import camera
import geo
import klv
import register

STUDY = pathlib.Path(__file__).resolve().parent.parent
WIDTH, HEIGHT = 1280, 720
# Ground height in metres at each view, from api.open-meteo.com/v1/elevation.
TERRAIN = {'helipad': 700.0, 'lake': 587.0}


def percentile(values, share):
    ordered = sorted(values)
    at = (len(ordered) - 1) * share
    low = int(at)
    high = min(low + 1, len(ordered) - 1)
    return ordered[low] + (ordered[high] - ordered[low]) * (at - low)


def inside(x, y):
    return 0 <= x < WIDTH and 0 <= y < HEIGHT


def load(register_lake=True):
    packets = {clip: dict(klv.packets(STUDY / 'data' / f'{clip}.mpg')[0]) for clip in ('day', 'night')}
    matrix = register.fit()[0]
    rows = []
    for row in csv.DictReader(open(STUDY / 'landmarks.csv')):
        if row['set'] == 'excluded':
            continue
        x, y = float(row['x']), float(row['y'])
        if row['frame'] == 'lk189' and register_lake:
            x, y = (float(v) for v in matrix @ [x, y, 1])
        lat, lon = geo.to_latlon(row['imagery'], float(row['ix']), float(row['iy']))
        rows.append(dict(row, x=x, y=y, lat=lat, lon=lon, data=packets[row['clip']][int(row['packet'])]))
    return rows


def measure(rows, turn=0.0, tilt=0.0):
    out = []
    for row in rows:
        data = row['data']
        x, y = camera.project(data, row['lat'], row['lon'], turn=turn, tilt=tilt)
        pixels = math.hypot(x - row['x'], y - row['y'])
        # Angle between the two rays, and the distance that angle spans at the range
        # of the frame centre.
        focal = WIDTH / 2 / math.tan(math.radians(data['hfov']) / 2)
        angle = math.degrees(math.atan(pixels / focal))
        out.append(dict(row, px=x, py=y, pixels=pixels, share=pixels / WIDTH * 100,
                        angle=angle, metres=math.radians(angle) * data['slant']))
    return out


def fit(rows):
    """Least-squares turn and tilt, in degrees, over the given rows."""
    turn = tilt = 0.0
    step = 0.01

    def residuals(a, b):
        return [v for r in measure(rows, a, b) for v in (r['px'] - r['x'], r['py'] - r['y'])]

    for _ in range(10):
        base = residuals(turn, tilt)
        ja = [(n - o) / step for n, o in zip(residuals(turn + step, tilt), base)]
        jb = [(n - o) / step for n, o in zip(residuals(turn, tilt + step), base)]
        aa = sum(v * v for v in ja)
        bb = sum(v * v for v in jb)
        ab = sum(a * b for a, b in zip(ja, jb))
        ra = sum(a * r for a, r in zip(ja, base))
        rb = sum(b * r for b, r in zip(jb, base))
        det = aa * bb - ab * ab
        turn -= (bb * ra - ab * rb) / det
        tilt -= (aa * rb - ab * ra) / det
    return turn, tilt


def line(label, results):
    if not results:
        return f'{label}: none'
    share = [r['share'] for r in results]
    seen = sum(inside(r['px'], r['py']) for r in results)
    return (f"{label}: n={len(results)} median {statistics.median(share):.1f}% "
            f"p90 {percentile(share, 0.9):.1f}% min {min(share):.1f}% max {max(share):.1f}% "
            f"inside {seen}/{len(results)} "
            f"median angle {statistics.median(r['angle'] for r in results):.3f} deg "
            f"median ground {statistics.median(r['metres'] for r in results):.0f} m")


def report(title, rows, turn=0.0, tilt=0.0):
    results = measure(rows, turn, tilt)
    lines = [title]
    for part in ('test', 'tune'):
        chosen = [r for r in results if r['set'] == part]
        lines.append(line(f'  {part}', chosen))
        for view in ('helipad', 'lake'):
            lines.append(line(f'    {part} {view}', [r for r in chosen if r['view'] == view]))
    return lines, results


def from_angles(row):
    """The row with its aim taken from tags 18 and 19 and the terrain height.

    Tag 18 is read as a true bearing, which is what this sample sends. The frame
    centre position and slant range are replaced by where that ray meets the ground.
    """
    data = row['data']
    height = data['alt'] - TERRAIN[row['view']]
    distance = height / math.tan(math.radians(-data['rel_el']))
    bearing = math.radians(data['rel_az'])
    east, north = camera.local(data['lat'], data['lon'], data['lat'] + 0.001, data['lon'] + 0.001)
    return dict(row, data=dict(data, slant=math.hypot(distance, height),
                               fc_lat=data['lat'] + 0.001 * distance * math.cos(bearing) / north,
                               fc_lon=data['lon'] + 0.001 * distance * math.sin(bearing) / east))


def main():
    rows = load()
    lines, results = report('As sent', rows)
    turn, tilt = fit([r for r in rows if r['set'] == 'tune'])
    more, corrected = report(f'Corrected: turn {turn:+.4f} deg, tilt {tilt:+.4f} deg, fitted on tune', rows, turn, tilt)
    lines += more
    lines += report('Sensitivity: lake positions from the 16:56:42 frame, not moved to the packet time',
                    load(register_lake=False))[0]
    lines.append('Not part of the verdict, tried after seeing the results: aim from tags 18 and 19 and terrain height')
    for view in TERRAIN:
        lines.append(line(f'  all {view}', measure([from_angles(r) for r in rows if r['view'] == view])))

    (STUDY / 'results').mkdir(exist_ok=True)
    fields = ['frame', 'view', 'set', 'landmark', 'x', 'y', 'px', 'py', 'pixels', 'share', 'angle', 'metres',
              'corrected_px', 'corrected_py', 'corrected_share']
    with open(STUDY / 'results' / 'errors.csv', 'w', newline='') as handle:
        writer = csv.DictWriter(handle, fields, extrasaction='ignore', lineterminator='\n')
        writer.writeheader()
        for first, second in zip(results, corrected):
            row = dict(first, corrected_px=second['px'], corrected_py=second['py'], corrected_share=second['share'])
            writer.writerow({k: round(v, 3) if isinstance(v, float) else v for k, v in row.items() if k in fields})
    text = '\n'.join(lines) + '\n'
    (STUDY / 'results' / 'summary.txt').write_text(text)
    print(text)


if __name__ == '__main__':
    main()
