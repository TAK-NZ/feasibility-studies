"""Where a ground point falls in the frame, from one MISB 0601 packet.

Camera: at the sensor position, aimed at the frame centre position, horizon level,
with the field of view as sent. Two tags in this sample cannot be used as sent:
- tag 25, frame centre elevation, is below sea level. The vertical drop to the frame
  centre is taken from the slant range instead.
- tag 18, sensor azimuth, holds the true bearing rather than the bearing relative to
  the aircraft. The aim uses the two positions, so neither reading of it is needed.
Ground near the frame centre is taken as level, with earth curvature. No refraction.
"""
import math

A, E2 = 6378137.0, 0.00669437999014

def local(origin_lat, origin_lon, lat, lon):
    """Metres east and north of the origin."""
    s = math.sin(math.radians(origin_lat))
    meridian = A * (1 - E2) / (1 - E2 * s * s) ** 1.5
    normal = A / math.sqrt(1 - E2 * s * s)
    east = math.radians(lon - origin_lon) * normal * math.cos(math.radians(origin_lat))
    return east, math.radians(lat - origin_lat) * meridian

def unit(v):
    n = math.sqrt(sum(c * c for c in v))
    return tuple(c / n for c in v)

def project(packet, lat, lon, width=1280, height=720, turn=0.0, tilt=0.0):
    """Pixel (x, y) of a ground point, or None if behind the camera.

    turn and tilt are an optional fixed correction to the aim, in degrees
    (turn: clockwise bearing, tilt: up).
    """
    ce, cn = local(packet['lat'], packet['lon'], packet['fc_lat'], packet['fc_lon'])
    distance = math.hypot(ce, cn)
    drop = math.sqrt(max(packet['slant'] ** 2 - distance ** 2, 0))
    bearing = math.atan2(ce, cn) + math.radians(turn)
    elevation = -math.atan2(drop, distance) + math.radians(tilt)
    f = (math.cos(elevation) * math.sin(bearing), math.cos(elevation) * math.cos(bearing), math.sin(elevation))
    r = (math.cos(bearing), -math.sin(bearing), 0.0)
    down = (f[1] * r[2] - f[2] * r[1], f[2] * r[0] - f[0] * r[2], f[0] * r[1] - f[1] * r[0])
    down = tuple(-c for c in down) if down[2] > 0 else down
    e, n = local(packet['lat'], packet['lon'], lat, lon)
    radius = 6371000.0
    v = (e, n, -drop + (distance ** 2 - e * e - n * n) / (2 * radius))
    depth = sum(a * b for a, b in zip(v, f))
    if depth <= 0:
        return None
    x = sum(a * b for a, b in zip(v, r)) / depth / math.tan(math.radians(packet['hfov']) / 2)
    y = sum(a * b for a, b in zip(v, down)) / depth / math.tan(math.radians(packet['vfov']) / 2)
    return width / 2 * (1 + x), height / 2 * (1 + y)
