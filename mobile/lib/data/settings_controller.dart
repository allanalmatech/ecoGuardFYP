import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/device/device_profile.dart';
import '../core/i18n/strings.dart';
import '../core/storage/prefs.dart';

/// Language and comfort settings (motion, contrast, text size, vibration).
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs, this.strings, this.device);

  final Prefs _prefs;
  final Strings strings;
  final DeviceProfile device;

  bool get languageChosen => _prefs.language != null;
  String get language => strings.code;
  bool get reduceMotion => _prefs.reduceMotion;
  bool get highContrast => _prefs.highContrast;
  bool get largeText => _prefs.largeText;
  bool get vibrate => _prefs.vibrate;
  bool get tutorialSeen => _prefs.tutorialSeen;

  /// Decorative, looping animation runs only when the person has not asked
  /// for less motion and the phone can afford it.
  bool get ambientMotion => !reduceMotion && device.richMotion;

  Future<void> setLanguage(String code) async {
    _prefs.language = code;
    await strings.load(code);
    notifyListeners();
  }

  void setReduceMotion(bool v) {
    _prefs.reduceMotion = v;
    notifyListeners();
  }

  void setHighContrast(bool v) {
    _prefs.highContrast = v;
    notifyListeners();
  }

  void setLargeText(bool v) {
    _prefs.largeText = v;
    notifyListeners();
  }

  void setVibrate(bool v) {
    _prefs.vibrate = v;
    notifyListeners();
  }

  void setTutorialSeen(bool v) {
    _prefs.tutorialSeen = v;
    notifyListeners();
  }

  /// A short buzz confirms an action for people who cannot see the screen well.
  void buzz({bool strong = false}) {
    if (!vibrate) return;
    strong ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
  }
}
