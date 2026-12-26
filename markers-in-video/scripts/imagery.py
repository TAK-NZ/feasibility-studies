#!/usr/bin/env python3
"""Fetch a mosaic of Esri World Imagery around a point, for picking landmarks.

usage: imagery.py LAT LON ZOOM HALF_TILES NAME
Writes data/NAME.png and data/NAME.json (the tile origin, to turn pixels into positions).
Imagery: Esri, Maxar, Earthstar Geographics. It is not committed.
"""
import io
import json
import math
import pathlib
import sys
import urllib.request

from PIL import Image

DATA = pathlib.Path(__file__).resolve().parent.parent / 'data'
URL = 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'


def main():
    lat, lon, zoom, half, name = float(sys.argv[1]), float(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]
    n = 2 ** zoom
    cx = int((lon + 180) / 360 * n)
    cy = int((1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n)
    side = 2 * half + 1
    mosaic = Image.new('RGB', (side * 256, side * 256))
    for dx in range(side):
        for dy in range(side):
            url = URL.format(z=zoom, y=cy - half + dy, x=cx - half + dx)
            with urllib.request.urlopen(url, timeout=30) as response:
                mosaic.paste(Image.open(io.BytesIO(response.read())), (dx * 256, dy * 256))
    mosaic.save(DATA / f'{name}.png')
    (DATA / f'{name}.json').write_text(json.dumps({'zoom': zoom, 'x': cx - half, 'y': cy - half}))


if __name__ == '__main__':
    main()
