import 'dart:io';

import 'package:flutter/painting.dart';

/// How much the phone can comfortably do. Read once at start-up from the
/// kernel's memory report, then used to size caches, photos and motion so a
/// 1 GB phone stays responsive and a newer phone gets the full experience.
enum DeviceTier { low, mid, high }

class DeviceProfile {
  const DeviceProfile(this.tier, this.ramMb);

  final DeviceTier tier;
  final int ramMb;

  static Future<DeviceProfile> detect() async {
    var ramMb = 2048;
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        final line = (await File('/proc/meminfo').readAsLines()).firstWhere((l) => l.startsWith('MemTotal'));
        ramMb = int.parse(RegExp(r'\d+').firstMatch(line)!.group(0)!) ~/ 1024;
      }
    } catch (_) {
      // Unknown device: assume a mid-range phone.
    }
    final tier = ramMb <= 2200 ? DeviceTier.low : (ramMb <= 4500 ? DeviceTier.mid : DeviceTier.high);
    return DeviceProfile(tier, ramMb);
  }

  /// Longest photo edge in pixels. 1280 px keeps a wall or trench legible and
  /// a photo around 150 to 250 KB, which matters on a metered connection.
  double get photoMaxEdge => switch (tier) { DeviceTier.low => 1280.0, DeviceTier.mid => 1600.0, DeviceTier.high => 1920.0 };

  int get photoQuality => switch (tier) { DeviceTier.low => 68, DeviceTier.mid => 76, DeviceTier.high => 82 };

  /// Decoded-image cache budget.
  int get imageCacheBytes => (switch (tier) { DeviceTier.low => 16, DeviceTier.mid => 48, DeviceTier.high => 96 }) * 1024 * 1024;

  int get imageCacheCount => switch (tier) { DeviceTier.low => 30, DeviceTier.mid => 80, DeviceTier.high => 160 };

  /// Width to decode list thumbnails at, in physical pixels.
  int get thumbDecodeWidth => switch (tier) { DeviceTier.low => 160, DeviceTier.mid => 240, DeviceTier.high => 360 };

  /// Inbox messages kept on the phone.
  int get inboxLimit => switch (tier) { DeviceTier.low => 60, DeviceTier.mid => 150, DeviceTier.high => 300 };

  /// Continuous decorative animation is skipped on low-end phones.
  bool get richMotion => tier != DeviceTier.low;

  void apply() {
    PaintingBinding.instance.imageCache
      ..maximumSizeBytes = imageCacheBytes
      ..maximumSize = imageCacheCount;
  }
}
