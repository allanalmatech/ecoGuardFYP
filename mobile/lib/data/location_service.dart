import 'package:geolocator/geolocator.dart';

enum FixStatus { ok, serviceOff, denied, deniedForever, unavailable }

class Fix {
  const Fix(this.status, [this.position]);

  final FixStatus status;
  final Position? position;
}

/// Gets the phone's position for a report. GPS works without internet, so
/// this never blocks offline reporting. Coordinates are attached silently;
/// the person only ever sees "location attached" or a prompt to turn it on.
class LocationService {
  Future<Fix> currentFix() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return const Fix(FixStatus.serviceOff);
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return const Fix(FixStatus.denied);
      if (permission == LocationPermission.deniedForever) return const Fix(FixStatus.deniedForever);
      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
        );
        return Fix(FixStatus.ok, position);
      } catch (_) {
        // No fresh fix in time (indoors, cold start): a recent one is still useful.
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && DateTime.now().difference(last.timestamp).inMinutes < 10) return Fix(FixStatus.ok, last);
        return const Fix(FixStatus.unavailable);
      }
    } catch (_) {
      return const Fix(FixStatus.unavailable);
    }
  }

  Future<void> openSettings(FixStatus status) async {
    if (status == FixStatus.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}
