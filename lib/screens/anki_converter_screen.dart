import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/gestures.dart';
import 'package:path/path.dart' as path;
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:media_kit/media_kit.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:async';
import '../services/anki_service.dart';
import '../services/quran_tokenizers.dart';
import '../services/quran_pipeline_service.dart';
import '../quran/quran_index.dart' show isQuranVerseByVersePath;

class AnkiConverterScreen extends StatefulWidget {
  /// Path of the Quran verse by verse audiobook currently loaded in the player
  /// (any of its 7 range files). Used by "Split Current".
  final String? currentAudiobookPath;

  const AnkiConverterScreen({super.key, this.currentAudiobookPath});

  @override
  State<AnkiConverterScreen> createState() => _AnkiConverterScreenState();
}

class _AnkiConverterScreenState extends State<AnkiConverterScreen>
  with WidgetsBindingObserver {

  double _savedScrollOffset = 0;

  static const int MAX_PREVIEW_ROWS = 200;
  static const int MAX_PREVIEW_COLS = 120;
  final AnkiService _ankiService = AnkiService();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _titleController = TextEditingController();

  bool _isProcessing = false;
  String _processingStatus = '';
  double _processingProgress = 0.0;
  bool _quranShowLog = false;
  String? _apkgFilePath;
  String? _outputDirectory;
  DateTime? _processingStartTime;
  String? _lastProcessingTime;
  DateTime? _quranStartTime;
  String _quranElapsed = '';
  Timer? _quranElapsedTimer;
  int _extractedAudioCount = 0;
  int _totalNotes = 0;

  int _audioRepetitions = 4;
  bool _sampleMode = true;
  String _author = '';
  String _title = '';
  int _bitrate = 12;
  bool _quranPreset = false;
  final TextEditingController _authorController = TextEditingController();
  static const String _quranTitleSuffix = ' (Reciter) Verse by Verse';

  List<String> _availableColumns = [];
  int? _frontColumn;
  int? _backColumn;
  int? _audioColumn;

  int? _lastFrontColumn;
  int? _lastBackColumn;
  int? _lastAudioColumn;
  int? _lastSuraColumn;
  int? _lastAyaColumn;
  List<int>? _lastQuranColumns; // front, back, audio, sura, aya

  bool _matchByRange = false;
  bool _showCsvPreview = false;
  List<List<String>> _fullCsvData = [];
  final ScrollController _csvScrollController = ScrollController();

  List<Map<String, String>> _previewRows = [];
  String? _csvPath;

  bool _csvOnlyMode = false;
  bool _useFilenameAsChapterName = false;
  static String? _lastCsvDirectory;
  static String? _lastQuranRoot;
  String? _lastOutputFilename;
  String? _lastRange001Csv;

  // Auto-create the remaining Quran ranges after the first one.
  bool _autoChain = true;
  bool _chainRunning = false;
  Duration _chainEncoding = Duration.zero;
  Duration _chainCooldown = Duration.zero;
  String? _chainSummary;
  bool _chainStopRequested = false;
  bool _chainSkipWait = false;
  int _chainSecondsLeft = 0;
  String? _chainNextRange;
  final TextEditingController _chainPauseController =
      TextEditingController(text: '90');
  static final RegExp _rangeRe = RegExp(r'\d{3}-\d{3}');

  bool _useSuraAyah = false;
  int? _suraColumn;
  int? _ayaColumn;

  late final QuranTokenizers _tokenizers;
  late final QuranPipelineService _quranService;
  bool _quranBusy = false;
  bool _forceSplitVtt = false;
  String? _quranRoot;
  List<String> _quranLanguageDirs = [];
  String _quranStatus = '';
  double _quranProgress = 0.0;
  final List<String> _quranLog = [];
  bool _quranLogPaused = false;
  List<String> _quranLogFrozen = [];
  Timer? _logTimer;
  Player? _beepPlayer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tokenizers = QuranTokenizers(log: _quranLogAdd);
    _quranService = QuranPipelineService(tokenizers: _tokenizers, log: _quranLogAdd);
    _loadSavedRoot();
    _loadLastQuranColumns();
    _loadLastRange001Csv();
    _loadCooldown();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _csvScrollController.dispose();
    _titleController.dispose();
    _authorController.dispose();
    _chainPauseController.dispose();
    _tokenizers.dispose();
    _logTimer?.cancel();
    _quranElapsedTimer?.cancel();
    _beepPlayer?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      // Leaving: remember where we were and drop focus, so focus restoration
      // can't scroll a text field at the top into view when we return.
      if (_scrollController.hasClients) {
        _savedScrollOffset = _scrollController.offset;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(
        (_chainRunning || _isProcessing) ? max : _savedScrollOffset.clamp(0.0, max),
      );
    });
  }

  Future<void> _selectCsvFile() async {
    final startDir = (_quranRoot != null && await Directory(_quranRoot!).exists())
        ? _quranRoot
        : (_lastCsvDirectory != null && await Directory(_lastCsvDirectory!).exists()
            ? _lastCsvDirectory
            : null);

    final r = _lastNextRanges();
    final dialogTitle = r == null
        ? 'Select CSV File'
        : 'last ${r.$1}   Select CSV File${r.$2 != null ? '   next ${r.$2}' : ''}';

    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      type: FileType.custom,
      allowedExtensions: ['csv'],
      initialDirectory: startDir,
    );

    if (file != null) await _loadCsv(file.path!);
  }

  /// Loads [filePath] as the current CSV (used by the picker and by the Quran
  /// auto-chain). Returns true on success.
  Future<bool> _loadCsv(String filePath) async {
      _lastCsvDirectory = path.dirname(filePath);

      setState(() {
        _csvPath = filePath;
        _apkgFilePath = null;
        _csvOnlyMode = true;
        _outputDirectory = path.dirname(filePath);
        _processingStatus = 'Reading CSV file...';
        _availableColumns = [];
        _previewRows = [];
        _frontColumn = null;
        _backColumn = null;
        _audioColumn = null;
        _suraColumn = null;
        _ayaColumn = null;
        _extractedAudioCount = 0;
        _totalNotes = 0;

        final filename = path.basenameWithoutExtension(filePath);
        final newMatch = RegExp(r'\d+[-–]\d+').firstMatch(filename);
        if (newMatch != null) {
          final newRange = newMatch.group(0)!;
          if (RegExp(r'\d+[-–]\d+').hasMatch(_title)) {
            _title = _title.replaceFirst(RegExp(r'\d+[-–]\d+'), newRange);
          } else {
            _title = '$_title $newRange'.trim();
          }
          _titleController.text = _title;
        }
      });

      try {
        final file = File(filePath);
        final csvContent = await file.readAsString();
        final csvData = Csv().decode(csvContent);

        if (csvData.isEmpty) throw Exception('CSV file is empty');

        final columns = csvData[0].map((e) => e.toString()).toList();
        final previewRows = <Map<String, String>>[];

        for (int i = 1; i < csvData.length && previewRows.length < 15; i++) {
          final row = csvData[i];
          final rowData = <String, String>{};
          for (int k = 0; k < columns.length; k++) {
            rowData[columns[k]] = k < row.length ? row[k].toString() : '';
          }
          if (rowData.isNotEmpty) previewRows.add(rowData);
        }

        setState(() {
          _availableColumns = columns;
          _previewRows = previewRows;
          _totalNotes = csvData.length - 1;
          _processingStatus = 'Ready to configure columns';
          _autoApplyQuranColumns(columns);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Loaded CSV: ${csvData.length - 1} rows, ${columns.length} columns'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 4),
            ),
          );
        }
        if (path.basename(filePath).contains('001-006')) {
          _lastRange001Csv = filePath;
          SharedPreferences.getInstance()
              .then((p) => p.setString('lastRange001Csv', filePath));
        }
        return true;
      } catch (e) {
        setState(() {
          _csvPath = null;
          _csvOnlyMode = false;
          _processingStatus = 'Error: $e';
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to read CSV: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return false;
      }
  }

  /// (last, next) ranges from the last finished audiobook, e.g. ('001-006', '007-015').
  /// next is null after the final range. Returns null if there's nothing to show.
  (String, String?)? _lastNextRanges() {
    final m = RegExp(r'\d{3}-\d{3}').firstMatch(_lastOutputFilename ?? '');
    if (m == null) return null;
    final last = m.group(0)!;
    final i = QuranPipelineService.ranges.indexOf(last);
    if (i < 0) return null;
    final next = i + 1 < QuranPipelineService.ranges.length
        ? QuranPipelineService.ranges[i + 1]
        : null;
    return (last, next);
  }

  Future<void> _loadCooldown() async {
    final prefs = await SharedPreferences.getInstance();
    final secs = prefs.getInt('quranCooldownSeconds');
    if (secs != null && mounted) _chainPauseController.text = '$secs';
  }

  /// Saves the cool-down as it is typed. An empty field keeps the last value.
  Future<void> _saveCooldown(String value) async {
    final secs = int.tryParse(value.trim());
    if (secs == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('quranCooldownSeconds', secs.clamp(0, 3600));
  }

  Future<void> _loadLastRange001Csv() async {
    final prefs = await SharedPreferences.getInstance();
    _lastRange001Csv = prefs.getString('lastRange001Csv');
  }

  Future<void> _loadLastQuranColumns() async {
    final prefs = await SharedPreferences.getInstance();
    final cols = prefs.getStringList('lastQuranColumns')?.map(int.tryParse).toList();
    if (cols != null && cols.length == 5 && !cols.contains(null)) {
      _lastQuranColumns = cols.cast<int>();
    }
  }

  bool _looksLikeQuranCsv(List<String> columns) {
    final lower = columns.map((c) => c.trim().toLowerCase()).toList();
    return lower.contains('sura') && lower.contains('aya');
  }

  void _autoApplyQuranColumns(List<String> columns) {
    final saved = _lastQuranColumns;
    if (saved == null || !_looksLikeQuranCsv(columns)) return;
    if (saved.any((i) => i >= columns.length)) return;
    _frontColumn = saved[0];
    _backColumn = saved[1];
    _audioColumn = saved[2];
    _suraColumn = saved[3];
    _ayaColumn = saved[4];
    _useSuraAyah = true;
  }

  /// Loads the last 001-006 csv that was chosen. Falls back to
  /// quran_saheeh001-006.csv in the Quran root folder if nothing was saved yet.
  Future<void> _useLast001Csv() async {
    final fallback = _quranRoot != null
        ? path.join(_quranRoot!, 'quran_saheeh001-006.csv')
        : null;
    final candidate = [_lastRange001Csv, fallback]
        .whereType<String>()
        .where((p) => File(p).existsSync())
        .firstOrNull;

    if (candidate == null) {
      _toast(
        'No saved 001-006 csv found. Use "Select csv file" once and it will be remembered.',
        color: Colors.red,
        duration: const Duration(seconds: 6),
      );
      return;
    }
    await _loadCsv(candidate);
  }

  Future<void> _selectApkgFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select Anki .apkg File',
      type: FileType.custom,
      allowedExtensions: ['apkg'],
    );

    if (file != null) {
      final filePath = file.path!;

      setState(() {
        _apkgFilePath = filePath;
        _processingStatus = 'Extracting and analyzing .apkg file...';
        _availableColumns = [];
        _previewRows = [];
        _frontColumn = null;
        _backColumn = null;
        _audioColumn = null;
        _suraColumn = null;
        _ayaColumn = null;
      });

      try {
        final extractResult = await _ankiService.extractAndConvert(filePath);

        setState(() {
          _availableColumns = extractResult['columns'] as List<String>;
          _previewRows = extractResult['preview'] as List<Map<String, String>>;
          _csvPath = extractResult['csvPath'] as String?;
          _outputDirectory = extractResult['outputDir'] as String;
          _extractedAudioCount = extractResult['extractedCount'] as int;
          _totalNotes = extractResult['totalNotes'] as int;
          _processingStatus = 'Ready to configure columns';
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Found ${extractResult['totalNotes']} notes with $_extractedAudioCount audios\nCSV saved to: $_csvPath'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      } catch (e) {
        setState(() {
          _apkgFilePath = null;
          _processingStatus = 'Error: $e';
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to process .apkg: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _launchUrl(String urlString) async {
    final url = Uri.parse(urlString);
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not launch $urlString'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _beep([int times = 1]) async {
    _beepPlayer ??= Player();
    final player = _beepPlayer!;
    for (var i = 0; i < times; i++) {
      try {
        // Subscribe before opening so the completion event can't be missed.
        final done = player.stream.completed.firstWhere((c) => c);
        await player.open(
          Media('asset:///assets/adhanclock/z_Bismillahirrahmanirrahim_0m05s.opus'),
        );
        await done.timeout(const Duration(seconds: 8));
      } catch (_) {
        SystemSound.play(SystemSoundType.alert);
      }
      if (i < times - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  void _toast(String message, {Color color = Colors.green, Duration duration = const Duration(seconds: 3)}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: duration,
      ),
    );
  }

  int? _findColumnByKeyword(String keyword) {
    for (int i = 0; i < _availableColumns.length; i++) {
      if (_availableColumns[i].toLowerCase().contains(keyword)) {
        return i;
      }
    }
    return null;
  }

  void _applyQuranPreset(bool? value) {
    final enabled = value ?? false;
    setState(() {
      _quranPreset = enabled;
      if (!enabled) return;

      _author = 'Quran Arabic';
      _authorController.text = 'Quran Arabic';

      _audioRepetitions = 1;
      _bitrate = 32;
      _useFilenameAsChapterName = true;
      _sampleMode = false;
      _useSuraAyah = true;
      _matchByRange = true;

      if (!_title.contains(_quranTitleSuffix)) {
        _title = '$_title$_quranTitleSuffix';
        _titleController.text = _title;
      }

      if (_availableColumns.isNotEmpty) {
        _frontColumn = _findColumnByKeyword('translation') ?? _frontColumn;
        _backColumn = _findColumnByKeyword('arabic') ?? _backColumn;
        _audioColumn = _findColumnByKeyword('audio') ?? _audioColumn;
        _suraColumn = _findColumnByKeyword('sura') ?? _suraColumn;
        _ayaColumn = _findColumnByKeyword('aya') ?? _ayaColumn;
      }
    });
  }

  String? _rangeOfPath(String? p) {
    if (p == null) return null;
    final m = _rangeRe.firstMatch(path.basenameWithoutExtension(p));
    if (m == null) return null;
    return QuranPipelineService.ranges.contains(m.group(0)) ? m.group(0) : null;
  }

  String _csvPathForRange(String csvPath, String range) {
    final base = path
        .basenameWithoutExtension(csvPath)
        .replaceFirst(_rangeRe, range);
    return path.join(path.dirname(csvPath), '$base${path.extension(csvPath)}');
  }

  /// Checks every remaining range's CSV and verse audio up front. Returns one
  /// problem line per range (empty list = all good).
  Future<List<String>> _preflightChain(String startRange) async {
    final problems = <String>[];
    final ranges = QuranPipelineService.ranges;
    for (var i = ranges.indexOf(startRange); i < ranges.length; i++) {
      final r = ranges[i];
      final csv = _csvPathForRange(_csvPath!, r);
      if (!await File(csv).exists()) {
        problems.add('$r: ${path.basename(csv)} not found');
        continue;
      }
      final missing = await _ankiService.missingAudio(
        csvPath: csv,
        audioColumn: _audioColumn!,
        matchByRange: _matchByRange,
      );
      if (missing.isEmpty) continue;
      final shown = missing.take(15).join(', ');
      problems.add('$r: $shown${missing.length > 15 ? ' (+${missing.length - 15} more)' : ''}');
    }
    return problems;
  }

  /// Cool-down between ranges. Returns false if the chain should stop.
  Future<bool> _chainWait(String next) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final secs = (int.tryParse(_chainPauseController.text.trim()) ?? 90).clamp(0, 3600);
    _chainSkipWait = false;
    if (mounted) setState(() => _chainNextRange = next);
    _scrollToBottomOnStart();
    final sw = Stopwatch()..start();
    for (var s = secs; s > 0; s--) {
      if (!mounted || _chainStopRequested || _chainSkipWait) break;
      setState(() => _chainSecondsLeft = s);
      _pinToBottomIfProcessing();
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    sw.stop();
    _chainCooldown += sw.elapsed;
    if (mounted) setState(() => _chainSecondsLeft = 0);
    return mounted && !_chainStopRequested;
  }

  Future<bool> _loadChainCsv(String range) async {
    final f = _frontColumn, b = _backColumn, a = _audioColumn;
    final s = _suraColumn, y = _ayaColumn;
    final ok = await _loadCsv(_csvPathForRange(_csvPath!, range));
    if (!ok || !mounted) return false;
    setState(() {
      _frontColumn = f;
      _backColumn = b;
      _audioColumn = a;
      _suraColumn = s;
      _ayaColumn = y;
      _useSuraAyah = true;
    });
    return true;
  }

  /// Create Audiobook. For a Quran range csv with "Auto-create" ticked, checks
  /// all remaining ranges first, then builds this range and every following
  /// range with a cool-down pause in between.
  Future<void> _startConversion() async {
    if (_chainRunning || _isProcessing) return;
    final startRange = _rangeOfPath(_csvPath);
    FocusManager.instance.primaryFocus?.unfocus();
    final chain = _autoChain && _useSuraAyah && startRange != null;
    if (!chain) {
      await _runConversion();
      return;
    }
    if (_sampleMode) {
      _showError('Turn off Sample Mode to auto-create the remaining Quran ranges');
      return;
    }

    setState(() {
      _chainRunning = true;
      _chainStopRequested = false;
      _chainSkipWait = false;
      _chainSecondsLeft = 0;
      _chainNextRange = null;
      _chainEncoding = Duration.zero;
      _chainCooldown = Duration.zero;
      _chainSummary = null;
      _processingStatus = 'Checking verse audio for all remaining ranges...';
    });

    final chainWatch = Stopwatch()..start();
    var allDone = false;
    try {
      final problems = await _preflightChain(startRange);
      if (problems.isNotEmpty) {
        if (mounted) setState(() => _processingStatus = 'Missing verse audio, nothing created');
        _toast(
          'Nothing created. Missing verse audio found:\n${problems.join('\n')}',
          color: Colors.red,
          duration: const Duration(seconds: 25),
        );
        return;
      }

      var ok = await _runConversion();
      while (ok && mounted && !_chainStopRequested) {
        final ranges = QuranPipelineService.ranges;
        final i = ranges.indexOf(_rangeOfPath(_csvPath) ?? '');
        if (i < 0) break;
        if (i + 1 >= ranges.length) {
          allDone = true;
          break;
        }
        final next = ranges[i + 1];
        if (!await _chainWait(next)) break;
        if (!await _loadChainCsv(next)) break;
        ok = await _runConversion();
      }
    } finally {
      chainWatch.stop();
      if (mounted) {
        setState(() {
          _chainRunning = false;
          _chainSecondsLeft = 0;
          _chainNextRange = null;
          if (allDone) {
            final finished = DateTime.now();
            final finishedAt = '${finished.hour.toString().padLeft(2, '0')}:'
                '${finished.minute.toString().padLeft(2, '0')}';
            _chainSummary = 'Elapsed Total Times: '
                'Encoding ${_formatDuration(_chainEncoding)}, '
                'Cool-down ${_formatDuration(_chainCooldown)}, '
                'Overall ${_formatDuration(chainWatch.elapsed)}, '
                'Finished at $finishedAt';
          }
        });
        if (allDone) {
          _toast(
            'All remaining Quran Verse by Verse audiobooks are complete\n$_chainSummary',
            duration: const Duration(seconds: 30),
          );
          unawaited(_beep(2));
        }
      }
    }
  }

  Future<bool> _runConversion() async {

    if (_useSuraAyah && (_suraColumn == null || _ayaColumn == null)) {
      _showError('Please select Sura and Aya columns');
      return false;
    }

    if (_author.isEmpty || _title.isEmpty) {
      _showError('Please enter Language (Artist) and Title (Album)');
      return false;
    }

    final String csvPathToUse;
    final String mediaDirToUse;

    if (_csvOnlyMode) {
      final baseName = path.basenameWithoutExtension(_csvPath!);
      csvPathToUse = _csvPath!;
      mediaDirToUse = path.join(path.dirname(_csvPath!), '${baseName}_media');
    } else {
      final baseName = path.basenameWithoutExtension(_apkgFilePath!);
      csvPathToUse = path.join(_outputDirectory!, '${baseName}_converted.csv');
      mediaDirToUse = path.join(_outputDirectory!, '${baseName}_media');
    }

    _lastFrontColumn = _frontColumn;
    _lastBackColumn = _backColumn;
    _lastAudioColumn = _audioColumn;
    _lastSuraColumn = _useSuraAyah ? _suraColumn : null;
    _lastAyaColumn = _useSuraAyah ? _ayaColumn : null;

    if (_useSuraAyah && _suraColumn != null && _ayaColumn != null) {
      _lastQuranColumns = [
        _frontColumn!, _backColumn!, _audioColumn!, _suraColumn!, _ayaColumn!,
      ];
      SharedPreferences.getInstance().then((p) => p.setStringList(
            'lastQuranColumns',
            _lastQuranColumns!.map((e) => e.toString()).toList(),
          ));
    }

    setState(() {
      _isProcessing = true;
      _processingStatus = 'Starting conversion...';
      _processingProgress = 0.0;
      _processingStartTime = DateTime.now();
    });

    _scrollToBottomOnStart();

    try {
      await _ankiService.createAudiobook(
        apkgPath: _apkgFilePath ?? _csvPath!,
        outputDir: _outputDirectory!,
        csvPath: csvPathToUse,
        mediaDir: mediaDirToUse,
        frontColumn: _frontColumn!,
        backColumn: _backColumn!,
        audioColumn: _audioColumn!,
        audioRepetitions: _audioRepetitions,
        useFilenameAsChapterName: _useFilenameAsChapterName,
        sampleMode: _sampleMode,
        author: _author,
        title: _title,
        bitrate: _bitrate,
        suraColumn: _useSuraAyah ? _suraColumn : null,
        ayaColumn: _useSuraAyah ? _ayaColumn : null,
        matchByRange: _matchByRange,
        moveToParent: _quranPreset,
        onProgress: (status, progress) {
          if (mounted) {
            setState(() {
              _processingStatus = status;
              _processingProgress = progress;
            });
            if (_chainRunning) _pinToBottomIfProcessing();
          }
        },
      );

      if (mounted && _isProcessing) {
        final elapsed = DateTime.now().difference(_processingStartTime!);
        final hours = elapsed.inHours;
        final minutes = elapsed.inMinutes.remainder(60);
        final seconds = elapsed.inSeconds.remainder(60);

        setState(() {
          _isProcessing = false;
          _processingStatus = 'Conversion complete!';
          _processingProgress = 1.0;
          _lastProcessingTime = hours > 0
              ? '${hours}h ${minutes}m ${seconds}s'
              : '${minutes}m ${seconds}s';
          _lastOutputFilename = '$_author - $_title.opus';
        });
        if (_chainRunning) _chainEncoding += elapsed;
        if (!_chainRunning) _beep();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Audiobook created successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        return true;
      }
    } on MissingVersesException catch (e) {
      setState(() {
        _isProcessing = false;
        _processingStatus = '${e.missing.length} verse audio file(s) missing';
      });
      _toast(e.message, color: Colors.red, duration: const Duration(seconds: 15));
    } on FirstAyahCopiedException catch (e) {
      setState(() {
        _isProcessing = false;
        _processingStatus = '001001.mp3 was missing, copied';
      });
      _toast(e.message, color: Colors.teal, duration: const Duration(seconds: 20));
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _processingStatus = 'Error: $e';
      });

      _showError('Conversion failed: $e');
    }
    return false;
  }

  void _scrollToBottomOnStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _pinToBottomIfProcessing() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final pos = _scrollController.position;
      if (pos.maxScrollExtent - pos.pixels < 400) {
        _scrollController.jumpTo(pos.maxScrollExtent);
      }
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m ${seconds}s';
    } else {
      return '${minutes}m ${seconds}s';
    }
  }

  Widget _buildLastNextHint() {
    final r = _lastNextRanges();
    if (r == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text.rich(
          TextSpan(
            style: const TextStyle(color: Colors.white54, fontSize: 14),
            children: [
              TextSpan(
                text: 'last ${r.$1}',
                style: const TextStyle(color: Colors.blueAccent),
              ),
              if (r.$2 != null) ...[
                const TextSpan(text: '   •   '),
                TextSpan(
                  text: 'next ${r.$2}',
                  style: const TextStyle(color: Colors.greenAccent),
                ),
              ],
            ],
          ),
          textAlign: TextAlign.right,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Anki / Quran csv to opus Audiobook Converter'),
        backgroundColor: Colors.grey[900],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _buildOutputDirectorySection()),
                          const SizedBox(width: 24),
                          Expanded(child: _buildQuranVttSection()),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _buildApkgFileSection()),
                          const SizedBox(width: 24),
                          Expanded(child: _buildOrganizeMediaSection()),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildConfigurationSection(),
                    const SizedBox(height: 12),
                    if (_availableColumns.isNotEmpty) ...[
                      _buildColumnSelectionSection(),
                      const SizedBox(height: 12),
                    ],
                    if (_previewRows.isNotEmpty &&
                        _frontColumn != null &&
                        _backColumn != null &&
                        _audioColumn != null) ...[
                      _buildPreviewSection(),
                      const SizedBox(height: 12),
                    ],
                    if (_csvPath != null && !_showCsvPreview) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: ElevatedButton.icon(
                          onPressed: _loadFullCsv,
                          icon: const Icon(Icons.preview),
                          label: const Text('Preview Full CSV'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                    if (_showCsvPreview) ...[
                      const SizedBox(height: 12),
                      _buildCsvPreview(),
                    ],
                    const SizedBox(height: 16),
                    if (_isProcessing) ...[
                      _buildProcessingProgress(),
                      const SizedBox(height: 4),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            _buildConversionControls(),
          ],
        ),
      ),
    );
  }

  /// True when the Create Audiobook button is enabled (READY state).
  bool get _canConvert =>
      (_apkgFilePath != null || _csvOnlyMode) &&
      _outputDirectory != null &&
      _frontColumn != null &&
      _backColumn != null &&
      _audioColumn != null &&
      !_isProcessing &&
      !_chainRunning;

  Future<Uint8List> _loadTranslationsZip() async {
    final data = await rootBundle.load('assets/quranversebyverse/versebyversequran.zip');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  void _refreshQuranRoot(String root) {
    _quranRoot = root;
    _lastQuranRoot = root;
    _quranLanguageDirs = QuranPipelineService.findLanguageDirs(root);
    SharedPreferences.getInstance().then((p) => p.setString('quranRoot', root));
  }

  Future<void> _loadSavedRoot() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('quranRoot');
    if (saved != null && await Directory(saved).exists()) {
      if (mounted) setState(() => _refreshQuranRoot(saved));
    }
  }

  Future<void> _selectRootFolder() async {
    final startDir = (_lastQuranRoot != null && await Directory(_lastQuranRoot!).exists())
        ? _lastQuranRoot
        : null;
    final dir = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select the Quran root folder',
      initialDirectory: startDir,
    );
    if (dir == null) return;
    setState(() => _refreshQuranRoot(dir));
  }

  void _resetOptions() {
    if (_isProcessing || _chainRunning || _quranBusy) return;

    FocusManager.instance.primaryFocus?.unfocus();

    _titleController.clear();
    _authorController.clear();

    setState(() {
      // File selection / output
      _apkgFilePath = null;
      _csvPath = null;
      _csvOnlyMode = false;
      _outputDirectory = null;
      _extractedAudioCount = 0;
      _totalNotes = 0;

      // Columns
      _availableColumns = [];
      _frontColumn = null;
      _backColumn = null;
      _audioColumn = null;
      _suraColumn = null;
      _ayaColumn = null;
      _lastFrontColumn = null;
      _lastBackColumn = null;
      _lastAudioColumn = null;
      _lastSuraColumn = null;
      _lastAyaColumn = null;

      // Previews
      _previewRows = [];
      _fullCsvData = [];
      _showCsvPreview = false;

      // Configuration defaults
      _audioRepetitions = 4;
      _bitrate = 12;
      _sampleMode = true;
      _author = '';
      _title = '';
      _quranPreset = false;
      _useFilenameAsChapterName = false;
      _useSuraAyah = false;
      _matchByRange = false;
      _autoChain = true;
      _forceSplitVtt = false;

      // Status / results
      _processingStatus = '';
      _processingProgress = 0.0;
      _lastProcessingTime = null;
      _lastOutputFilename = null;
      _chainSummary = null;
      _chainNextRange = null;
      _chainSecondsLeft = 0;
      _chainStopRequested = false;
      _chainSkipWait = false;
      _chainEncoding = Duration.zero;
      _chainCooldown = Duration.zero;

      // Quran log / status
      _quranStatus = '';
      _quranProgress = 0.0;
      _quranElapsed = '';
      _quranShowLog = false;
      _quranLogPaused = false;
      _quranLogFrozen = [];
      _quranLog.clear();
    });

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    }

    _toast('Options reset', color: Colors.blueGrey, duration: const Duration(seconds: 2));
  }

  Future<void> _runOrganizeMedia() async {
    final startDir = (_quranRoot != null && await Directory(_quranRoot!).exists())
        ? _quranRoot
        : (_lastQuranRoot != null && await Directory(_lastQuranRoot!).exists()
            ? _lastQuranRoot
            : null);

    final dir = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select folder containing the verse-by-verse mp3 files',
      initialDirectory: startDir,
    );
    if (dir == null) return;
    final root = path.dirname(dir);
    _lastQuranRoot = root;
    setState(() {
      _quranShowLog = false;
      _quranElapsed = '';
      _quranBusy = true;
      _quranStatus = 'Organizing mp3 files...';
      _quranProgress = 0;
      _quranLog.clear();
    });
    try {
      await _quranService.organizeMedia(dir);

      final errors = _quranLog.where((l) => l.contains('ERROR')).toList();
      final warnings = _quranLog.where((l) => l.contains('WARNING')).length;

      setState(() {
        _refreshQuranRoot(root);
        _quranStatus = '';
      });

      if (errors.isNotEmpty) {
        _toast(errors.first.replaceFirst('ERROR:', '').trim(), color: Colors.red);
      } else {
        _toast(
          'Organized mp3s into 7 folders'
          '${warnings > 0 ? ' ($warnings warnings)' : ''}',
          color: warnings > 0 ? Colors.blue : Colors.green,
        );
      }
    } catch (e) {
      setState(() => _quranStatus = '');
      _toast('Error: $e', color: Colors.red);
    } finally {
      if (mounted) setState(() => _quranBusy = false);
    }
  }

  Future<void> _unzipRangeCsvs() async {
    var root = _quranRoot;
    if (root == null) {
      root = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select root folder to extract the 7 quran_saheeh csvs into',
      );
      if (root == null) return;
      setState(() => _refreshQuranRoot(root!));
    }
    setState(() {
      _quranShowLog = false;
      _quranElapsed = '';
      _quranBusy = true;
      _quranProgress = 0;
      _quranStatus = 'Extracting quran_saheeh csvs...';
    });
    try {
      final n = await QuranPipelineService.extractZipInIsolate(
        await _loadTranslationsZip(),
        root,
        mode: ZipExtractMode.rangeCsvsOnly,
      );
      final missing = QuranPipelineService.ranges
          .where((r) => !File(path.join(root!, 'quran_saheeh$r.csv')).existsSync())
          .toList();

      setState(() {
        _refreshQuranRoot(root!);
        _quranStatus = '';
      });

      _toast(
        missing.isEmpty
            ? 'Extracted $n quran_saheeh csvs'
            : 'Extracted $n csvs, still missing: ${missing.join(', ')}',
        color: missing.isEmpty ? Colors.green : Colors.orange,
      );
    } catch (e) {
      setState(() => _quranStatus = '');
      _toast('Error: $e', color: Colors.red);
    } finally {
      if (mounted) setState(() => _quranBusy = false);
    }
  }

  Future<void> _unzipEnglishHilali() async {
    var root = _quranRoot;
    if (root == null) {
      root = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select folder to unzip English Hilali into',
      );
      if (root == null) return;
      setState(() => _refreshQuranRoot(root!));
    }
    setState(() {
      _quranShowLog = false;
      _quranElapsed = '';
      _quranBusy = true;
      _quranProgress = 0;
      _quranStatus = 'Unzipping English Hilali...';
      _quranLog.clear();
    });
    try {
      final n = await QuranPipelineService.extractZipInIsolate(
        await _loadTranslationsZip(),
        root,
        mode: ZipExtractMode.englishHilaliOnly,
      );
      setState(() {
        _refreshQuranRoot(root!);
        _quranStatus = '';
      });
      if (n == 0) {
        _toast('No English Hilali folder found in the bundled zip', color: Colors.red);
      } else {
        _toast('Unzipped $n files for English Hilali');
      }
    } catch (e) {
      setState(() => _quranStatus = '');
      _toast('Error: $e', color: Colors.red);
    } finally {
      if (mounted) setState(() => _quranBusy = false);
    }
  }

  Future<void> _unzipBundledTranslations() async {
    var root = _quranRoot;
    if (root == null) {
      root = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select folder to unzip the Quran translations into',
      );
      if (root == null) return;
      setState(() => _refreshQuranRoot(root!));
    }
    setState(() {
      _quranShowLog = false;
      _quranElapsed = '';
      _quranBusy = true;
      _quranProgress = 0;
      _quranStatus = 'Unzipping Quran translations...';
      _quranLog.clear();
    });
    try {
      final n = await QuranPipelineService.extractZipInIsolate(
        await _loadTranslationsZip(),
        root,
        mode: ZipExtractMode.languagesOnly,
      );
      final missing = QuranPipelineService.ranges
          .where((r) => !File(path.join(root!, 'quran_saheeh$r.csv')).existsSync())
          .toList();

      setState(() {
        _refreshQuranRoot(root!);
        _quranStatus = '';
      });

      _toast(
        missing.isEmpty
            ? 'Unzipped $n files, ${_quranLanguageDirs.length} languages'
            : 'Unzipped $n files, but quran_saheeh csvs are missing '
              '(click Unzip 7 quran_saheeh csvs)',
            color: missing.isEmpty ? Colors.green : Colors.orange,
      );
    } catch (e) {
      setState(() => _quranStatus = '');
      _toast('Error: $e', color: Colors.red);
    } finally {
      if (mounted) setState(() => _quranBusy = false);
    }
  }

  /// Ranges whose root vtt already has split cues (a cue with no "sura,aya "
  /// label), meaning it is not the original unsplit source vtt.
  List<String> _alreadySplitVttRanges(String root) {
    final labelRe = RegExp(r'^\d+,\d+\s');
    final timeRe = RegExp(r'^\d{2}:\d{2}:\d{2}\.\d{3}\s*-->');
    final files = Directory(root).listSync().whereType<File>().toList();
    final split = <String>[];

    for (final range in QuranPipelineService.ranges) {
      final vtt = files.where((f) {
        final n = path.basename(f.path).toLowerCase();
        return n.endsWith('.vtt') &&
            n.contains(' $range ') &&
            n.contains('verse by verse');
      }).firstOrNull;
      if (vtt == null) continue;

      final lines = vtt.readAsStringSync().split(RegExp(r'\r?\n'));
      for (var i = 0; i < lines.length - 1; i++) {
        if (timeRe.hasMatch(lines[i].trim()) &&
            !labelRe.hasMatch(lines[i + 1].trim())) {
          split.add(range);
          break;
        }
      }
    }
    return split;
  }

  List<String> _missingVerseByVerseRanges(String root) {
    final names = Directory(root)
        .listSync()
        .whereType<File>()
        .map((f) => path.basename(f.path).toLowerCase())
        .toList();

    bool has(String range, String ext) => names.any((n) =>
        n.endsWith('.$ext') &&
        n.contains(' $range ') &&
        n.contains('verse by verse'));

    return QuranPipelineService.ranges
        .where((r) => !(has(r, 'opus') && has(r, 'vtt')))
        .toList();
  }

  Future<void> _runQuranPipeline() async {
    final root = _quranRoot;
    if (root == null) return;

    final missing = _missingVerseByVerseRanges(root);
    if (missing.isNotEmpty) {
      _toast(
        'Quran Verse by Verse not complete. Missing .opus/.vtt for: ${missing.join(', ')}',
        color: Colors.red,
        duration: const Duration(seconds: 20),
      );
      return;
    }

    final alreadySplit = _forceSplitVtt ? <String>[] : _alreadySplitVttRanges(root);
    if (alreadySplit.isNotEmpty) {
      _toast(
        'The vtt files in the root are already split (${alreadySplit.join(', ')}). '
        'Copy the unsplit vtts from the zsourcevtt folder into the root first, '
        'or tick "Override split check" to run anyway.',
        color: Colors.red,
        duration: const Duration(seconds: 20),
      );
      return;
    }

    _quranStartTime = DateTime.now();
    _quranElapsedTimer?.cancel();
    _quranElapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _quranStartTime == null) return;
      setState(() => _quranElapsed =
          _formatDuration(DateTime.now().difference(_quranStartTime!)));
    });

    setState(() {
      _quranShowLog = true;
      _quranLogPaused = false;
      _quranBusy = true;
      _quranProgress = 0;
      _quranStatus = 'Starting...';
      _quranElapsed = '0m 0s';
      _quranLog.clear();
    });
    void onProgress(String s, double pr) {
      if (mounted) setState(() {
        _quranStatus = s;
        _quranProgress = pr;
      });
    }

    try {
      await _quranService.runBatch(root, doVtt: true, onProgress: onProgress);
      setState(() {
        _refreshQuranRoot(root);
        _quranStatus = 'Complete!';
        _quranProgress = 1.0;
      });
      _beep();
    } catch (e) {
      setState(() => _quranStatus = 'Error: $e');
    } finally {
        _quranElapsedTimer?.cancel();
        if (mounted) {
          setState(() {
            _quranBusy = false;
            if (_quranStartTime != null) {
              _quranElapsed =
                  _formatDuration(DateTime.now().difference(_quranStartTime!));
            }
          });
        }
      }
    }


  /// "Split Current": rebuilds the split vtts for all 82 translations for the
  /// current Quran verse by verse audiobook (see
  /// QuranPipelineService.splitCurrent). Never applies the "already split"
  /// check.
  Future<void> _runSplitCurrent() async {
    final audiobook = widget.currentAudiobookPath;
    if (audiobook == null) {
      _toast(
          'No audiobook path was passed to this screen. Pass '
          'currentAudiobookPath: ... where AnkiConverterScreen is opened.',
          color: Colors.red, duration: const Duration(seconds: 20));
      return;
    }
    if (!isQuranVerseByVersePath(audiobook)) {
      _toast('Not a Quran Verse by Verse file: $audiobook',
          color: Colors.red, duration: const Duration(seconds: 20));
      return;
    }

    _quranStartTime = DateTime.now();
    _quranElapsedTimer?.cancel();
    _quranElapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _quranStartTime == null) return;
      setState(() => _quranElapsed =
          _formatDuration(DateTime.now().difference(_quranStartTime!)));
    });

    setState(() {
      _quranShowLog = true;
      _quranLogPaused = false;
      _quranBusy = true;
      _quranProgress = 0;
      _quranStatus = 'Starting...';
      _quranElapsed = '0m 0s';
      _quranLog.clear();
    });

    try {
      final (copied, failed) = await _quranService.splitCurrent(
        audiobook,
        await _loadTranslationsZip(),
        onProgress: (s, pr) {
          if (mounted) {
            setState(() {
              _quranStatus = s;
              _quranProgress = pr;
            });
          }
        },
      );
      if (mounted) {
        setState(() {
          _quranStatus = 'Complete!';
          _quranProgress = 1.0;
        });
      }
      _beep();
      _toast(
        failed.isEmpty
            ? 'Split vtts copied into $copied language folders'
            : 'Copied $copied language folders, ${failed.length} failed: ${failed.join(', ')}',
        color: failed.isEmpty ? Colors.green : Colors.orange,
        duration: const Duration(seconds: 20),
      );
    } catch (e) {
      if (mounted) setState(() => _quranStatus = 'Error: $e');
      _toast('Split Current failed: $e',
          color: Colors.red, duration: const Duration(seconds: 20));
    } finally {
      _quranElapsedTimer?.cancel();
      if (mounted) {
        setState(() {
          _quranBusy = false;
          if (_quranStartTime != null) {
            _quranElapsed =
                _formatDuration(DateTime.now().difference(_quranStartTime!));
          }
        });
      }
    }
  }

  void _quranLogAdd(String msg) {
    _quranLog.add(msg);
    if (_quranLog.length > 200000) _quranLog.removeRange(0, 20000);
    if (_logTimer?.isActive ?? false) return;
    _logTimer = Timer(const Duration(milliseconds: 150), () {
      if (mounted) setState(() {});
    });
  }

  void _toggleQuranLogPause() {
    setState(() {
      _quranLogPaused = !_quranLogPaused;
      _quranLogFrozen = _quranLogPaused ? List<String>.from(_quranLog) : [];
    });
  }

  Widget _buildQuranLogBox() {
    if (!_quranShowLog || _quranLog.isEmpty) return const SizedBox.shrink();

    final lines = _quranLogPaused ? _quranLogFrozen : _quranLog;
    final pending = (_quranLog.length - lines.length).clamp(0, 1 << 30);

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: _quranLogPaused ? 'Resume log' : 'Pause log',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _quranLogPaused ? Icons.play_arrow : Icons.pause,
                  size: 18,
                  color: _quranLogPaused ? Colors.orangeAccent : Colors.white70,
                ),
                onPressed: _toggleQuranLogPause,
              ),
              Text(
                _quranLogPaused
                    ? '${lines.length} lines  •  paused (+$pending new)'
                    : '${lines.length} lines',
                style: TextStyle(
                  color: _quranLogPaused ? Colors.orangeAccent : Colors.white38,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.copy, size: 14),
                label: const Text('Copy all'),
                onPressed: () => Clipboard.setData(ClipboardData(text: _quranLog.join('\n'))),
              ),
              TextButton.icon(
                icon: const Icon(Icons.warning_amber, size: 14),
                label: const Text('Copy warnings'),
                onPressed: () => Clipboard.setData(ClipboardData(
                  text: _quranLog
                      .where((l) => l.contains('WARNING') || l.contains('ERROR'))
                      .join('\n'),
                )),
              ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 14),
                label: const Text('Clear'),
                onPressed: () => setState(() {
                  _quranLog.clear();
                  _quranLogFrozen = [];
                  _quranLogPaused = false;
                }),
              ),
            ],
          ),
          Container(
            height: 333,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectionArea(
              child: ListView.builder(
                reverse: true,
                itemCount: lines.length,
                itemBuilder: (context, i) {
                  final line = lines[lines.length - 1 - i];
                  final bad = line.contains('WARNING') || line.contains('ERROR');
                  return Text(
                    line,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'CustomFonts',
                      color: bad ? Colors.orange : Colors.white70,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrganizeMediaSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.drive_file_move, color: Colors.amber, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text('Organize Quran Verse by Verse mp3s into 7 folders',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              style: const TextStyle(color: Colors.white54, fontSize: 12),
              children: [
                const TextSpan(
                  text: 'Select the folder holding the 001001.mp3 or 001_001.mp3 style files. '
                      'Download them from ',
                ),
                TextSpan(
                  text: 'audio.qud.dev',
                  style: const TextStyle(color: Colors.lightBlue),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _launchUrl('https://audio.qud.dev/'),
                ),
                const TextSpan(
                  text: '. Creates quran_saheeh001-006_media … '
                      'quran_saheeh070-114_media next to it (ayah 000 files go to z_bismillah). '
                      'That parent folder becomes the root. Then click Unzip 7 quran_saheeh CSVs '
                      'to extract the CSVs needed to build the audiobooks there.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton(
                onPressed: (_quranBusy || _isProcessing) ? null : _runOrganizeMedia,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Select mp3 folder'),
              ),
              ElevatedButton(
                onPressed: (_quranBusy || _isProcessing) ? null : _unzipRangeCsvs,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('unzip 7 quran_saheeh CSVs'),
              ),
              ElevatedButton(
                onPressed: (_quranBusy || _isProcessing || _chainRunning) ? null : _resetOptions,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Reset Options'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuranVttSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.subtitles, color: Colors.tealAccent, size: 20),
            SizedBox(width: 8),
            Text('Quran translation csvs & vtt subs',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 6),
          const Text(
            'Cleans the csvs, splits them into 7 ranges, generates translated vtts and splits long cues. '
            'Works on every language subfolder in the root folder (the parent of the mp3 folder). '
            'To convert just one language, put it in its own subfolder.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton(
                onPressed: _quranBusy ? null : _unzipBundledTranslations,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Unzip 88 Quran Translations'),
              ),
              Tooltip(
                message: 'One English translation so Split vtt cues works, auto-deleted afterwards',
                waitDuration: const Duration(milliseconds: 400),
                preferBelow: false,
                child: ElevatedButton(
                  onPressed: _quranBusy ? null : _unzipEnglishHilali,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan.shade900,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Unzip English Hilali'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton(
                onPressed: (_quranBusy || _isProcessing || _quranRoot == null)
                    ? null
                    : _runQuranPipeline,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Split vtt cues'),
              ),
              Tooltip(
                message: 'Automatically splits vtt cues for 88 translations for the\n '
                    'current Quran verse by verse audiobook, may overwrite existing vtt',
                waitDuration: const Duration(milliseconds: 400),
                preferBelow: false,
                child: ElevatedButton(
                  onPressed: (_quranBusy || _isProcessing) ? null : _runSplitCurrent,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple.shade900,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Split Current Audiobook'),
                ),
              ),
              Tooltip(
                message: 'Override split check\n'
                    'Run even if the root vtts look already split',
                waitDuration: const Duration(milliseconds: 400),
                preferBelow: false,
                child: InkWell(
                  onTap: _quranBusy
                      ? null
                      : () => setState(() => _forceSplitVtt = !_forceSplitVtt),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _forceSplitVtt,
                        onChanged: _quranBusy
                            ? null
                            : (v) => setState(() => _forceSplitVtt = v ?? false),
                        activeColor: Colors.deepPurple,
                      ),
                      const Text('Override',
                          style: TextStyle(color: Colors.white, fontSize: 13)),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _quranRoot == null
                ? 'No root folder yet (select the mp3 folder, or unzip translations)'
                : '$_quranRoot  •  ${_quranLanguageDirs.length} language folders found',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          if (_quranBusy || _quranStatus.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              if (_quranBusy)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              Expanded(
                child: Text(_quranStatus,
                    style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'CustomFonts')),
              ),
              if (_quranElapsed.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(
                  'Elapsed Time: $_quranElapsed',
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontFamily: 'CustomFonts',
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _quranBusy && _quranProgress == 0 ? null : _quranProgress,
              backgroundColor: Colors.white12,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.tealAccent),
              minHeight: 6,
            ),
          ],
          _buildQuranLogBox(),
        ],
      ),
    );
  }

  Future<void> _loadFullCsv() async {
    if (_csvPath == null) return;

    setState(() {
      _showCsvPreview = true;
      _fullCsvData = [];
    });

    try {
      final file = File(_csvPath!);
      final fileSize = await file.length();

      if (fileSize > 5 * 1024 * 1024) {
        final shouldContinue = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Large CSV File'),
            content: Text(
              'This csv file is ${(fileSize / 1024 / 1024).toStringAsFixed(1)} MB.\n'
              'Preview will be limited to first $MAX_PREVIEW_ROWS rows and $MAX_PREVIEW_COLS columns.\n\n'
              'Continue?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        );

        if (shouldContinue != true) {
          setState(() {
            _showCsvPreview = false;
          });
          return;
        }
      }

      final stream = file.openRead();
      final lines = stream.transform(utf8.decoder).transform(LineSplitter());

      int lineCount = 0;
      await for (final line in lines) {
        if (lineCount >= MAX_PREVIEW_ROWS + 1) break;

        final row = _parseCsvLine(line);

        if (row.length > MAX_PREVIEW_COLS) {
          _fullCsvData.add(row.sublist(0, MAX_PREVIEW_COLS));
        } else {
          _fullCsvData.add(row);
        }

        lineCount++;

        if (lineCount % 25 == 0) {
          setState(() {});
        }
      }

      setState(() {});
    } catch (e) {
      _showError('Failed to load CSV: $e');
      setState(() {
        _showCsvPreview = false;
      });
    }
  }

  List<String> _parseCsvLine(String line) {
    final row = <String>[];
    bool inQuotes = false;
    StringBuffer currentField = StringBuffer();

    for (int i = 0; i < line.length; i++) {
      final char = line[i];

      if (char == '"') {
        if (i + 1 < line.length && line[i + 1] == '"') {
          currentField.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == ',' && !inQuotes) {
        row.add(currentField.toString());
        currentField = StringBuffer();
      } else {
        currentField.write(char);
      }
    }
    row.add(currentField.toString());

    return row;
  }

  Widget _buildCsvPreview() {
    if (_fullCsvData.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2A2A),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final columnCount = _fullCsvData.first.length;
    final rowCount = _fullCsvData.length - 1;
    final isLimited = rowCount >= MAX_PREVIEW_ROWS || columnCount >= MAX_PREVIEW_COLS;

    return Container(
      height: 400,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.table_chart, color: Colors.blue, size: 20),
              const SizedBox(width: 8),
              Text(
                'CSV Preview${isLimited ? ' (Limited)' : ''}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isLimited) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Showing first $MAX_PREVIEW_ROWS rows and $MAX_PREVIEW_COLS columns',
                  child: const Icon(Icons.info_outline, color: Colors.orange, size: 16),
                ),
              ],
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () {
                  setState(() {
                    _showCsvPreview = false;
                    _fullCsvData.clear();
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Scrollbar(
              controller: _csvScrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _csvScrollController,
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.withValues(alpha: 0.3),
                        border: const Border(
                          bottom: BorderSide(
                            color: Colors.white12,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 96,
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            child: const Text(
                              'Row',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          ...List.generate(
                            columnCount,
                            (index) {
                              final headerText = _fullCsvData.first[index];
                              final columnNumber = index + 1;
                              final displayHeader = headerText.isNotEmpty
                                  ? '$columnNumber. $headerText'
                                  : columnNumber.toString();

                              return Container(
                                width: 166,
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                child: Text(
                                  displayHeader,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.vertical,
                        child: Column(
                          children: _fullCsvData.skip(1).take(MAX_PREVIEW_ROWS).toList().asMap().entries.map((entry) {
                            final rowIndex = entry.key;
                            final row = entry.value;

                            return Container(
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.05),
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 66,
                                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                    child: Text(
                                      '${rowIndex + 1}',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  ...List.generate(
                                    columnCount,
                                    (index) => Container(
                                      width: 166,
                                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                      child: Text(
                                        index < row.length ? row[index] : '',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApkgFileSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.book, color: Colors.lightBlue, size: 20),
              SizedBox(width: 8),
              Text(
                'Anki .apkg file or csv / Quran csv',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_apkgFilePath != null)
            _buildStatusBox(
              icon: Icons.check_circle,
              iconColor: Colors.green,
              text: _apkgFilePath!,
            )
          else if (_csvOnlyMode && _csvPath != null)
            _buildStatusBox(
              icon: Icons.check_circle,
              iconColor: Colors.green,
              text: 'CSV: $_csvPath',
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning, color: Colors.orange, size: 16),
                  SizedBox(width: 8),
                  Text(
                    'No .apkg or (Quran) CSV file selected',
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton(
                onPressed: (_isProcessing || _chainRunning) ? null : _selectApkgFile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Select .apkg file'),
              ),
              ElevatedButton(
                onPressed: (_isProcessing || _quranBusy) ? null : _selectRootFolder,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Select root folder'),
              ),
              ElevatedButton(
                onPressed: (_isProcessing || _chainRunning) ? null : _selectCsvFile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan.shade900,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Select csv file'),
              ),
              Tooltip(
                message: 'Uses last 001-006.csv chosen',
                waitDuration: const Duration(milliseconds: 400),
                child: ElevatedButton(
                  onPressed: (_isProcessing || _chainRunning) ? null : _useLast001Csv,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan.shade900,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('001-006.csv'),
                ),
              ),
            ],
          ),
          _buildLastNextHint(),
          if (_csvOnlyMode) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.amber, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: SelectableText(
                    'audio files must be in a subfolder named '
                    '"${_csvPath != null ? path.basenameWithoutExtension(_csvPath!) : "<deck>"}_media" '
                    'next to the CSV.',
                    style: const TextStyle(color: Colors.amber, fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusBox({
    required IconData icon,
    required Color iconColor,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.left,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutputDirectorySection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.folder_open, color: Colors.green, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Output Directory',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _extractedAudioCount > 0
                ? 'Audiobook will be saved in a subfolder next to the .apkg file ($_totalNotes notes, $_extractedAudioCount audios)'
                : 'Audiobook will be saved in a subfolder next to the .apkg file',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (_outputDirectory != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _outputDirectory!,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info, color: Colors.orange, size: 16),
                  SizedBox(width: 8),
                  Text(
                    'Output directory will be created automatically',
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              style: const TextStyle(color: Colors.white70, fontSize: 14),
              children: [
                const TextSpan(
                  text: 'Create opus audiobooks with vtt subtitles from Anki .apkg files. Login to\n',
                ),
                TextSpan(
                  text: 'ankiweb.net',
                  style: const TextStyle(
                    color: Colors.lightBlue,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _launchUrl('https://ankiweb.net'),
                ),
                const TextSpan(
                  text: ' using an email address, click Get Shared Decks & find one with audio\n',
                ),
                const TextSpan(
                  text: 'Automatically splits into multiple audiobooks if more than 999 chapters (audios)\n',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColumnSelectionSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.view_column, color: Colors.cyan, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Column Selection',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 36),
              if (_lastFrontColumn != null && _lastBackColumn != null && _lastAudioColumn != null)
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _frontColumn = _lastFrontColumn;
                      _backColumn = _lastBackColumn;
                      _audioColumn = _lastAudioColumn;
                      if (_useSuraAyah) {
                        _suraColumn = _lastSuraColumn;
                        _ayaColumn = _lastAyaColumn;
                      }
                    });
                  },
                  icon: const Icon(Icons.history, size: 16),
                  label: Text(
                    'Use Last (${(_lastFrontColumn! + 1)}, ${(_lastBackColumn! + 1)}, ${(_lastAudioColumn! + 1)}'
                    '${_lastSuraColumn != null && _lastAyaColumn != null ? ', Sura ${_lastSuraColumn! + 1}, Aya ${_lastAyaColumn! + 1}' : ''})',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan.shade900,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => setState(() {
                    _frontColumn = null;
                    _backColumn = null;
                    _audioColumn = null;
                    _suraColumn = null;
                    _ayaColumn = null;
                  }),
                  icon: const Icon(Icons.clear, size: 16),
                  label: const Text('Clear'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan.shade900,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Select which columns contain Front (question), Back (answer), and Audio',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Front Column',
                      style: TextStyle(color: Color(0xFF60a5fa), fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      key: ValueKey(_frontColumn),
                       initialValue: _frontColumn,
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.black26,
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      ),
                      dropdownColor: const Color(0xFF1E1E1E),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                      items: _availableColumns.asMap().entries.map((entry) {
                        return DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            '${entry.key + 1}. ${entry.value}',
                            style: const TextStyle(fontSize: 10),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) => setState(() => _frontColumn = value),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Back Column',
                      style: TextStyle(color: Color(0xFF4ade80), fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      key: ValueKey(_backColumn),
                       initialValue: _backColumn,
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.black26,
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      ),
                      dropdownColor: const Color(0xFF1E1E1E),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                      items: _availableColumns.asMap().entries.map((entry) {
                        return DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            '${entry.key + 1}. ${entry.value}',
                            style: const TextStyle(fontSize: 10),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) => setState(() => _backColumn = value),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Audio Column',
                      style: TextStyle(color: Color(0xFFfbbf24), fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      key: ValueKey(_audioColumn),
                       initialValue: _audioColumn,
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.black26,
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      ),
                      dropdownColor: const Color(0xFF1E1E1E),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                      items: _availableColumns.asMap().entries.map((entry) {
                        return DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            '${entry.key + 1}. ${entry.value}',
                            style: const TextStyle(fontSize: 10),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) => setState(() => _audioColumn = value),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_useSuraAyah) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sura Column',
                        style: TextStyle(color: Color(0xFF34d399), fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        key: ValueKey(_suraColumn),
                         initialValue: _suraColumn,
                        decoration: const InputDecoration(
                          filled: true,
                          fillColor: Colors.black26,
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        ),
                        dropdownColor: const Color(0xFF1E1E1E),
                        style: const TextStyle(color: Colors.white, fontSize: 10),
                        items: _availableColumns.asMap().entries.map((entry) {
                          return DropdownMenuItem(
                            value: entry.key,
                            child: Text(
                              '${entry.key + 1}. ${entry.value}',
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        }).toList(),
                        onChanged: (value) => setState(() => _suraColumn = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Aya Column',
                        style: TextStyle(color: Color(0xFFa78bfa), fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        key: ValueKey(_ayaColumn),
                         initialValue: _ayaColumn,
                        decoration: const InputDecoration(
                          filled: true,
                          fillColor: Colors.black26,
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        ),
                        dropdownColor: const Color(0xFF1E1E1E),
                        style: const TextStyle(color: Colors.white, fontSize: 10),
                        items: _availableColumns.asMap().entries.map((entry) {
                          return DropdownMenuItem(
                            value: entry.key,
                            child: Text(
                              '${entry.key + 1}. ${entry.value}',
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        }).toList(),
                        onChanged: (value) => setState(() => _ayaColumn = value),
                      ),
                    ],
                  ),
                ),
                const Expanded(child: SizedBox()),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreviewSection() {
    if (_frontColumn == null || _backColumn == null || _audioColumn == null) {
      return const SizedBox.shrink();
    }

    final previewCount = _previewRows.length > 15 ? 15 : _previewRows.length;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.preview, color: Colors.purple, size: 20),
              const SizedBox(width: 8),
              Text(
                'Preview ($previewCount entries)',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ..._previewRows.take(previewCount).map((row) {
            final frontKey = _availableColumns[_frontColumn!];
            final backKey = _availableColumns[_backColumn!];
            final audioKey = _availableColumns[_audioColumn!];
            final suraKey = _useSuraAyah && _suraColumn != null ? _availableColumns[_suraColumn!] : null;
            final ayaKey = _useSuraAyah && _ayaColumn != null ? _availableColumns[_ayaColumn!] : null;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (suraKey != null && ayaKey != null)
                    Text(
                      'Sura/Aya: ${row[suraKey] ?? ''},${row[ayaKey] ?? ''}',
                      style: const TextStyle(color: Color(0xFF34d399), fontSize: 12),
                    ),
                  if (suraKey != null && ayaKey != null) const SizedBox(height: 4),
                  Text(
                    'Front: ${row[frontKey] ?? ''}',
                    style: const TextStyle(color: Color(0xFF60a5fa), fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Back: ${row[backKey] ?? ''}',
                    style: const TextStyle(color: Color(0xFF4ade80), fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Audio: ${row[audioKey] ?? ''}',
                    style: const TextStyle(color: Color(0xFFfbbf24), fontSize: 12),
                  ),
                  const Divider(color: Colors.white12),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildConfigurationSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.settings, color: Colors.deepPurple, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Audiobook Configuration - Quran Arabic / Quran English / Quran quranenc Language',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Language (Artist & Album Artist)',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _authorController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.black26,
                        border: OutlineInputBorder(),
                        hintText: 'e.g., Spanish, Japanese, Arabic',
                        hintStyle: TextStyle(color: Colors.white38),
                      ),
                      onChanged: (value) => setState(() => _author = value),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Title (Title & Album)',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _titleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.black26,
                        border: OutlineInputBorder(),
                        hintText: 'e.g., Core 1k Sentences',
                        hintStyle: TextStyle(color: Colors.white38),
                      ),
                      onChanged: (value) => setState(() => _title = value),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Audio Repetitions', style: TextStyle(color: Colors.white70, fontSize: 14)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      initialValue: _audioRepetitions,
                      decoration: const InputDecoration(filled: true, fillColor: Colors.black26, border: OutlineInputBorder()),
                      dropdownColor: const Color(0xFF1E1E1E),
                      style: const TextStyle(color: Colors.white),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('1 time: front 1x only')),
                        DropdownMenuItem(value: 2, child: Text('2 times: front 1x, back 1x')),
                        DropdownMenuItem(value: 3, child: Text('3 times: front 2x, back 1x')),
                        DropdownMenuItem(value: 4, child: Text('4 times: front 2x, back 2x')),
                        DropdownMenuItem(value: 5, child: Text('5 times: front 3x, back 2x')),
                        DropdownMenuItem(value: 6, child: Text('6 times: front 3x, back 3x')),
                      ],
                      onChanged: (value) => setState(() => _audioRepetitions = value!),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Bitrate', style: TextStyle(color: Colors.white70, fontSize: 14)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      initialValue: _bitrate,
                      decoration: const InputDecoration(filled: true, fillColor: Colors.black26, border: OutlineInputBorder()),
                      dropdownColor: const Color(0xFF1E1E1E),
                      style: const TextStyle(color: Colors.white),
                      items: [12, 32].map((bitrate) {
                        return DropdownMenuItem(value: bitrate, child: Text('$bitrate kbps'));
                      }).toList(),
                      onChanged: (value) => setState(() => _bitrate = value!),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 3,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Quran Presets (Always visible)
                    SizedBox(
                      width: 150,
                      height: 56,
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Quran Presets',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.visible,
                        ),
                        value: _quranPreset,
                        onChanged: _applyQuranPreset,
                        activeColor: Colors.deepPurple,
                      ),
                    ),
                    // Auto-create & Cool-down (Only visible when Quran Presets is checked)
                    if (_quranPreset) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 160,
                        height: 56,
                        child: Tooltip(
                          message: 'After this range finishes, pause, then load and create the next quran_saheehXXX-XXX.csv through 070-114.\n'
                                   'All verse audio is checked first (needs Sample Mode off).',
                          waitDuration: const Duration(milliseconds: 400),
                          child: CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text(
                              'Auto-Create',
                              style: TextStyle(color: Colors.white, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.visible,
                            ),
                            value: _autoChain,
                            onChanged: _chainRunning ? null : (v) => setState(() => _autoChain = v!),
                            activeColor: Colors.deepPurple,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Seconds to wait before starting the next Quran range to lower CPU temperature',
                        waitDuration: const Duration(milliseconds: 400),
                        child: SizedBox(
                          width: 100, // Narrow width for up to 3 digits
                          height: 56,
                          child: TextField(
                            controller: _chainPauseController,
                            onChanged: _saveCooldown,
                            enabled: !_chainRunning && _autoChain,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: const InputDecoration(
                              filled: true,
                              fillColor: Colors.black26,
                              border: OutlineInputBorder(),
                              labelText: 'Cool-down',
                              labelStyle: TextStyle(color: Colors.white70, fontSize: 13),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: CheckboxListTile(
                  title: const Text('Use filename as chapter name', style: TextStyle(color: Colors.white)),
                  subtitle: const Text('e.g. chapter named 001004 instead of 0001 (CSV mode only)', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _useFilenameAsChapterName,
                  onChanged: (value) => setState(() => _useFilenameAsChapterName = value!),
                  activeColor: Colors.deepPurple,
                ),
              ),
              Expanded(
                child: CheckboxListTile(
                  title: const Text('Sample Mode (50 entries)', style: TextStyle(color: Colors.white)),
                  subtitle: const Text('Uncheck to process entire deck', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _sampleMode,
                  onChanged: (value) => setState(() => _sampleMode = value!),
                  activeColor: Colors.deepPurple,
                ),
              ),
              Expanded(
                child: CheckboxListTile(
                  title: const Text('Prepend Sura/Aya to subtitles', style: TextStyle(color: Colors.white)),
                  subtitle: const Text('Adds "1,0 " prefix to each subtitle line', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _useSuraAyah,
                  onChanged: (value) => setState(() => _useSuraAyah = value!),
                  activeColor: Colors.deepPurple,
                ),
              ),
              Expanded(
                child: CheckboxListTile(
                  title: const Text('Match media by range', style: TextStyle(color: Colors.white)),
                  subtitle: const Text('e.g. 001-006 in CSV matches 001-006 _chapters dir', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _matchByRange,
                  onChanged: (value) => setState(() => _matchByRange = value!),
                  activeColor: Colors.deepPurple,
                ),
              ),
            ],
          ),
          if (_csvPath != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.table_chart, color: Colors.blue, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'CSV: $_csvPath',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProcessingProgress() {
    String elapsedTime = '';

    if (_processingStartTime != null) {
      final elapsed = DateTime.now().difference(_processingStartTime!);
      final hours = elapsed.inHours;
      final minutes = elapsed.inMinutes.remainder(60);
      final seconds = elapsed.inSeconds.remainder(60);

      if (hours > 0) {
        elapsedTime = '${hours}h ${minutes}m ${seconds}s';
      } else {
        elapsedTime = '${minutes}m ${seconds}s';
      }
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.deepPurple),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 20,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.deepPurple),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _processingStatus,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontFamily: 'CustomFonts',
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (elapsedTime.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(
                  'Elapsed Time: $elapsedTime',
                  style: const TextStyle(
                    color: Colors.deepPurpleAccent,
                    fontSize: 14,
                    fontFamily: 'CustomFonts',
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: _processingProgress,
            backgroundColor: Colors.white12,
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.deepPurple),
            minHeight: 8,
          ),
        ],
      ),
    );
  }

  Widget _buildConversionControls() {
    final canConvert = _canConvert;

    final chainMsg = _chainSecondsLeft > 0
        ? 'Cooling down: $_chainNextRange starts in ${_chainSecondsLeft}s'
        : _isProcessing
            ? 'Auto-create is on: the remaining Quran ranges follow automatically'
            : _processingStatus;

    return Column(
      children: [
        if (_chainRunning) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.deepPurple.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.deepPurple),
            ),
            child: Row(
              children: [
                const Icon(Icons.autorenew, color: Colors.deepPurpleAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(chainMsg,
                      style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
                if (_chainSecondsLeft > 0) ...[
                  ElevatedButton(
                    onPressed: () => setState(() => _chainSkipWait = true),
                    child: const Text('Start now'),
                  ),
                  const SizedBox(width: 8),
                ],
                ElevatedButton(
                  onPressed: () => setState(() => _chainStopRequested = true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purple,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(_chainStopRequested
                      ? 'Stopping...'
                      : (_chainSecondsLeft > 0 ? 'Stop chain' : 'Stop after this one')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: () {
                if (_scrollController.hasClients) {
                  _scrollController.animateTo(
                    0,
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              icon: const Icon(Icons.vertical_align_top, size: 20),
              label: const Text('Top', style: TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyan.shade900,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: canConvert ? _startConversion : null,
                icon: const Icon(Icons.play_arrow, size: 24),
                label: const Text(
                  'Create Audiobook',
                  style: TextStyle(fontSize: 16),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  disabledBackgroundColor: Colors.grey[800],
                ),
              ),
            ),
            if (_isProcessing) ...[
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _chainStopRequested = true;
                    _isProcessing = false;
                    _processingStatus = 'Cancelled';
                  });
                },
                icon: const Icon(Icons.stop, size: 24),
                label: const Text(
                  'Cancel',
                  style: TextStyle(fontSize: 16),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 32),
                ),
              ),
            ],
            const SizedBox(width: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                textStyle: const TextStyle(fontSize: 16),
              ),
              child: const Text('Close'),
            ),
          ],
        ),
        if (_lastProcessingTime != null && !_isProcessing) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      children: [
                        TextSpan(
                          text: 'Last conversion completed in $_lastProcessingTime'
                              '${_lastOutputFilename != null ? '  $_lastOutputFilename' : ''}',
                        ),
                        if (_lastNextRanges()?.$2 != null)
                          TextSpan(
                            text: '   Next ${_lastNextRanges()!.$2}',
                            style: const TextStyle(color: Colors.greenAccent),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_chainSummary != null && !_chainRunning) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.deepPurple.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.deepPurple),
            ),
            child: SelectableText(
              _chainSummary!,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ),
        ],
      ],
    );
  }
}
