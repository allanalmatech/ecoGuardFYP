import 'dart:math' as math;

/// Buffer-zone check, mirrored from backend/app/services/geo.py so the phone
/// can tell the reporter the result without a connection. The server repeats
/// the check on arrival and its answer is the one of record.
class RiverBoundary {
  const RiverBoundary({required this.points, this.bufferM = 100, this.halfWidthM = 10, this.validated = false});

  /// River line as [lat, lng] pairs, traced along the water.
  final List<List<double>> points;
  final double bufferM;
  final double halfWidthM;
  final bool validated;

  factory RiverBoundary.fromJson(Map<String, dynamic> json) => RiverBoundary(
        points: [
          for (final p in json['points'] as List) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
        ],
        bufferM: (json['buffer_m'] as num?)?.toDouble() ?? 100,
        halfWidthM: (json['half_width_m'] as num?)?.toDouble() ?? 10,
        validated: json['validated'] == true,
      );

  static const _earthRadiusM = 6371000.0;

  static double _rad(double deg) => deg * math.pi / 180;

  /// Metres from the point to the river line, or null with no usable line.
  double? distanceToLine(double lat, double lng) {
    if (points.length < 2) return null;
    final cosLat = math.cos(_rad(lat));
    double x(double lon) => _rad(lon) * cosLat * _earthRadiusM;
    double y(double la) => _rad(la) * _earthRadiusM;
    final px = x(lng), py = y(lat);
    var best = double.infinity;
    for (var i = 0; i < points.length - 1; i++) {
      final ax = x(points[i][1]), ay = y(points[i][0]);
      final bx = x(points[i + 1][1]), by = y(points[i + 1][0]);
      final dx = bx - ax, dy = by - ay;
      final lengthSq = dx * dx + dy * dy;
      final t = lengthSq == 0 ? 0.0 : (((px - ax) * dx + (py - ay) * dy) / lengthSq).clamp(0.0, 1.0);
      final ex = px - (ax + t * dx), ey = py - (ay + t * dy);
      best = math.min(best, math.sqrt(ex * ex + ey * ey));
    }
    return best;
  }

  /// Distance from the high-water mark, and whether that is inside the buffer.
  ({double distanceM, bool inside})? check(double lat, double lng) {
    final d = distanceToLine(lat, lng);
    if (d == null) return null;
    final fromBank = math.max(0.0, d - halfWidthM);
    return (distanceM: fromBank, inside: fromBank <= bufferM);
  }
}
