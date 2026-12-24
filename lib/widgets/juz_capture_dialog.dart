import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

import '../services/ffmpeg_service.dart';
import '../services/juz_capture_service.dart';

enum CaptureAction { start, selectArea }

/// Edits [s] in place. Returns null if closed.
Future<CaptureAction?> showCaptureSettingsDialog(
    BuildContext context, CaptureSettings s) {
  return showDialog<CaptureAction>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Widget pick<T>(String label, T value, Map<T, String> items,
            void Function(T) onPicked) {
          return Row(mainAxisSize: MainAxisSize.min, children: [
            Text('$label  ', style: const TextStyle(fontSize: 13)),
            DropdownButton<T>(
              value: value,
              isDense: true,
              style: const TextStyle(fontSize: 13, color: Colors.white),
              items: [
                for (final e in items.entries)
                  DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => onPicked(v));
              },
            ),
          ]);
        }

        Widget check(String label, bool value, void Function(bool) onChanged) {
          return CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(label),
            value: value,
            onChanged: (v) => setState(() => onChanged(v ?? false)),
          );
        }

        final juz = {for (var i = 1; i <= 30; i++) i: '$i'};
        final wholeWindow = s.area == const Rect.fromLTWH(0, 0, 1, 1);
        return AlertDialog(
          title: const Text('Capture Juz videos', style: TextStyle(fontSize: 16)),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 24, runSpacing: 12, children: [
                    pick<int>('From Juz', s.fromJuz, juz, (v) {
                      s.fromJuz = v;
                      if (s.toJuz < v) s.toJuz = v;
                    }),
                    pick<int>('To Juz', s.toJuz, juz, (v) {
                      s.toJuz = v;
                      if (s.fromJuz > v) s.fromJuz = v;
                    }),
                    pick<int>('Frame rate', s.fps,
                        const {30: '30 fps', 60: '60 fps'}, (v) => s.fps = v),
                    pick<bool>(
                        'Capture codec',
                        s.captureHevc,
                        const {false: 'H.264', true: 'HEVC'},
                        (v) => s.captureHevc = v),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: Text(
                        wholeWindow
                            ? 'Area: whole window'
                            : 'Area: ${(s.area.width * 100).round()}% × ${(s.area.height * 100).round()}% of the window',
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          Navigator.pop(ctx, CaptureAction.selectArea),
                      child: const Text('Select area'),
                    ),
                    TextButton(
                      onPressed: wholeWindow
                          ? null
                          : () => setState(() =>
                              s.area = const Rect.fromLTWH(0, 0, 1, 1)),
                      child: const Text('Whole window'),
                    ),
                  ]),
                  Row(children: [
                    Expanded(
                        child: Text('Save to: ${s.folder}',
                            maxLines: 2, overflow: TextOverflow.ellipsis)),
                    TextButton(
                      onPressed: () async {
                        final dir = await FilePicker.getDirectoryPath();
                        if (dir != null) setState(() => s.folder = dir);
                      },
                      child: const Text('Change'),
                    ),
                  ]),
                  check('Skip Juz already captured', s.skipExisting,
                      (v) => s.skipExisting = v),
                  check('Hide the volume pop-up while recording', s.hideVolume,
                      (v) => s.hideVolume = v),
                  const Divider(),
                  check('Encode all after capturing (Homebrew ffmpeg)',
                      s.encode, (v) => s.encode = v),
                  if (s.encode) ...[
                    Wrap(spacing: 24, runSpacing: 12, children: [
                      pick<String>(
                          'Resolution',
                          s.resolution,
                          const {
                            'original': 'Original',
                            '1080p': '1080p',
                            '720p': '720p'
                          },
                          (v) => s.resolution = v),
                      pick<String>(
                          'Video',
                          s.videoCodec,
                          const {'x265': 'x265', 'x264': 'x264'},
                          (v) => s.videoCodec = v),
                      pick<int>(
                          'CRF',
                          s.crf,
                          const {
                            28: '28 (smaller)',
                            23: '23 (better)',
                            18: '18 (best)'
                          },
                          (v) => s.crf = v),
                      pick<String>(
                          'Audio',
                          s.audioCodec,
                          const {'aac': 'AAC', 'opus': 'Opus'},
                          (v) => s.audioCodec = v),
                      pick<int>(
                          'Bitrate',
                          s.audioKbps,
                          const {16: '16k', 32: '32k', 192: '192k'},
                          (v) => s.audioKbps = v),
                    ]),
                    check('Delete originals after a successful encode',
                        s.deleteOriginal, (v) => s.deleteOriginal = v),
                  ],
                  const SizedBox(height: 8),
                  const Text(
                    'Press Esc to stop capturing. The window stays on top, and the progress shows in its title bar.',
                    style: TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close')),
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(ctx, CaptureAction.start),
              child: const Text('Start capture'),
            ),
          ],
        );
      },
    ),
  );
}

/// Drag a rectangle over the player. Returns fractions of the window, or null.
Future<Rect?> showCaptureAreaSelector(BuildContext context) {
  return showGeneralDialog<Rect>(
    context: context,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (ctx, _, __) => const _AreaSelector(),
  );
}

class _AreaSelector extends StatefulWidget {
  const _AreaSelector();

  @override
  State<_AreaSelector> createState() => _AreaSelectorState();
}

class _AreaSelectorState extends State<_AreaSelector> {
  Offset? _from;
  Offset? _to;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final rect = _from == null || _to == null
        ? null
        : Rect.fromPoints(_from!, _to!).intersect(Offset.zero & size);
    return MouseRegion(
      cursor: SystemMouseCursors.precise,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context),
        onPanStart: (d) => setState(() {
          _from = d.localPosition;
          _to = d.localPosition;
        }),
        onPanUpdate: (d) => setState(() => _to = d.localPosition),
        onPanEnd: (_) {
          final r = rect;
          if (r == null || r.width < 40 || r.height < 40) {
            Navigator.pop(context);
            return;
          }
          Navigator.pop(
            context,
            Rect.fromLTWH(r.left / size.width, r.top / size.height,
                r.width / size.width, r.height / size.height),
          );
        },
        child: CustomPaint(
          size: size,
          painter: _AreaPainter(rect),
          child: const Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Material(
                color: Colors.black87,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Drag over the area to record (click to cancel)',
                      style: TextStyle(color: Colors.white)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter(this.rect);

  final Rect? rect;

  @override
  void paint(Canvas canvas, Size size) {
    var shade = Path()..addRect(Offset.zero & size);
    if (rect != null) {
      shade = Path.combine(
          PathOperation.difference, shade, Path()..addRect(rect!));
      canvas.drawRect(
          rect!,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.redAccent);
    }
    canvas.drawPath(shade, Paint()..color = Colors.black38);
  }

  @override
  bool shouldRepaint(_AreaPainter old) => old.rect != rect;
}

/// Encodes [files] one at a time, showing progress. Returns the result lines.
Future<List<String>> showBatchEncodeDialog(
  BuildContext context, {
  required BatchEncoder encoder,
  required CaptureSettings settings,
  required FFmpegService probe,
  required List<String> files,
}) async {
  final lines = await showDialog<List<String>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BatchEncodeDialog(encoder, settings, probe, files),
  );
  return lines ?? const [];
}

class _BatchEncodeDialog extends StatefulWidget {
  const _BatchEncodeDialog(
      this.encoder, this.settings, this.probe, this.files);

  final BatchEncoder encoder;
  final CaptureSettings settings;
  final FFmpegService probe;
  final List<String> files;

  @override
  State<_BatchEncodeDialog> createState() => _BatchEncodeDialogState();
}

class _BatchEncodeDialogState extends State<_BatchEncodeDialog> {
  final List<String> _lines = [];
  int _index = 0;
  double _fraction = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    for (var i = 0; i < widget.files.length; i++) {
      if (widget.encoder.cancelled) break;
      final file = widget.files[i];
      if (mounted) {
        setState(() {
          _index = i;
          _fraction = 0;
        });
      }
      try {
        final duration = await widget.probe.getAudioDuration(file);
        final line = await widget.encoder.encode(
          file,
          widget.settings,
          duration: duration,
          onProgress: (f) {
            if (mounted) setState(() => _fraction = f);
          },
        );
        _lines.add(line);
      } catch (e) {
        _lines.add('${path.basename(file)}: $e');
      }
    }
    if (mounted) Navigator.pop(context, _lines);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Encoding ${_index + 1} of ${widget.files.length}',
          style: const TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(path.basename(widget.files[_index])),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _fraction),
          const SizedBox(height: 8),
          Text('${(_fraction * 100).round()}%'),
          if (_lines.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_lines.last,
                style: const TextStyle(fontSize: 12, color: Colors.white54)),
          ],
        ]),
      ),
      actions: [
        TextButton(
            onPressed: widget.encoder.cancel, child: const Text('Cancel')),
      ],
    );
  }
}
