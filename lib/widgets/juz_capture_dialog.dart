import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

import '../services/ffmpeg_service.dart';
import '../services/juz_capture_service.dart';

/// Edits [s] in place. Returns true to start capturing.
Future<bool> showCaptureSettingsDialog(
  BuildContext context,
  CaptureSettings s, {
  required int Function(int surah) ayahCount,
}) async {
  // Changing it rebuilds the text field with the pasted text.
  var pasted = 0;
  final start = await showDialog<bool>(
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

        // Only Juz that start or end a video can be picked.
        final n = s.juzPerVideo;
        final fromChoices = {for (var i = 1; i <= 30; i += n) i: '$i'};
        final toChoices = {for (var i = n; i <= 30; i += n) i: '$i'};
        final list =
            s.byVerses ? VerseList.parse(s.verses, ayahCount) : null;
        final canStart =
            list == null || (list.error == null && list.ranges.isNotEmpty);
        return AlertDialog(
          title: const Text('Capture videos', style: TextStyle(fontSize: 16)),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Juz')),
                      ButtonSegment(value: true, label: Text('Verses')),
                    ],
                    selected: {s.byVerses},
                    onSelectionChanged: (v) =>
                        setState(() => s.byVerses = v.first),
                  ),
                  const SizedBox(height: 12),
                  if (s.byVerses) ...[
                    TextFormField(
                      key: ValueKey(pasted),
                      initialValue: s.verses,
                      minLines: 2,
                      maxLines: 5,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: '1:1-7; 2:1-5, 255; 2:284-3:9; 112-114',
                      ),
                      onChanged: (v) => setState(() => s.verses = v),
                    ),
                    Row(children: [
                      Expanded(
                        child: Text(
                          list!.error ??
                              (list.ranges.isEmpty
                                  ? 'Type verses, or press Copy next to a topic’s All button and paste here.'
                                  : 'One video: ${list.ranges.length} range${list.ranges.length == 1 ? '' : 's'}, '
                                      '${list.verseCount} verse${list.verseCount == 1 ? '' : 's'}'),
                          style: TextStyle(
                              fontSize: 12,
                              color: list.error == null
                                  ? Colors.white54
                                  : Colors.orangeAccent),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final data =
                              await Clipboard.getData(Clipboard.kTextPlain);
                          final text = data?.text?.trim() ?? '';
                          if (text.isEmpty || !ctx.mounted) return;
                          setState(() {
                            s.verses = text;
                            pasted++;
                          });
                        },
                        child: const Text('Paste'),
                      ),
                    ]),
                    const SizedBox(height: 8),
                  ],
                  if (!s.byVerses) ...[
                    Wrap(spacing: 24, runSpacing: 12, children: [
                      pick<int>(
                          'Each video',
                          n,
                          const {1: '1 Juz', 3: '3 Juz', 30: 'Whole Quran'},
                          (v) => s.juzPerVideo = v),
                      if (n < 30) ...[
                        pick<int>('From Juz', s.firstJuz, fromChoices, (v) {
                          s.fromJuz = v;
                          if (s.toJuz < v) s.toJuz = v;
                        }),
                        pick<int>('To Juz', s.lastJuz, toChoices, (v) {
                          s.toJuz = v;
                          if (s.fromJuz > v) s.fromJuz = v;
                        }),
                      ],
                    ]),
                    if (n == 30)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'One very long video: keep about 35 GB free.',
                          style: TextStyle(
                              fontSize: 12, color: Colors.orangeAccent),
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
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
                  if (!s.byVerses)
                    check('Skip videos already captured', s.skipExisting,
                        (v) => s.skipExisting = v),
                  const Divider(),
                  check('Encode after each capture (Homebrew ffmpeg)',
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
                    ]),
                    check('Delete originals after a successful encode',
                        s.deleteOriginal, (v) => s.deleteOriginal = v),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    '${s.byVerses ? 'Press Esc to stop capturing.' : 'Press Esc once to stop after the current video, or twice to stop at once.'} '
                    'The video shows the window above the timeline. The window stays on top, and the progress shows in its title bar.',
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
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
              onPressed: canStart
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('Start capture'),
            ),
          ],
        );
      },
    ),
  );
  return start ?? false;
}

/// Encodes [files] one at a time, showing progress. Returns the result lines.
/// With [onStopAfter], offers to stop capturing once the encode is done.
Future<List<String>> showBatchEncodeDialog(
  BuildContext context, {
  required BatchEncoder encoder,
  required CaptureSettings settings,
  required FFmpegService probe,
  required List<String> files,
  VoidCallback? onStopAfter,
}) async {
  final lines = await showDialog<List<String>>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _BatchEncodeDialog(encoder, settings, probe, files, onStopAfter),
  );
  return lines ?? const [];
}

class _BatchEncodeDialog extends StatefulWidget {
  const _BatchEncodeDialog(
      this.encoder, this.settings, this.probe, this.files, this.onStopAfter);

  final BatchEncoder encoder;
  final CaptureSettings settings;
  final FFmpegService probe;
  final List<String> files;
  final VoidCallback? onStopAfter;

  @override
  State<_BatchEncodeDialog> createState() => _BatchEncodeDialogState();
}

class _BatchEncodeDialogState extends State<_BatchEncodeDialog> {
  final List<String> _lines = [];
  int _index = 0;
  double _fraction = 0;
  bool _stopping = false;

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
      title: Text(
          widget.files.length > 1
              ? 'Encoding ${_index + 1} of ${widget.files.length}'
              : 'Encoding',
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
        if (widget.onStopAfter != null)
          TextButton(
            onPressed: _stopping
                ? null
                : () {
                    widget.onStopAfter!();
                    setState(() => _stopping = true);
                  },
            child: Text(_stopping
                ? 'Will stop after this video'
                : 'Stop after this video'),
          ),
        TextButton(
            onPressed: widget.encoder.cancel, child: const Text('Cancel')),
      ],
    );
  }
}
