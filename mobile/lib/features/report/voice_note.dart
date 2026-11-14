import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';

/// Optional voice note: tap to record, tap to stop, tap to listen or delete.
/// For people who would rather speak than type. Capped at 60 seconds and
/// recorded at speech quality so it stays around 250 KB.
class VoiceNote extends StatefulWidget {
  const VoiceNote({super.key, required this.onChanged});

  final ValueChanged<String?> onChanged;

  @override
  State<VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends State<VoiceNote> {
  static const _maxSeconds = 60;
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  Timer? _ticker;
  String? _path;
  bool _recording = false;
  bool _playing = false;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) showNote(context, context.t('voice_permission'));
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = p.join(dir.path, 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a');
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 16000, numChannels: 1), path: path);
      setState(() {
        _recording = true;
        _seconds = 0;
      });
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
        if (_seconds >= _maxSeconds) _stop();
      });
    } catch (_) {
      if (mounted) showNote(context, context.t('voice_error'));
    }
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _path = path;
    });
    widget.onChanged(path);
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _player.stop();
      setState(() => _playing = false);
    } else if (_path != null) {
      await _player.play(DeviceFileSource(_path!));
      setState(() => _playing = true);
    }
  }

  Future<void> _delete() async {
    await _player.stop();
    final path = _path;
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    setState(() {
      _path = null;
      _playing = false;
      _seconds = 0;
    });
    widget.onChanged(null);
  }

  String get _clock => '0:${_seconds.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final hasNote = _path != null && !_recording;
    final (Color bg, Color edge) = _recording ? (Eco.lateriteSoft, Eco.laterite) : (Eco.raised, Eco.lineStrong);
    return AnimatedContainer(
      duration: Eco.smooth,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Eco.r), border: Border.all(color: edge, width: 1.5)),
      child: Row(children: [
        _CircleAction(
          icon: _recording ? Icons.stop_rounded : (hasNote ? (_playing ? Icons.stop_rounded : Icons.play_arrow_rounded) : Icons.mic_rounded),
          color: _recording ? Eco.laterite : Eco.green,
          label: _recording ? t('voice_stop') : (hasNote ? t(_playing ? 'voice_stop_playing' : 'voice_play') : t('voice_record')),
          onTap: _recording ? _stop : (hasNote ? _togglePlay : _start),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            liveRegion: _recording,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_recording ? t('voice_recording', {'time': _clock}) : (hasNote ? t('voice_ready', {'time': _clock}) : t('voice_title')), style: EcoText.label),
              Text(_recording ? t('voice_tap_stop') : (hasNote ? t('voice_attached') : t('voice_hint')), style: EcoText.soft),
            ]),
          ),
        ),
        if (hasNote)
          IconButton(
            tooltip: t('voice_delete'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _delete,
            icon: const Icon(Icons.delete_rounded, color: Eco.lateriteEdge),
          ),
      ]),
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.icon, required this.color, required this.label, required this.onTap});

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: Eco.touch, height: Eco.touch, child: Icon(icon, color: Colors.white, size: 30)),
        ),
      ),
    );
  }
}
