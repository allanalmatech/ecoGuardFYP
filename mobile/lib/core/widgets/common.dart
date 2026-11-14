import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../i18n/strings.dart';
import '../theme/tokens.dart';
import 'tactile.dart';

/// Language-neutral date, e.g. "14/11 09:20".
String formatWhen(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
}

/// Icon, colour and dictionary key for where a report stands. One mapping,
/// used by every list and detail view so a state always looks the same.
({IconData icon, Color color, Color text, String key}) reportState(LocalReport r) {
  if (r.syncState == SyncState.failed) {
    return (icon: Icons.error_rounded, color: Eco.lateriteSoft, text: Eco.lateriteEdge, key: 'sync_failed');
  }
  if (r.syncState != SyncState.sent) {
    return (icon: Icons.schedule_send_rounded, color: Eco.sunSoft, text: const Color(0xFF5A4100), key: r.syncState == SyncState.sending ? 'sync_sending' : 'sync_waiting');
  }
  return switch (r.status) {
    'resolved' => (icon: Icons.verified_rounded, color: Eco.shootSoft, text: const Color(0xFF2C5410), key: 'status_resolved'),
    'rejected' => (icon: Icons.block_rounded, color: const Color(0xFFE2E9DF), text: Eco.ink, key: 'status_rejected'),
    'field_verified' => (icon: Icons.fact_check_rounded, color: Eco.waterSoft, text: const Color(0xFF124A5A), key: 'status_field_verified'),
    'assigned' => (icon: Icons.directions_walk_rounded, color: Eco.waterSoft, text: const Color(0xFF124A5A), key: 'status_assigned'),
    'accepted' => (icon: Icons.thumb_up_rounded, color: Eco.shootSoft, text: const Color(0xFF2C5410), key: 'status_accepted'),
    _ => (icon: Icons.visibility_rounded, color: Eco.waterSoft, text: const Color(0xFF124A5A), key: 'status_under_review'),
  };
}

class StateTag extends StatelessWidget {
  const StateTag(this.report, {super.key});

  final LocalReport report;

  @override
  Widget build(BuildContext context) {
    final s = reportState(report);
    return Tag(context.t(s.key), icon: s.icon, color: s.color, textColor: s.text);
  }
}

/// A photo from the phone's storage, decoded at thumbnail size so long lists
/// stay light on memory. Falls back to a plain tile if the file is gone.
class LocalPhoto extends StatelessWidget {
  const LocalPhoto(this.path, {super.key, this.size = 64, this.decodeWidth = 200, this.radius = 12});

  final String path;
  final double size;
  final int decodeWidth;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.file(
        File(path),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: Eco.line,
          child: const Icon(Icons.image_not_supported_rounded, color: Eco.inkSoft),
        ),
      ),
    );
  }
}

/// Friendly empty screen: a picture, one sentence and, when useful, a way forward.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: Eco.paper, shape: BoxShape.circle, border: Border.all(color: Eco.line), boxShadow: Eco.lift()),
            child: Icon(icon, size: 40, color: Eco.green),
          ),
          const SizedBox(height: 20),
          Text(title, style: EcoText.heading, textAlign: TextAlign.center),
          if (body != null) ...[const SizedBox(height: 8), Text(body!, style: EcoText.soft, textAlign: TextAlign.center)],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}

void showNote(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Turns a server or client failure into words in the user's language.
/// Server messages are already plain sentences; local codes are dictionary keys.
String failureText(BuildContext context, Object error) {
  final raw = error.toString();
  final strings = StringsScope.of(context);
  if (raw == 'offline') return strings.t('error_offline');
  return strings.has(raw) ? strings.t(raw) : raw;
}
