import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

/// One run of ayahs inside a single surah.
typedef VerseRange = ({int surah, int from, int to});

/// A typed or pasted verse list such as "1:1-7; 2:1-5, 255; 112  # Manzil".
class VerseList {
  VerseList._(this.ranges, this.title, this.error);

  final List<VerseRange> ranges;

  /// The text after the first "#", used to name the video.
  final String title;

  /// Why the list cannot be captured, or null if it can.
  final String? error;

  int get verseCount => ranges.fold(0, (n, r) => n + r.to - r.from + 1);

  /// Separators: semicolon or new line. A comma adds more verses from the
  /// same surah. Accepted forms: 112, 78-114, 2:255, 2:1-5, 2:284-3:9.
  static VerseList parse(String text, int Function(int surah) ayahCount) {
    final ranges = <VerseRange>[];
    var title = '';
    VerseList fail(String why) => VerseList._(const [], title, why);

    final form = RegExp(r'^(\d+)(?::(\d+))?(?:-(\d+)(?::(\d+))?)?$');
    for (var line in text.split('\n')) {
      final hash = line.indexOf('#');
      if (hash >= 0) {
        if (title.isEmpty) title = line.substring(hash + 1).trim();
        line = line.substring(0, hash);
      }
      for (final group in line.split(';')) {
        int? context; // set once the group names a surah:ayah
        for (final raw in group.split(',')) {
          var part = raw
              .replaceAll(RegExp(r'[(){}\[\]]'), '')
              .replaceAll(RegExp('[–—]'), '-')
              .replaceAllMapped(RegExp(r'\s*([:-])\s*'), (m) => m[1]!)
              .trim();
          if (part.isEmpty) continue;
          if (context != null && !part.split('-').first.contains(':')) {
            part = '$context:$part';
          }
          final m = form.firstMatch(part);
          if (m == null) return fail('Cannot read “${raw.trim()}”');
          final a = int.tryParse(m[1]!) ?? 0;
          final b = int.tryParse(m[2] ?? '');
          final c = int.tryParse(m[3] ?? '');
          final d = int.tryParse(m[4] ?? '');

          final int surah1 = a;
          int surah2 = a;
          int? from = b;
          int? to = b;
          if (d != null) {
            surah2 = c!; // 2:284-3:9
            from = b ?? 1;
            to = d;
          } else if (c != null && b != null) {
            to = c; // 2:1-5, or the short form 2:255-7
            final start = m[2]!, end = m[3]!;
            if (c < b && end.length < start.length) {
              to = int.parse(
                  start.substring(0, start.length - end.length) + end);
            }
          } else if (c != null) {
            surah2 = c; // 78-114
          }

          if (surah1 < 1 || surah2 > 114 || surah2 < surah1) {
            return fail('“${raw.trim()}” has a wrong surah number');
          }
          for (var s = surah1; s <= surah2; s++) {
            final count = ayahCount(s);
            final first = s == surah1 ? from ?? 1 : 1;
            final last = s == surah2 ? to ?? count : count;
            if (first < 1 || last > count || last < first) {
              return fail('“${raw.trim()}”: surah $s has ayahs 1 to $count');
            }
            ranges.add((surah: s, from: first, to: last));
          }
          if (b != null) context = surah2;
        }
      }
    }
    return VerseList._(ranges, title, null);
  }

  /// A name that is safe to save the video under.
  String get fileName {
    var name = title
        .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1F]'), '-')
        .replaceFirst(RegExp(r'^[.\s]+'), '');
    name = String.fromCharCodes(name.runes.take(60)).trim();
    if (name.isNotEmpty || ranges.isEmpty) return name;

    String label(VerseRange r) => r.to > r.from
        ? '${r.surah}.${r.from}-${r.to}'
        : '${r.surah}.${r.from}';
    return ranges.length == 1
        ? 'Verses ${label(ranges.first)}'
        : 'Verses ${label(ranges.first)} to ${label(ranges.last)} '
            '(${ranges.length} ranges)';
  }
}

/// Everything chosen in the Capture dialog, remembered between launches.
class CaptureSettings {
  int fromJuz = 1;
  int toJuz = 30;

  /// Capture the list in [verses] as one video instead of whole Juz.
  bool byVerses = false;
  String verses = '';
  String folder = path.join(
      Platform.environment['HOME'] ?? '.', 'Movies', 'SubStitcher Capture');

  /// Part of the app window to record, in fractions (0...1) of its size.
  Rect area = const Rect.fromLTWH(0, 0, 1, 1);
  int fps = 30;
  bool captureHevc = false;
  bool skipExisting = true;

  bool encode = true;
  String resolution = '1080p'; // original | 1080p | 720p
  String videoCodec = 'x265'; // x265 | x264
  int crf = 28;
  String audioCodec = 'aac'; // aac | opus
  int audioKbps = 32;
  bool deleteOriginal = false;

  static const _key = 'juzCaptureSettings';

  static Future<CaptureSettings> load() async {
    final s = CaptureSettings();
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return s;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      s.fromJuz = j['fromJuz'] ?? s.fromJuz;
      s.toJuz = j['toJuz'] ?? s.toJuz;
      s.byVerses = j['byVerses'] ?? s.byVerses;
      s.verses = j['verses'] ?? s.verses;
      s.folder = j['folder'] ?? s.folder;
      final a = (j['area'] as List?)?.map((v) => (v as num).toDouble()).toList();
      if (a != null) s.area = Rect.fromLTWH(a[0], a[1], a[2], a[3]);
      s.fps = j['fps'] ?? s.fps;
      s.captureHevc = j['captureHevc'] ?? s.captureHevc;
      s.skipExisting = j['skipExisting'] ?? s.skipExisting;
      s.encode = j['encode'] ?? s.encode;
      s.resolution = j['resolution'] ?? s.resolution;
      s.videoCodec = j['videoCodec'] ?? s.videoCodec;
      s.crf = j['crf'] ?? s.crf;
      s.audioCodec = j['audioCodec'] ?? s.audioCodec;
      s.audioKbps = j['audioKbps'] ?? s.audioKbps;
      s.deleteOriginal = j['deleteOriginal'] ?? s.deleteOriginal;
    } catch (e) {
      print('Capture settings could not be read: $e');
    }
    return s;
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'fromJuz': fromJuz,
        'toJuz': toJuz,
        'byVerses': byVerses,
        'verses': verses,
        'folder': folder,
        'area': [area.left, area.top, area.width, area.height],
        'fps': fps,
        'captureHevc': captureHevc,
        'skipExisting': skipExisting,
        'encode': encode,
        'resolution': resolution,
        'videoCodec': videoCodec,
        'crf': crf,
        'audioCodec': audioCodec,
        'audioKbps': audioKbps,
        'deleteOriginal': deleteOriginal,
      }),
    );
  }
}

/// The macOS recorder (see MainFlutterWindow.swift).
class NativeCapture {
  static const _channel = MethodChannel('substitcher/capture');

  /// Called when macOS stops a recording on its own.
  static void onFailure(void Function(String message)? handler) {
    _channel.setMethodCallHandler(handler == null
        ? null
        : (call) async {
            if (call.method == 'failed') handler('${call.arguments}');
          });
  }

  static Future<bool> permission() async =>
      await _channel.invokeMethod<bool>('permission') ?? false;

  static Future<void> start(String output, CaptureSettings s) =>
      _channel.invokeMethod('start', {
        'output': output,
        'x': s.area.left,
        'y': s.area.top,
        'w': s.area.width,
        'h': s.area.height,
        'fps': s.fps,
        'hevc': s.captureHevc,
      });

  static Future<void> stop() => _channel.invokeMethod('stop');
}

/// Shrinks captured videos with the Homebrew (or MacPorts) ffmpeg. The bundled
/// LGPL build has no x264/x265, so it is deliberately not used here.
class BatchEncoder {
  BatchEncoder._(this.ffmpeg);

  final String ffmpeg;
  Process? _process;
  bool cancelled = false;

  static Future<BatchEncoder?> find() async {
    for (final p in const [
      '/opt/homebrew/bin/ffmpeg',
      '/usr/local/bin/ffmpeg',
      '/opt/local/bin/ffmpeg',
    ]) {
      if (await File(p).exists()) return BatchEncoder._(p);
    }
    return null;
  }

  static String outputFor(String input) =>
      '${path.withoutExtension(input)} (compressed).mp4';

  void cancel() {
    cancelled = true;
    _process?.kill();
  }

  /// Returns a one-line result. Throws if ffmpeg fails.
  Future<String> encode(
    String input,
    CaptureSettings s, {
    required Duration duration,
    required void Function(double fraction) onProgress,
  }) async {
    final output = outputFor(input);
    final part = '$output.part';
    final height = switch (s.resolution) {
      '1080p' => 1080,
      '720p' => 720,
      _ => null,
    };
    final watch = Stopwatch()..start();
    final process = await Process.start(ffmpeg, [
      '-hide_banner', '-nostdin', '-loglevel', 'error', '-y',
      '-i', input,
      '-map', '0:v:0', '-map', '0:a?',
      // Never upscales; -2 keeps the aspect ratio with an even width.
      if (height != null) ...['-vf', "scale=-2:'min($height,ih)':flags=lanczos"],
      '-c:v', s.videoCodec == 'x265' ? 'libx265' : 'libx264',
      '-preset', 'medium',
      '-crf', '${s.crf}',
      '-pix_fmt', 'yuv420p',
      if (s.videoCodec == 'x265') ...[
        '-tag:v', 'hvc1', '-x265-params', 'log-level=error',
      ],
      '-c:a', s.audioCodec == 'opus' ? 'libopus' : 'aac',
      '-b:a', '${s.audioKbps}k',
      '-movflags', '+faststart',
      '-progress', 'pipe:1', '-nostats',
      '-f', 'mp4', part,
    ]);
    _process = process;
    if (cancelled) process.kill();

    final errors = StringBuffer();
    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(errors.write);
    final stdoutDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach((line) {
      if (!line.startsWith('out_time_us=')) return;
      final us = int.tryParse(line.substring('out_time_us='.length));
      if (us != null && duration > Duration.zero) {
        onProgress((us / duration.inMicroseconds).clamp(0.0, 1.0));
      }
    });
    final code = await process.exitCode;
    await Future.wait([stderrDone, stdoutDone]);
    _process = null;

    final partFile = File(part);
    if (code != 0 || cancelled) {
      if (await partFile.exists()) await partFile.delete();
      if (cancelled) return 'cancelled';
      throw Exception('ffmpeg failed: ${errors.toString().trim()}');
    }
    final before = await File(input).length();
    final after = await partFile.length();
    await partFile.rename(output);
    // The original only goes when the new file is really smaller.
    if (s.deleteOriginal && after < before) await File(input).delete();

    String mb(int bytes) => '${(bytes / 1000000).toStringAsFixed(1)} MB';
    final t = watch.elapsed;
    final took = t.inMinutes > 0
        ? '${t.inMinutes}m ${t.inSeconds % 60}s'
        : '${t.inSeconds}s';
    final change = before > 0 ? ((before - after) * 100 / before).round() : 0;
    final percent = change >= 0 ? '$change% less' : '${-change}% more';
    return '${path.basename(input)}: ${mb(before)} → ${mb(after)} ($percent), took $took';
  }
}
