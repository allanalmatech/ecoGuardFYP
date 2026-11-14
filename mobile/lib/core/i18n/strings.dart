import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:xml/xml.dart';

import '../config.dart';

/// All on-screen text comes from XML dictionaries in assets/i18n/<code>.xml:
///
///   <resources><string name="home_report">Report</string></resources>
///
/// Adding a language is: copy en.xml, translate the values, add the code to
/// [AppConfig.supportedLanguages]. English fills any key a translation lacks.
class Strings extends ChangeNotifier {
  Map<String, String> _active = const {};
  Map<String, String> _fallback = const {};
  String _code = 'en';

  String get code => _code;

  Future<void> load(String code) async {
    final wanted = AppConfig.supportedLanguages.containsKey(code) ? code : 'en';
    if (_fallback.isEmpty) _fallback = await _read('en');
    _active = wanted == 'en' ? _fallback : await _read(wanted);
    _code = wanted;
    notifyListeners();
  }

  static Future<Map<String, String>> _read(String code) async {
    try {
      return parse(await rootBundle.loadString('assets/i18n/$code.xml'));
    } catch (_) {
      return const {};
    }
  }

  /// Exposed for tests.
  static Map<String, String> parse(String source) {
    final out = <String, String>{};
    for (final node in XmlDocument.parse(source).findAllElements('string')) {
      final name = node.getAttribute('name');
      if (name != null) out[name] = node.innerText.trim();
    }
    return out;
  }

  /// Looks up [key]; `{name}` placeholders are filled from [args].
  String t(String key, [Map<String, Object?> args = const {}]) {
    var text = _active[key] ?? _fallback[key] ?? key;
    args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
    return text;
  }

  bool has(String key) => _active.containsKey(key) || _fallback.containsKey(key);
}

class StringsScope extends InheritedNotifier<Strings> {
  const StringsScope({super.key, required Strings strings, required super.child}) : super(notifier: strings);

  static Strings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StringsScope>()!.notifier!;
}

extension StringsContext on BuildContext {
  /// `context.t('home_report')` rebuilds the widget when the language changes.
  String t(String key, [Map<String, Object?> args = const {}]) => StringsScope.of(this).t(key, args);
}
