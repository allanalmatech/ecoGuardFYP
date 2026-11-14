import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';

/// The kinds of harm officers asked to hear about. Each has a picture and a
/// colour so the choice does not depend on reading.
class ReportCategory {
  const ReportCategory(this.key, this.icon, this.tone);

  final String key;
  final IconData icon;
  final Color tone;

  /// Dictionary key for the label, e.g. `cat_construction`.
  String get labelKey => 'cat_$key';

  static const all = <ReportCategory>[
    ReportCategory('construction', Icons.foundation_rounded, Eco.laterite),
    ReportCategory('waste_dumping', Icons.delete_rounded, Color(0xFF6B5B4D)),
    ReportCategory('cultivation', Icons.grass_rounded, Eco.green),
    ReportCategory('sand_mining', Icons.landslide_rounded, Color(0xFFA8741A)),
    ReportCategory('grazing', Icons.pets_rounded, Color(0xFF5D7A2A)),
    ReportCategory('wastewater', Icons.water_drop_rounded, Eco.water),
    ReportCategory('vegetation_clearing', Icons.forest_rounded, Color(0xFF3D5A44)),
    ReportCategory('other', Icons.help_rounded, Eco.inkSoft),
  ];

  static ReportCategory of(String? key) => all.firstWhere((c) => c.key == key, orElse: () => all.last);
}
