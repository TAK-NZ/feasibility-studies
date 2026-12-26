"""Pixel of an imagery mosaic <-> latitude and longitude (Web Mercator)."""
import json
import math
import pathlib

DATA = pathlib.Path(__file__).resolve().parent.parent / 'data'

def meta(name):
    return json.loads((DATA / f'{name}.json').read_text())

def to_latlon(name, px, py):
    m = meta(name)
    n = 256 * 2 ** m['zoom']
    x, y = m['x'] * 256 + px, m['y'] * 256 + py
    return math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * y / n)))), x / n * 360 - 180

def to_pixel(name, lat, lon):
    m = meta(name)
    n = 256 * 2 ** m['zoom']
    x = (lon + 180) / 360 * n
    y = (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
    return x - m['x'] * 256, y - m['y'] * 256
