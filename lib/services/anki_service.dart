import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:path/path.dart' as path;
import 'package:html/parser.dart' as html_parser;
import 'package:flutter/services.dart' show rootBundle;
import '../services/ffmpeg_service.dart';
import '../models/encoding_config.dart';

class FirstAyahCopiedException implements Exception {
  final String message;
  FirstAyahCopiedException(this.message);
  @override
  String toString() => message;
}

class MissingVersesException implements Exception {
  final List<String> missing;
  final String message;
  MissingVersesException(this.missing, this.message);
  @override
  String toString() => message;
}

class AnkiService {
  final FFmpegService _ffmpeg = FFmpegService();

  Future<Map<String, dynamic>> extractAndConvert(String apkgPath) async {
    final baseName = path.basenameWithoutExtension(apkgPath);
    final apkgDir = path.dirname(apkgPath);
    final outputDir = Directory(path.join(apkgDir, baseName));
    final outputMediaDir = Directory(path.join(outputDir.path, '${baseName}_media'));
    final csvPath = path.join(outputDir.path, '${baseName}_converted.csv');

    if (await outputDir.exists() &&
        await outputMediaDir.exists() &&
        await File(csvPath).exists()) {

      print('Using existing extraction from: ${outputDir.path}');

      int extractedCount = 0;
      if (await outputMediaDir.exists()) {
        final audioExtensions = ['mp3', 'm4a', 'm4b', 'ogg', 'wav', 'opus', 'flac', 'mkv'];
        await for (final file in outputMediaDir.list()) {
          if (file is File) {
            final ext = path.extension(file.path).toLowerCase().replaceFirst('.', '');
            if (audioExtensions.contains(ext)) {
              extractedCount++;
            }
          }
        }
      }

      print('Found $extractedCount existing audio files');

      final csvFile = File(csvPath);
      final csvBytes = await csvFile.readAsBytes();
      String csvContent;
      try {
        csvContent = utf8.decode(csvBytes);
      } catch (_) {
        csvContent = latin1.decode(csvBytes);
      }

      final csvData = Csv().decode(csvContent);

      if (csvData.isEmpty) {
        throw Exception('CSV file is empty');
      }

      final columns = csvData[0].map((e) => e.toString()).toList();
      print('Found ${columns.length} columns: ${columns.join(", ")}');

      final previewRows = <Map<String, String>>[];
      for (int i = 1; i < csvData.length && previewRows.length < 15; i++) {
        final row = csvData[i];
        final rowData = <String, String>{};

        for (int k = 0; k < columns.length; k++) {
          if (k < row.length) {
            rowData[columns[k]] = row[k].toString();
          } else {
            rowData[columns[k]] = '';
          }
        }

        if (rowData.isNotEmpty) {
          previewRows.add(rowData);
        }
      }

      return {
        'columns': columns,
        'preview': previewRows,
        'totalNotes': csvData.length - 1,
        'mediaDir': outputMediaDir.path,
        'mediaMap': <String, String>{},
        'tempDir': '',
        'outputDir': outputDir.path,
        'csvPath': csvPath,
        'extractedCount': extractedCount,
      };
    }

    final tempDir = Directory.systemTemp.createTempSync('anki_extract_');

    try {
      final bytes = await File(apkgPath).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);

      for (final file in archive) {
        final filename = file.name;
        if (file.isFile) {
          final data = file.content as List<int>;
          final outFile = File(path.join(tempDir.path, filename));
          await outFile.create(recursive: true);
          await outFile.writeAsBytes(data);
        }
      }

      final mediaMap = <String, String>{};
      final mediaFile = File(path.join(tempDir.path, 'media'));
      if (await mediaFile.exists()) {
        final mediaJson = await mediaFile.readAsString();
        final mediaData = jsonDecode(mediaJson) as Map<String, dynamic>;
        mediaData.forEach((key, value) {
          mediaMap[key] = value.toString();
        });
      }

      if (await outputDir.exists()) {
      } else {
        await outputDir.create(recursive: true);
      }

      if (await outputMediaDir.exists()) {
        await outputMediaDir.delete(recursive: true);
      }
      await outputMediaDir.create(recursive: true);

      int extractedCount = 0;
      for (final entry in mediaMap.entries) {
        final sourceFile = File(path.join(tempDir.path, entry.key));
        if (await sourceFile.exists()) {
          final destFile = File(path.join(outputMediaDir.path, entry.value));
          await sourceFile.copy(destFile.path);
          extractedCount++;
        }
      }

      print('Extracted $extractedCount audio files');

      final dbPath = File(path.join(tempDir.path, 'collection.anki21')).existsSync()
          ? path.join(tempDir.path, 'collection.anki21')
          : path.join(tempDir.path, 'collection.anki2');

      final db = sqlite3.open(dbPath);

      try {
        final result = db.select('SELECT flds FROM notes');

        int maxFields = 0;
        for (final row in result) {
          final fields = (row['flds'] as String).split('\x1f');
          if (fields.length > maxFields) {
            maxFields = fields.length;
          }
        }

        final List<String> fieldNames = [];
        final modelsResult = db.select('SELECT models FROM col');
        if (modelsResult.isNotEmpty) {
          try {
            final modelsJson = jsonDecode(modelsResult.first['models'] as String) as Map<String, dynamic>;
            final model = modelsJson.values.first as Map<String, dynamic>;
            final flds = model['flds'] as List<dynamic>;
            for (final field in flds) {
              final fieldMap = field as Map<String, dynamic>;
              fieldNames.add(fieldMap['name'] as String);
            }
          } catch (e) {
            print('Error parsing models: $e');
          }
        }

        final columns = <String>[];
        for (int i = 0; i < maxFields; i++) {
          String fieldName;
          if (i < fieldNames.length && fieldNames[i].isNotEmpty) {
            fieldName = fieldNames[i];
          } else {
            fieldName = (i + 1).toString();
          }

          columns.add(fieldName);
          columns.add('${fieldName}_Audio');
        }
        columns.add('All_Audio_Files');

        final csvFile = File(csvPath);
        final csvBuffer = StringBuffer();

        csvBuffer.writeln(columns.map((c) => '"${c.replaceAll('"', '""')}"').join(','));

        final previewRows = <Map<String, String>>[];

        for (final row in result) {
          final fields = (row['flds'] as String).split('\x1f');
          final csvRow = <String>[];
          final allAudio = <String>[];

          while (fields.length < maxFields) {
            fields.add('');
          }

          for (int i = 0; i < maxFields; i++) {
            final soundPattern = RegExp(r'\[sound:([^\]]+)\]');
            final audioMatches = soundPattern.allMatches(fields[i]);
            final fieldAudioFiles = <String>[];

            for (final match in audioMatches) {
              final audioRef = match.group(1)!;
              final actualFilename = mediaMap[audioRef] ?? audioRef;
              fieldAudioFiles.add(actualFilename);
              allAudio.add(actualFilename);
            }

            String cleaned = _cleanField(fields[i], mediaMap);

            final textEscaped = cleaned.replaceAll('"', '""');
            csvRow.add('"$textEscaped"');

            final audioEscaped = fieldAudioFiles.join('; ').replaceAll('"', '""');
            csvRow.add('"$audioEscaped"');
          }

          final allAudioEscaped = allAudio.join('; ').replaceAll('"', '""');
          csvRow.add('"$allAudioEscaped"');

          csvBuffer.writeln(csvRow.join(','));

          if (previewRows.length < 15) {
            final rowData = <String, String>{};
            for (int i = 0; i < maxFields; i++) {
              final soundPattern = RegExp(r'\[sound:([^\]]+)\]');
              final audioMatches = soundPattern.allMatches(fields[i]);
              final fieldAudioFiles = <String>[];

              for (final match in audioMatches) {
                final audioRef = match.group(1)!;
                final actualFilename = mediaMap[audioRef] ?? audioRef;
                fieldAudioFiles.add(actualFilename);
              }

              String cleaned = _cleanField(fields[i], mediaMap);

              rowData[columns[i * 2]] = cleaned;
              rowData[columns[i * 2 + 1]] = fieldAudioFiles.join('; ');
            }

            rowData['All_Audio_Files'] = allAudio.join('; ');
            previewRows.add(rowData);
          }

        }

        await csvFile.writeAsString(csvBuffer.toString());
        print('CSV saved to: $csvPath');

        final returnValue = {
          'columns': columns,
          'preview': previewRows,
          'totalNotes': result.length,
          'mediaDir': outputMediaDir.path,
          'mediaMap': mediaMap,
          'tempDir': tempDir.path,
          'outputDir': outputDir.path,
          'csvPath': csvPath,
          'extractedCount': extractedCount,
        };

        return returnValue;

      } finally {
        db.close();
      }
    } catch (e) {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
      rethrow;
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }

  String _cleanField(String field, Map<String, String> mediaMap) {
    final soundPattern = RegExp(r'\[sound:([^\]]+)\]');
    final audioMatches = soundPattern.allMatches(field);
    final audioFiles = <String>[];

    for (final match in audioMatches) {
      final audioRef = match.group(1)!;
      if (mediaMap.containsKey(audioRef)) {
        audioFiles.add(mediaMap[audioRef]!);
      } else {
        audioFiles.add(audioRef);
      }
    }

    var cleaned = field.replaceAll(soundPattern, '');

    final document = html_parser.parse(cleaned);
    cleaned = document.body?.text ?? cleaned;

    cleaned = cleaned
        .replaceAll(RegExp(r'\{\{c\d+::'), '[')
        .replaceAll(RegExp(r'\{\{'), '[')
        .replaceAll(RegExp(r'/V\d+\}\}'), ']')
        .replaceAll(RegExp(r'V\d+\}\}'), ']')
        .replaceAll(RegExp(r'\}\}'), ']')
        .replaceAll('::', '  ')
        .replaceAll(RegExp(r'\[ +'), '[')
        .replaceAll(RegExp(r' +\]'), ']');

    cleaned = cleaned.trim();

    if (audioFiles.isNotEmpty && cleaned.isEmpty) {
      cleaned = audioFiles.join('; ');
    }

    return cleaned;
  }

  Future<void> _stitchVttFiles({
    required String encodedDir,
    required String outputPath,
    required List<String> opusFiles,
  }) async {
    final vttBuffer = StringBuffer();
    vttBuffer.writeln('WEBVTT');
    vttBuffer.writeln();

    double cumulativeTime = 0.0;

    for (final opusFile in opusFiles) {
      final basename = path.basenameWithoutExtension(opusFile);
      final vttFile = File(path.join(encodedDir, '$basename.vtt'));

      if (!await vttFile.exists()) {
        print('Warning: VTT file not found: ${vttFile.path}');
        continue;
      }

      final vttContent = await vttFile.readAsString();
      final lines = vttContent.split('\n');

      bool inCueBlock = false;
      for (int i = 0; i < lines.length; i++) {
        final line = lines[i].trim();

        if (line.isEmpty) {
          if (inCueBlock) {
            vttBuffer.writeln();
            inCueBlock = false;
          }
          continue;
        }

        if (line == 'WEBVTT') continue;

        if (line.contains(' --> ')) {
          final parts = line.split(' --> ');
          final startTime = _parseTimestamp(parts[0]);
          final endTime = _parseTimestamp(parts[1]);

          final newStart = _formatTimestamp(Duration(
            milliseconds: (cumulativeTime * 1000 + startTime.inMilliseconds).round(),
          ));
          final newEnd = _formatTimestamp(Duration(
            milliseconds: (cumulativeTime * 1000 + endTime.inMilliseconds).round(),
          ));

          vttBuffer.writeln('$newStart --> $newEnd');
          inCueBlock = true;
        } else if (inCueBlock) {
          vttBuffer.writeln(line);
        }
      }

      final duration = await _ffmpeg.getAudioDuration(opusFile);
      cumulativeTime += duration.inMilliseconds / 1000.0;
    }

    await File(outputPath).writeAsString(vttBuffer.toString());
    print('VTT file created: $outputPath');
  }

  Duration _parseTimestamp(String timestamp) {
    final parts = timestamp.split(':');
    final hours = int.parse(parts[0]);
    final minutes = int.parse(parts[1]);
    final secondsParts = parts[2].split('.');
    final seconds = int.parse(secondsParts[0]);
    final milliseconds = int.parse(secondsParts[1]);

    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: milliseconds,
    );
  }

  Future<void> createAudiobook({
      int? suraColumn,
      int? ayaColumn,
      required String apkgPath,
      required String outputDir,
      required String csvPath,
      required String mediaDir,
      required int frontColumn,
      required int backColumn,
      required int audioColumn,
      required int audioRepetitions,
      required bool sampleMode,
      required String author,
      required String title,
      required int bitrate,
      required bool useFilenameAsChapterName,
      required Function(String status, double progress) onProgress,
      bool matchByRange = false,
      bool moveToParent = false,
    }) async {
      _ffmpeg.resetTimings();
      onProgress('Reading CSV file...', 0.0);

      final resolvedMediaDir = _findMediaDir(csvPath, matchByRange: matchByRange);

      final csvFile = File(csvPath);

      final csvBytes = await csvFile.readAsBytes();
      String csvContent;
      try {
        csvContent = utf8.decode(csvBytes);
      } catch (_) {
        csvContent = latin1.decode(csvBytes);
      }

      final csvData = Csv().decode(csvContent);

      final columns = csvData[0].map((e) => e.toString()).toList();
      print('Reading from columns: Front=${columns[frontColumn]}, Back=${columns[backColumn]}, Audio=${columns[audioColumn]}');

      final chapters = <Map<String, dynamic>>[];
      final missingAudio = <String>[];
      final maxNotes = sampleMode ? 50 : csvData.length - 1;

      onProgress('Processing notes...', 0.1);

      for (int i = 1; i < csvData.length && chapters.length < maxNotes; i++) {
        final row = csvData[i];

        if (frontColumn >= row.length || backColumn >= row.length || audioColumn >= row.length) {
          print('Warning: Row $i has insufficient columns');
          continue;
        }

        final front = row[frontColumn].toString().trim();
        final back = row[backColumn].toString().trim();
        final audioList = row[audioColumn].toString().trim();

        final sura = (suraColumn != null && suraColumn < row.length) ? row[suraColumn].toString().trim() : null;
        final aya = (ayaColumn != null && ayaColumn < row.length) ? row[ayaColumn].toString().trim() : null;

        if (audioList.isEmpty) {
          print('Warning: Row $i has no audio in column ${columns[audioColumn]}');
          continue;
        }

        final audioFiles = audioList.split(';').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

        for (final audioFile in audioFiles) {
          final audioPath = _resolveAudioPath(resolvedMediaDir, audioFile);

          if (!await File(audioPath).exists()) {
            print('Warning: Audio file not found: $audioPath');
            missingAudio.add(path.basename(audioPath));
            continue;
          }
          final resolvedAudioFile = path.basename(audioPath);
          chapters.add({
            'front': front.isEmpty ? back : front,
            'back': back.isEmpty ? front : back,
            'audioFile': resolvedAudioFile,
            'sura': sura,
            'aya': aya,
          });

          if (chapters.length >= maxNotes) break;
        }

        if (chapters.length >= maxNotes) break;
      }

      if (chapters.isEmpty) {
        throw Exception('No valid chapters found.\nFront: ${columns[frontColumn]}\nBack: ${columns[backColumn]}\nAudio: ${columns[audioColumn]}');
      }

      // Quran verse by verse: every verse audio must exist, except 001001
      // which is handled below by copying the bundled file.
      if (suraColumn != null && ayaColumn != null) {
        final isFirstAyah = RegExp(r'^001_?001$');
        // Ayah 000 (bismillah) files are optional, never part of this check.
        final isAyahZero = RegExp(r'^\d{3}_?000$');
        final missingVerses = missingAudio
            .where((f) {
              final n = path.basenameWithoutExtension(f);
              return !isFirstAyah.hasMatch(n) && !isAyahZero.hasMatch(n);
            })
            .toSet()
            .toList()
          ..sort();
        if (missingVerses.isNotEmpty) {
          throw MissingVersesException(
            missingVerses,
            'Quran Verse by Verse not created. ${missingVerses.length} verse audio '
            'file(s) missing in $resolvedMediaDir: ${missingVerses.join(', ')}',
          );
        }
      }

      if (RegExp(r'001-006').hasMatch(path.basename(csvPath))) {
        final hasFirstAyah = chapters.any((c) => RegExp(r'^001_?001$')
            .hasMatch(path.basenameWithoutExtension(c['audioFile'] as String)));
        if (!hasFirstAyah) {
          final dest = File(path.join(resolvedMediaDir, '001001.mp3'));

          if (await dest.exists()) {
            // The file is there, so the CSV is the problem. Copying won't help.
            throw Exception(
              '001001.mp3 exists in $resolvedMediaDir, but the CSV has no usable '
              'row for Sura 1, Aya 1 (row missing or audio cell empty).',
            );
          }

          final data = await rootBundle.load('assets/quranversebyverse/001001.mp3');
          await Directory(resolvedMediaDir).create(recursive: true);
          await dest.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );

          throw FirstAyahCopiedException(
            '001001.mp3 was missing, so the bundled copy was added to '
            '$resolvedMediaDir. Click Create Audiobook again, or replace it '
            'with your own 001001 first.',
          );
        }
      }

      print('Found ${chapters.length} chapters to create');
      onProgress('Processing ${chapters.length} chapters...', 0.2);

      final totalChapters = chapters.length;
      int numAudiobooks = 1;
      int chaptersPerBook = totalChapters;

      if (totalChapters > 999) {
        numAudiobooks = ((totalChapters + 998) / 999).floor();
        chaptersPerBook = ((totalChapters + numAudiobooks - 1) / numAudiobooks).floor();
        onProgress(
          'Creating $numAudiobooks audiobooks (about $chaptersPerBook chapters each)',
          0.2,
        );
      } else {
        onProgress('Creating 1 audiobook', 0.2);
      }

      final now = DateTime.now();
      final timestamp = '${now.year}_${now.month.toString().padLeft(2, '0')}_${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}_${now.minute.toString().padLeft(2, '0')}_${now.second.toString().padLeft(2, '0')}';
      final vttDir = Directory(path.join(outputDir, timestamp, 'vtt'));
      await vttDir.create(recursive: true);

      final maxConcurrent = (Platform.numberOfProcessors * 0.75).round().clamp(1, 8);
      final semaphore = _Semaphore(maxConcurrent);
      int completedRepeat = 0;
      final repeatFutures = <Future>[];

      final encodedDir = Directory(path.join(vttDir.path, 'output', 'chapters', 'encodedchapters'));
      await encodedDir.create(recursive: true);

      // One repetition means nothing to repeat: encode the source straight to
      // the target bitrate (one lossy generation, one ffmpeg run per verse).
      final singlePass = audioRepetitions == 1;
      final singleConfig = EncodingConfig(
        bitrate: bitrate,
        author: '',
        title: '',
        year: '',
      );

      final repeatSw = Stopwatch()..start();
      for (int i = 0; i < chapters.length; i++) {
        final chapter = chapters[i];
        final paddedNum = (i + 1).toString().padLeft(4, '0');
        final audioFile = chapter['audioFile'] as String;
        final audioPath = _resolveAudioPath(resolvedMediaDir, audioFile);

        final future = semaphore.acquire().then((_) async {
          try {
            if (singlePass) {
              final finalOpusPath = path.join(encodedDir.path, '$paddedNum.opus');

              await _ffmpeg.encodeChapter(
                inputPath: audioPath,
                outputPath: finalOpusPath,
                config: singleConfig,
                onProgress: (_) {},
              );

              // Duration comes from the FINAL file, so cue times match the
              // stitched audiobook exactly.
              final duration = await _ffmpeg.getAudioDuration(finalOpusPath);

              await _createVttFile(
                vttPath: path.join(encodedDir.path, '$paddedNum.vtt'),
                front: chapter['front']!,
                back: chapter['back']!,
                duration: duration,
                repetitions: 1,
                sura: chapter['sura'] as String?,
                aya: chapter['aya'] as String?,
              );

              await File(path.join(encodedDir.path, '$paddedNum.back'))
                  .writeAsString(chapter['back']!);

              completedRepeat++;
              onProgress(
                'Encoding to $bitrate kbps vbr opus $completedRepeat/${chapters.length}',
                0.2 + (completedRepeat / chapters.length) * 0.65,
              );
            } else {
              final chapterOutputPath = path.join(vttDir.path, '$paddedNum.opus');

              await _ffmpeg.repeatAudio(
                inputPath: audioPath,
                outputPath: chapterOutputPath,
                times: audioRepetitions,
                bitrate: 192,
                onProgress: (_) {},
              );

              final duration = await _ffmpeg.getAudioDuration(chapterOutputPath);

              await _createVttFile(
                vttPath: path.join(vttDir.path, '$paddedNum.vtt'),
                front: chapter['front']!,
                back: chapter['back']!,
                duration: duration,
                repetitions: audioRepetitions,
                sura: chapter['sura'] as String?,
                aya: chapter['aya'] as String?,
              );

              await File(path.join(vttDir.path, '$paddedNum.back'))
                  .writeAsString(chapter['back']!);

              completedRepeat++;
              onProgress(
                'Repeating (${audioRepetitions}x) audio chapter $completedRepeat/${chapters.length} by encoding to 192 kbps vbr opus',
                0.2 + (completedRepeat / chapters.length) * 0.5,
              );
            }
          } finally {
            semaphore.release();
          }
        });

        repeatFutures.add(future);
      }

      await Future.wait(repeatFutures);
      // print('STAGE ${singlePass ? "single-pass encode" : "repeat/stage"} wall-clock: '
      //     '${(repeatSw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s '
      //     '(maxConcurrent=$maxConcurrent, chapters=${chapters.length})');

      if (!singlePass) {
        onProgress('Encoding chapters to opus...', 0.7);

        final opusChapterFiles = vttDir
            .listSync()
            .where((e) => e is File && e.path.endsWith('.opus'))
            .cast<File>()
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

        await _encodeToOpusParallel(
          mp3Files: opusChapterFiles,
          outputDir: encodedDir,
          bitrate: bitrate,
          onProgress: (current, total) {
            onProgress('Encoding to $bitrate kbps vbr opus $current/$total', 0.7 + (current / total) * 0.15);
          },
        );
      }

      for (final file in vttDir.listSync()) {
        if (file is File && (file.path.endsWith('.vtt') || file.path.endsWith('.back'))) {
          final basename = path.basename(file.path);
          await file.copy(path.join(encodedDir.path, basename));
        }
      }

      final opusFiles = encodedDir
          .listSync()
          .where((e) => e is File && e.path.endsWith('.opus'))
          .cast<File>()
          .map((f) => f.path)
          .toList()
        ..sort();

      if (opusFiles.isEmpty) {
        throw Exception('No opus files found after encoding');
      }

      for (int audiobookNum = 1; audiobookNum <= numAudiobooks; audiobookNum++) {
        final startChapter = (audiobookNum - 1) * chaptersPerBook;
        var endChapter = startChapter + chaptersPerBook - 1;
        if (endChapter >= totalChapters) {
          endChapter = totalChapters - 1;
        }

        final currentTitle = numAudiobooks > 1
            ? '${title}_$audiobookNum'
            : title;

        final audiobookOpusFiles = opusFiles.sublist(startChapter, endChapter + 1);

        final progressBase = 0.85 + ((audiobookNum - 1) / numAudiobooks) * 0.1;
        final progressRange = 0.1 / numAudiobooks;

        onProgress(
          numAudiobooks > 1
              ? 'Creating audiobook $audiobookNum/$numAudiobooks: vtt subtitles...'
              : 'Creating VTT subtitle file...',
          progressBase,
        );

        final stitchedVttPath = path.join(outputDir, timestamp, '$author - $currentTitle.vtt');
        await _stitchVttFiles(
          encodedDir: encodedDir.path,
          outputPath: stitchedVttPath,
          opusFiles: audiobookOpusFiles,
        );

        onProgress(
          numAudiobooks > 1
              ? 'Creating audiobook $audiobookNum/$numAudiobooks: ${audiobookOpusFiles.length} chapters...'
              : 'Creating final opus chaptered audiobook...',
          progressBase + progressRange * 0.5,
        );

        final finalAudiobookPath = path.join(outputDir, timestamp, '$author - $currentTitle.opus');
        await _createFinalAudiobook(
          encodedDir: encodedDir.path,
          author: author,
          title: currentTitle,
          bitrate: bitrate,
          outputPath: finalAudiobookPath,
          opusFiles: audiobookOpusFiles,
          chapters: chapters,
          startChapterIndex: startChapter,
          audioRepetitions: audioRepetitions,
          useFilenameAsChapterName: useFilenameAsChapterName,
        );

        if (moveToParent) {
          for (final src in [stitchedVttPath, finalAudiobookPath]) {
            final dest = path.join(outputDir, path.basename(src));
            final destFile = File(dest);
            if (await destFile.exists()) await destFile.delete();
            await File(src).rename(dest);
          }
          print('Moved $author - $currentTitle .opus/.vtt to $outputDir');
        }
      }

      onProgress('Cleaning up temporary files...', 0.98);
      await _deleteDirectoryWithRetry(vttDir);

      if (moveToParent) {
        final runDir = Directory(path.join(outputDir, timestamp));
        if (await runDir.exists()) {
          final hasOutputs = runDir.listSync(recursive: true).whereType<File>().any((f) {
            final l = f.path.toLowerCase();
            return l.endsWith('.opus') || l.endsWith('.vtt');
          });
          if (!hasOutputs) {
            await _deleteDirectoryWithRetry(runDir);
          }
        }
      }

      await Future.delayed(const Duration(milliseconds: 100));
      onProgress('Complete!', 1.0);
    }

    /// Scans [csvPath]'s audio column and returns the basenames of audio files
    /// that don't exist in the media dir. Mirrors the missing-audio detection in
    /// [createAudiobook] so the preflight check matches the real run.
    Future<List<String>> missingAudio({
      required String csvPath,
      required int audioColumn,
      bool matchByRange = false,
    }) async {
      final resolvedMediaDir = _findMediaDir(csvPath, matchByRange: matchByRange);

      final csvFile = File(csvPath);
      final csvBytes = await csvFile.readAsBytes();
      String csvContent;
      try {
        csvContent = utf8.decode(csvBytes);
      } catch (_) {
        csvContent = latin1.decode(csvBytes);
      }

      final csvData = Csv().decode(csvContent);
      if (csvData.isEmpty) return [];

      final missing = <String>[];
      for (int i = 1; i < csvData.length; i++) {
        final row = csvData[i];
        if (audioColumn >= row.length) continue;

        final audioList = row[audioColumn].toString().trim();
        if (audioList.isEmpty) continue;

        final audioFiles = audioList
            .split(';')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty);

        for (final audioFile in audioFiles) {
          final audioPath = _resolveAudioPath(resolvedMediaDir, audioFile);
          if (!await File(audioPath).exists()) {
            missing.add(path.basename(audioPath));
          }
        }
      }

      // Not reported as missing: optional Bismillah (000) files, and 001001,
      // which createAudiobook() replaces with the bundled copy.
      final isFirstAyah = RegExp(r'^001_?001$');
      final isAyahZero = RegExp(r'^\d{3}_?000$');

      final filtered = missing.where((f) {
        final n = path.basenameWithoutExtension(f);
        return !isFirstAyah.hasMatch(n) && !isAyahZero.hasMatch(n);
      }).toSet().toList()..sort();

      return filtered;
    }

    Future<void> _deleteDirectoryWithRetry(
      Directory dir, {
      int maxAttempts = 5,
      Duration initialDelay = const Duration(milliseconds: 500),
    }) async {
      var delay = initialDelay;

      for (int attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
            print('Deleted temporary vtt directory: ${dir.path}');
          }
          return;
        } catch (e) {
          if (attempt == maxAttempts) {
            print('Warning: Could not delete vtt directory after $maxAttempts attempts: $e');
            return;
          }
          print('Delete attempt $attempt failed, retrying in ${delay.inMilliseconds}ms: $e');
          await Future.delayed(delay);
          delay *= 2;
        }
      }
    }

    String _findMediaDir(String csvPath, {bool matchByRange = false}) {
        final dir = path.dirname(csvPath);
        final baseName = path.basenameWithoutExtension(csvPath);

        final exactMedia = path.join(dir, '${baseName}_media');
        if (Directory(exactMedia).existsSync()) return exactMedia;

        final stripped = baseName.replaceAll(RegExp(r'[\d\-]+$'), '');
        if (stripped.isNotEmpty) {
          final strippedMedia = path.join(dir, '${stripped}_media');
          if (Directory(strippedMedia).existsSync()) return strippedMedia;
        }

        if (matchByRange) {
          final rangeMatch = RegExp(r'(\d{3}-\d{3})').firstMatch(baseName);
          if (rangeMatch != null) {
            final range = rangeMatch.group(1)!;
            try {
              final entries = Directory(dir).listSync();
              for (final entry in entries) {
                if (entry is Directory) {
                  final dirName = path.basename(entry.path);
                  if (dirName.contains(range) && dirName.endsWith('_chapters')) {
                    return entry.path;
                  }
                }
              }
            } catch (e) {
              print('Warning: Could not scan directory for range match: $e');
            }
          }
        }

        return exactMedia;
      }

      String _resolveAudioPath(String mediaDir, String audioFile) {
        final directPath = path.join(mediaDir, audioFile);
        if (File(directPath).existsSync()) return directPath;

        final noExt = path.join(mediaDir, path.basenameWithoutExtension(audioFile));
        for (final ext in ['.opus', '.mp3', '.m4a', '.m4b', '.ogg', '.mkv', '.wav', '.flac']) {
          final candidate = '$noExt$ext';
          if (File(candidate).existsSync()) return candidate;
        }

        return directPath;
      }

  Future<void> _repeatAudio(String inputPath, String outputPath, int times) async {
      await _ffmpeg.ensureBinaries();

      final process = await Process.start(_ffmpeg.ffmpegPath!, [
        '-y',
        '-stream_loop', '${times - 1}',
        '-i', inputPath,
        '-c:a', 'libopus',
        '-b:a', '32k',
        outputPath,
      ]);

      final stderrBytes = <int>[];
      await for (final chunk in process.stderr) {
        stderrBytes.addAll(chunk);
      }
      await process.stdout.drain();
      final exitCode = await process.exitCode;

      if (exitCode != 0) {
        String error;
        try {
          error = utf8.decode(stderrBytes);
        } catch (_) {
          error = latin1.decode(stderrBytes);
        }
        throw Exception('Failed to repeat $inputPath: $error');
      }
    }

    Future<void> _encodeToOpusParallel({
        required List<File> mp3Files,
        required Directory outputDir,
        required int bitrate,
        required Function(int current, int total) onProgress,
      }) async {
        await _ffmpeg.ensureBinaries();

        final maxConcurrent = (Platform.numberOfProcessors * 0.75).round().clamp(1, 8);

        int completed = 0;
        final futures = <Future>[];
        final semaphore = _Semaphore(maxConcurrent);

        final config = EncodingConfig(
          bitrate: bitrate,
          author: '',
          title: '',
          year: '',
        );

        final encodeSw = Stopwatch()..start();
        for (final file in mp3Files) {
          final future = semaphore.acquire().then((_) async {
            try {
              final basename = path.basenameWithoutExtension(file.path);
              final outputPath = path.join(outputDir.path, '$basename.opus');

              await _ffmpeg.encodeChapter(
                inputPath: file.path,
                outputPath: outputPath,
                config: config,
                onProgress: (_) {},
              );


              completed++;
              onProgress(completed, mp3Files.length);
            } finally {
              semaphore.release();
            }
          });

          futures.add(future);
        }

        await Future.wait(futures);
        // print('STAGE encode wall-clock: ${(encodeSw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s');
      }

      Future<void> _createVttFile({
        required String vttPath,
        required String front,
        required String back,
        required Duration duration,
        required int repetitions,
        String? sura,
        String? aya,
      }) async {
        final String prefix = (sura != null && aya != null) ? '$sura,$aya ' : '';

        final buffer = StringBuffer();
        buffer.writeln('WEBVTT');
        buffer.writeln();

        if (repetitions == 1) {
          buffer.writeln('00:00:00.000 --> ${_formatTimestamp(duration)}');
          buffer.writeln('$prefix$front');
        } else {
          final frontRepetitions = _getFrontRepetitions(repetitions);
          final frontDurationMs = (duration.inMilliseconds * frontRepetitions / repetitions).round();
          final frontDuration = Duration(milliseconds: frontDurationMs);

          buffer.writeln('00:00:00.000 --> ${_formatTimestamp(frontDuration)}');
          buffer.writeln('$prefix$front');
          buffer.writeln();
          buffer.writeln('${_formatTimestamp(frontDuration)} --> ${_formatTimestamp(duration)}');
          buffer.writeln('$prefix$back');
        }

        await File(vttPath).writeAsString(buffer.toString());
      }

  int _getFrontRepetitions(int total) {
    switch (total) {
      case 1: return 0;
      case 2: return 1;
      case 3: return 2;
      case 4: return 2;
      case 5: return 3;
      case 6: return 3;
      default: return 0;
    }
  }

  String _formatTimestamp(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    final ms = d.inMilliseconds.remainder(1000);

    return '${hours.toString().padLeft(2, '0')}:'
           '${minutes.toString().padLeft(2, '0')}:'
           '${seconds.toString().padLeft(2, '0')}.'
           '${ms.toString().padLeft(3, '0')}';
  }

  Future<void> _createFinalAudiobook({
    required String encodedDir,
    required String author,
    required String title,
    required int bitrate,
    required String outputPath,
    required List<String> opusFiles,
    required List<Map<String, dynamic>> chapters,
    required int startChapterIndex,
    required int audioRepetitions,
    required bool useFilenameAsChapterName,
  }) async {
    if (opusFiles.isEmpty) {
      throw Exception('No opus files found');
    }

    await _ffmpeg.concatenateWithChapters(
      opusFiles: opusFiles,
      outputPath: outputPath,
      config: EncodingConfig(
        bitrate: bitrate,
        author: author,
        title: title,
        year: DateTime.now().year.toString(),
      ),
      chapters: chapters,
      startChapterIndex: startChapterIndex,
      audioRepetitions: audioRepetitions,
      useFilenameAsChapterName: useFilenameAsChapterName,
      onProgress: (message) {
        print(message);
      },
    );
  }
}

class _Semaphore {
  final int maxCount;
  int _currentCount = 0;
  final List<Completer<void>> _queue = [];

  _Semaphore(this.maxCount);

  Future<void> acquire() async {
    if (_currentCount < maxCount) {
      _currentCount++;
      return;
    }

    final completer = Completer<void>();
    _queue.add(completer);
    return completer.future;
  }

  void release() {
    _currentCount--;
    if (_queue.isNotEmpty) {
      final completer = _queue.removeAt(0);
      _currentCount++;
      completer.complete();
    }
  }
}
