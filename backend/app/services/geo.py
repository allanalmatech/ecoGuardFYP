"""Buffer-zone geometry.

The river is stored as a line of [lat, lng] points (traced from Google Maps or
imported from GeoJSON). A report is inside the protected zone when its distance
to that line is at most `half_width_m + buffer_m`: the half width approximates
the gap between the traced line and the highest water mark, and the buffer is
the legal 100 m. The same maths is mirrored in the mobile app so the check also
works offline.
"""
import math

EARTH_RADIUS_M = 6_371_000.0


def _to_xy(lat: float, lng: float, lat0: float) -> tuple[float, float]:
    """Equirectangular projection. Accurate to centimetres at city scale."""
    x = math.radians(lng) * math.cos(math.radians(lat0)) * EARTH_RADIUS_M
    y = math.radians(lat) * EARTH_RADIUS_M
    return x, y


def distance_to_line_m(lat: float, lng: float, line: list[list[float]]) -> float | None:
    if len(line) < 2:
        return None
    px, py = _to_xy(lat, lng, lat)
    best = math.inf
    for (lat1, lng1), (lat2, lng2) in zip(line, line[1:]):
        ax, ay = _to_xy(lat1, lng1, lat)
        bx, by = _to_xy(lat2, lng2, lat)
        dx, dy = bx - ax, by - ay
        length_sq = dx * dx + dy * dy
        t = 0.0 if length_sq == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / length_sq))
        best = min(best, math.hypot(px - (ax + t * dx), py - (ay + t * dy)))
    return best


def check_buffer(lat: float, lng: float, line: list[list[float]], buffer_m: float, half_width_m: float):
    """Returns (distance from the water mark in metres, inside the buffer?)."""
    d = distance_to_line_m(lat, lng, line)
    if d is None:
        return None, None
    from_bank = max(0.0, d - half_width_m)
    return round(from_bank, 1), from_bank <= buffer_m


def parse_points(text: str) -> list[list[float]]:
    """Accepts lines of 'lat, lng' as copied from Google Maps (right-click a point)."""
    points: list[list[float]] = []
    for raw in text.replace(";", "\n").splitlines():
        parts = [p for p in raw.replace(",", " ").split() if p]
        if len(parts) < 2:
            continue
        lat, lng = float(parts[0]), float(parts[1])
        if not (-90 <= lat <= 90 and -180 <= lng <= 180):
            raise ValueError(f"Out of range: {raw.strip()}")
        points.append([lat, lng])
    if len(points) < 2:
        raise ValueError("Give at least two points along the river.")
    return points


def points_from_geojson(doc: dict) -> list[list[float]]:
    """Reads the first LineString in a GeoJSON document ([lng, lat] order)."""
    def walk(node):
        if isinstance(node, dict):
            if node.get("type") == "LineString":
                return node["coordinates"]
            if node.get("type") == "MultiLineString":
                return [c for part in node["coordinates"] for c in part]
            for v in node.values():
                found = walk(v)
                if found:
                    return found
        if isinstance(node, list):
            for v in node:
                found = walk(v)
                if found:
                    return found
        return None

    coords = walk(doc)
    if not coords or len(coords) < 2:
        raise ValueError("No LineString found in the GeoJSON.")
    return [[float(c[1]), float(c[0])] for c in coords]
