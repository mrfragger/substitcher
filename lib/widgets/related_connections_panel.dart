import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import '../quiz/connections_model.dart';
import '../quiz/daily_quiz_index.dart';
import '../quiz/harf_model.dart';
import '../quiz/root_hive_data.dart';
import '../quran/quran_index.dart';
import '../services/allah_highlighter.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PoolEntry {
  final int categoryIndex;
  final int itemIndex;
  final ConnectionItem item;
  _PoolEntry({
    required this.categoryIndex,
    required this.itemIndex,
    required this.item,
  });
  String get key => '$categoryIndex:$itemIndex';
}

class RelatedConnectionsPanel extends StatefulWidget {
  final bool isQuranLoaded;
  final Function(QuranVerseRef, int)? onVerseSelected;
  final Function(String ref)? onLoadTafsirRef;

  /// Called with a lemma when it's tapped in Root Hive (search Quran, WBW).
  final void Function(String lemma)? onSearchLemma;

  const RelatedConnectionsPanel({
    super.key,
    required this.isQuranLoaded,
    this.onVerseSelected,
    this.onLoadTafsirRef,
    this.onSearchLemma,
  });

  @override
  State<RelatedConnectionsPanel> createState() => _RelatedConnectionsPanelState();
}

class _RelatedConnectionsPanelState extends State<RelatedConnectionsPanel> {
  List<ConnectionsEntry> _entries = [];
  DateTime? _selectedDate;
  ConnectionsData? _data;
  ScrambleData? _scramble;
  HarfData? _harf;
  Set<int> _harfRevealed = {};
  RootHiveData? _rootHive;
  bool _loadingList = true;
  bool _loadingDay = false;

  final ItemScrollController _entryScrollController = ItemScrollController();
  final ScrollController _contentScrollController = ScrollController();
  final GlobalKey _verseCardKey = GlobalKey();

  String? _activeCategoryName;
  ConnectionItem? _activeItem;

  // --- connections game state ---
  Set<String> _solvedKeys = {};
  /// Saved progress per day, so the left list can mark completed days.
  final Map<String, Set<String>> _solvedByDate = {};
  List<_PoolEntry> _pool = [];
  Set<String> _wrongFlashKeys = {};

  /// Hides the English on unsolved matching and scramble bubbles. Saved
  /// across app restarts.
  bool _hideEnglish = false;
  static const String _hideEnglishKey = 'related_hide_english';

  // --- scramble game state ---
  int _scrambleSolvedCount = 0;
  List<int> _scramblePool = [];
  Set<int> _scrambleWrongFlash = {};

  @override
  void dispose() {
    _contentScrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadHideEnglish();
    _init();
  }

  Future<void> _loadHideEnglish() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _hideEnglish = prefs.getBool(_hideEnglishKey) ?? false);
  }

  Future<void> _toggleHideEnglish() async {
    setState(() => _hideEnglish = !_hideEnglish);
    final value = _hideEnglish;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hideEnglishKey, value);
  }

  bool get _scrambleGameActive =>
      _scramble != null &&
      _scramble!.words.isNotEmpty &&
      _scramble!.words.length == _scramble!.translations.length;

  Future<void> _init() async {
    final entries = await ConnectionsIndex.availableEntries();
    for (final e in entries) {
      _solvedByDate[_fmtDate(e.date)] = await ConnectionsGamePrefs.loadSolved(e.date);
    }
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loadingList = false;
    });
    if (entries.isEmpty) return;

    final lastDate = await ConnectionsPrefs.loadLastDate();
    final resumeEntry = lastDate != null
        ? entries.where((e) => _sameDay(e.date, lastDate)).firstOrNull
        : null;
    await _selectDate((resumeEntry ?? entries.first).date);
    _scrollToSelectedEntry();
  }

  void _scrollToSelectedEntry() {
    if (_selectedDate == null) return;
    final index = _entries.indexWhere((e) => _sameDay(e.date, _selectedDate!));
    if (index == -1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_entryScrollController.isAttached) {
        _entryScrollController.jumpTo(index: index);
      }
    });
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _selectDate(DateTime date) async {
    setState(() {
      _loadingDay = true;
      _selectedDate = date;
      _data = null;
      _scramble = null;
      _activeCategoryName = null;
      _activeItem = null;
      _solvedKeys = {};
      _pool = [];
      _wrongFlashKeys = {};
      _scrambleSolvedCount = 0;
      _scramblePool = [];
      _scrambleWrongFlash = {};
      _harfRevealed = {};
      _rootHive = null;
    });
    try {
      final dayJson = await DailyQuizIndex.loadDay(date);
      final data = ConnectionsData.tryParse(dayJson);
      final scramble = ScrambleData.tryParse(dayJson);
      final harf = HarfData.tryParse(dayJson);
      final rootHive = RootHiveData.tryParse(dayJson);
      if (!mounted) return;
      setState(() {
        _data = data;
        _scramble = scramble;
        _harf = harf;
        _rootHive = rootHive;
        _loadingDay = false;
      });
      if (data != null) {
        final solved = await ConnectionsGamePrefs.loadSolved(date);
        _initGame(data, solved);

        final saved = await ConnectionsSelectionPrefs.loadSelection(date);
        if (saved != null) {
          for (int c = 0; c < data.categories.length; c++) {
            final cat = data.categories[c];
            for (int i = 0; i < cat.items.length; i++) {
              final item = cat.items[i];
              if (item.ref == saved && solved.contains('$c:$i')) {
                if (mounted) {
                  setState(() {
                    _activeCategoryName = cat.name;
                    _activeItem = item;
                  });
                }
                break;
              }
            }
          }
        }
      }
      if (scramble != null &&
          scramble.words.isNotEmpty &&
          scramble.words.length == scramble.translations.length) {
        final solvedCount = await ScrambleGamePrefs.loadSolvedCount(date);
        _initScrambleGame(scramble, solvedCount.clamp(0, scramble.words.length));
      }
      await ConnectionsPrefs.saveLastDate(date);
      _scrollToSelectedEntry();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingDay = false);
    }
  }

  void _initGame(ConnectionsData data, Set<String> solved) {
    final pool = <_PoolEntry>[];
    for (int c = 0; c < data.categories.length; c++) {
      final cat = data.categories[c];
      for (int i = 0; i < cat.items.length; i++) {
        final key = '$c:$i';
        if (!solved.contains(key)) {
          pool.add(_PoolEntry(categoryIndex: c, itemIndex: i, item: cat.items[i]));
        }
      }
    }
    pool.shuffle();
    if (!mounted) return;
    setState(() {
      _solvedKeys = solved;
      _pool = pool;
    });
  }

  void _initScrambleGame(ScrambleData scramble, int solvedCount) {
    final pool = <int>[];
    for (int i = solvedCount; i < scramble.words.length; i++) {
      pool.add(i);
    }
    pool.shuffle();
    if (!mounted) return;
    setState(() {
      _scrambleSolvedCount = solvedCount;
      _scramblePool = pool;
      _scrambleWrongFlash = {};
    });
  }

  /// First category (in file order) that isn't fully solved yet. Null once
  /// every category is complete. Guessing is locked to this category —
  /// tapping a pool item from a different, not-yet-reached category always
  /// counts as wrong, even if it happens to be correct for its own category.
  int? get _activeCategoryIndex {
    if (_data == null) return null;
    for (int c = 0; c < _data!.categories.length; c++) {
      final cat = _data!.categories[c];
      final done = List.generate(cat.items.length, (i) => '$c:$i')
          .every(_solvedKeys.contains);
      if (!done) return c;
    }
    return null;
  }

  /// Category shown first: the furthest one with at least one placed term.
  /// A completed category so keeps the top spot until the next one gets its
  /// first correct answer.
  int _topCategoryFor(Set<String> solved, int count) {
    var top = 0;
    for (final key in solved) {
      final c = int.tryParse(key.split(':').first) ?? 0;
      if (c > top && c < count) top = c;
    }
    return top;
  }

  /// File order, rotated so the top category comes first and the completed
  /// ones wrap around to the bottom.
  List<int> _categoryOrderFor(Set<String> solved, int count) {
    final top = _topCategoryFor(solved, count);
    return List.generate(count, (i) => (top + i) % count);
  }

  void _guess(_PoolEntry entry) {
    final active = _activeCategoryIndex;
    if (active == null) return;

    if (entry.categoryIndex == active) {
      setState(() {
        _solvedKeys = {..._solvedKeys, entry.key};
        _pool = _pool.where((e) => e.key != entry.key).toList();
      });
      if (_selectedDate != null) {
        _solvedByDate[_fmtDate(_selectedDate!)] = _solvedKeys;
        ConnectionsGamePrefs.saveSolved(_selectedDate!, _solvedKeys);
      }
      // Open the verse for the term that was just placed.
      _showVerse(_data!.categories[active], entry.item);
    } else {
      setState(() => _wrongFlashKeys = {..._wrongFlashKeys, entry.key});
      Future.delayed(const Duration(milliseconds: 650), () {
        if (!mounted) return;
        setState(() {
          _wrongFlashKeys = {..._wrongFlashKeys}..remove(entry.key);
        });
      });
    }
  }

  /// Makes [item] the active term and brings its verse card into view.
  void _showVerse(ConnectionCategory cat, ConnectionItem item) {
    setState(() {
      _activeCategoryName = cat.name;
      _activeItem = item;
    });
    if (_selectedDate != null) {
      ConnectionsSelectionPrefs.saveSelection(_selectedDate!, item.ref);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToVerseCard());
  }

  /// For the top category, starts from the top of the list so its title and
  /// terms show too; otherwise from where the user is. Scrolls further only
  /// as needed, and a card taller than the view is aligned to its top.
  void _scrollToVerseCard() {
    if (!mounted || !_contentScrollController.hasClients) return;
    final box = _verseCardKey.currentContext?.findRenderObject();
    if (box == null) return;

    final viewport = RenderAbstractViewport.of(box);
    final showTop = viewport.getOffsetToReveal(box, 0).offset;
    final showBottom = viewport.getOffsetToReveal(box, 1).offset;
    final position = _contentScrollController.position;

    final inTopCategory =
        _data!.categories[_topCategoryFor(_solvedKeys, _data!.categories.length)]
            .items
            .contains(_activeItem);
    var target = inTopCategory ? position.minScrollExtent : position.pixels;
    if (target < showBottom) target = math.min(showBottom, showTop);
    if (target > showTop) target = showTop;
    target = target.clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
    if (target == position.pixels) return;

    _contentScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _guessScramble(int wordIndex) {
    if (!_scrambleGameActive) return;
    if (wordIndex == _scrambleSolvedCount) {
      setState(() {
        _scrambleSolvedCount++;
        _scramblePool = _scramblePool.where((i) => i != wordIndex).toList();
      });
      if (_selectedDate != null) {
        ScrambleGamePrefs.saveSolvedCount(_selectedDate!, _scrambleSolvedCount);
      }
    } else {
      setState(() => _scrambleWrongFlash = {..._scrambleWrongFlash, wordIndex});
      Future.delayed(const Duration(milliseconds: 650), () {
        if (!mounted) return;
        setState(() {
          _scrambleWrongFlash = {..._scrambleWrongFlash}..remove(wordIndex);
        });
      });
    }
  }

  void _resetGame() {
    if (_data != null) {
      setState(() {
        _solvedKeys = {};
        _activeCategoryName = null;
        _activeItem = null;
        _wrongFlashKeys = {};
      });
      _initGame(_data!, {});
      if (_selectedDate != null) {
        _solvedByDate[_fmtDate(_selectedDate!)] = {};
        ConnectionsGamePrefs.clearSolved(_selectedDate!);
        ConnectionsSelectionPrefs.saveSelection(_selectedDate!, '');
      }
    }
    if (_scrambleGameActive) {
      _initScrambleGame(_scramble!, 0);
      if (_selectedDate != null) {
        ScrambleGamePrefs.clearSolvedCount(_selectedDate!);
      }
    }
  }

  void _solveAll() {
    if (_data != null) {
      final allKeys = <String>{};
      for (int c = 0; c < _data!.categories.length; c++) {
        for (int i = 0; i < _data!.categories[c].items.length; i++) {
          allKeys.add('$c:$i');
        }
      }
      setState(() {
        _solvedKeys = allKeys;
        _pool = [];
        _wrongFlashKeys = {};
      });
      if (_selectedDate != null) {
        _solvedByDate[_fmtDate(_selectedDate!)] = _solvedKeys;
        ConnectionsGamePrefs.saveSolved(_selectedDate!, _solvedKeys);
      }
    }
    if (_scrambleGameActive) {
      setState(() {
        _scrambleSolvedCount = _scramble!.words.length;
        _scramblePool = [];
        _scrambleWrongFlash = {};
      });
      if (_selectedDate != null) {
        ScrambleGamePrefs.saveSolvedCount(_selectedDate!, _scrambleSolvedCount);
      }
    }
  }

  String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _playRef(String? ref) {
    if (ref == null || ref.isEmpty) return;
    if (widget.onVerseSelected == null || !widget.isQuranLoaded) return;
    final m = RegExp(r'(\d+):(\d+)(?:-(\d+))?').firstMatch(ref);
    if (m == null) return;
    final surah = int.parse(m.group(1)!);
    final fromAyah = int.parse(m.group(2)!);
    final toAyah = m.group(3) != null ? int.parse(m.group(3)!) : fromAyah;
    widget.onVerseSelected!(
      QuranVerseRef(surah: surah, fromAyah: fromAyah, toAyah: toAyah, isFullSurah: false),
      0,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingList) {
      return const Center(child: CircularProgressIndicator(color: Colors.deepPurple));
    }
    if (_entries.isEmpty) {
      return const Center(
        child: Text('No related-words puzzles found', style: TextStyle(color: Colors.white38)),
      );
    }
    return Row(
      children: [
        SizedBox(width: 340, child: _buildEntryList()),
        Container(width: 1, color: Colors.white12),
        Expanded(
          child: _loadingDay
              ? const Center(child: CircularProgressIndicator(color: Colors.deepPurple))
              : _data == null
                  ? const Center(
                      child: Text('No related-words puzzle for this day',
                          style: TextStyle(color: Colors.white38)))
                  : _buildContent(),
        ),
      ],
    );
  }

  Color _colorForName(String colorName) {
    switch (colorName) {
      case 'yellow':
        return Colors.amber;
      case 'green':
        return Colors.greenAccent;
      case 'blue':
        return Colors.lightBlueAccent;
      case 'purple':
        return const Color(0xFFCB93F5);
      default:
        return Colors.white70;
    }
  }

  Widget _buildEntryList() {
    return ScrollablePositionedList.builder(
      itemScrollController: _entryScrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _entries.length,
      itemBuilder: (context, i) {
        final e = _entries[i];
        final isSelected = _selectedDate != null && _sameDay(e.date, _selectedDate!);
        // A completed day gets a red date and its last (pink) category on top.
        final solved = _solvedByDate[_fmtDate(e.date)] ?? const <String>{};
        final isCompleted = e.termCount > 0 && solved.length >= e.termCount;
        return InkWell(
          onTap: () => _selectDate(e.date),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: isSelected ? Colors.deepPurple.withAlpha(60) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _fmtDate(e.date),
                  style: TextStyle(
                    color: isCompleted
                        ? Colors.redAccent
                        : (isSelected ? Colors.white : Colors.white38),
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                const SizedBox(height: 4),
                for (final c in _categoryOrderFor(
                    isCompleted ? solved : const {}, e.categories.length)) ...[
                  Text(
                    e.categories[c].name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _colorForName(e.categories[c].colorName),
                      fontSize: 12,
                      height: 1.15,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                if (e.rootDisplay != null && e.rootDisplay!.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(
                        e.rootDisplay!,
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontSize: 16,
                          fontFamily: 'Amiri Quran',
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadTafsirPrompt() {
    return Tooltip(
      message: 'Load a Quran Verse by Verse audiobook to navigate to this verse',
      preferBelow: true,
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(
        Icons.info_outline,
        size: 14,
        color: Colors.white70,
      ),
    );
  }

  Widget _buildContent() {
    final data = _data!;
    final connectionsUnsolved = _pool.isNotEmpty;
    final scrambleUnsolved =
        _scrambleGameActive && _scrambleSolvedCount < _scramble!.words.length;
    final connectionsProgress = _solvedKeys.isNotEmpty;
    final scrambleProgress = _scrambleGameActive && _scrambleSolvedCount > 0;

    return ListView(
      controller: _contentScrollController,
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text('Match each term to its category',
                  style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            if (connectionsUnsolved || scrambleUnsolved)
              IconButton(
                onPressed: _toggleHideEnglish,
                tooltip: _hideEnglish ? 'Show English' : 'Hide English',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _hideEnglish ? Icons.subtitles : Icons.subtitles_off,
                  size: 18,
                  color: _hideEnglish ? Colors.lightBlueAccent : Colors.white54,
                ),
              ),
            if (connectionsUnsolved || scrambleUnsolved)
              TextButton.icon(
                onPressed: _solveAll,
                icon: const Icon(Icons.visibility, size: 16, color: Colors.white54),
                label: const Text('Solve', style: TextStyle(color: Colors.white54, fontSize: 12)),
              ),
            if (connectionsProgress || scrambleProgress)
              TextButton.icon(
                onPressed: _resetGame,
                icon: const Icon(Icons.refresh, size: 16, color: Colors.white54),
                label: const Text('Reset', style: TextStyle(color: Colors.white54, fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (connectionsUnsolved) _buildPool(),
        for (final c in _categoryOrderFor(_solvedKeys, data.categories.length))
          _buildCategorySlot(c, data.categories[c]),
        if (_scramble != null) _buildScrambleCard(_scramble!),
        if (_rootHive != null) _buildRootHiveCard(_rootHive!),
        if (_harf != null)
          ..._harf!.items.asMap().entries.map(
            (e) => _buildHarfCard(e.value, e.key),
          ),
      ],
    );
  }

  Widget _buildCategorySlot(int index, ConnectionCategory cat) {
    final solvedItems = <ConnectionItem>[];
    for (int i = 0; i < cat.items.length; i++) {
      if (_solvedKeys.contains('$index:$i')) solvedItems.add(cat.items[i]);
    }
    final isFullySolved = solvedItems.length == cat.items.length;
    final isActive = _activeCategoryIndex == index;

    if (!isFullySolved && !isActive) {
      // Locked — not reached yet, no spoilers.
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(8),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_outline, size: 16, color: Colors.white24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(cat.nameEn,
                  style: const TextStyle(color: Colors.white24, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
    }

    final canNavigate = widget.isQuranLoaded && widget.onVerseSelected != null;
    final isActiveCategoryForVerse = _activeCategoryName == cat.name;
    final activeItemHere = isActiveCategoryForVerse ? _activeItem : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cat.color.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: cat.color.withAlpha(isFullySolved ? 120 : 200),
          width: isFullySolved ? 1 : 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(cat.name,
                style: TextStyle(color: cat.color, fontWeight: FontWeight.bold, fontSize: 15)),
          ),
          const SizedBox(height: 2),
          Text(cat.nameEn,
              style: TextStyle(color: cat.color, fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 12),
          if (solvedItems.isEmpty)
            Text(
              'Find the ${cat.items.length} matching terms above',
              style: TextStyle(color: cat.color.withAlpha(150), fontSize: 12, fontStyle: FontStyle.italic),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.start,
              children: solvedItems.map((item) {
                final isSelected = activeItemHere == item;
                return _buildItemColumn(cat, item, isSelected, canNavigate);
              }).toList(),
            ),
          if (activeItemHere != null) ...[
            const SizedBox(height: 12),
            KeyedSubtree(
              key: _verseCardKey,
              child: _buildVerseCard(activeItemHere, canNavigate),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPool() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.start,
        children: _pool.map((entry) => _buildPoolItem(entry)).toList(),
      ),
    );
  }

  Widget _buildPoolItem(_PoolEntry entry) {
    final isWrong = _wrongFlashKeys.contains(entry.key);
    final color = isWrong ? Colors.redAccent : Colors.white70;
    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(entry.item.ar,
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontSize: 24)),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => _guess(entry),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isWrong ? Colors.redAccent.withAlpha(40) : Colors.white.withAlpha(20),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: isWrong ? Colors.redAccent : Colors.white38),
              ),
              // Transparent text keeps the bubble exactly the same size.
              child: Text(entry.item.en,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: _hideEnglish ? Colors.transparent : color,
                      fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemColumn(
      ConnectionCategory cat, ConnectionItem item, bool isSelected, bool canNavigate) {
    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(item.ar,
                textAlign: TextAlign.center,
                style: TextStyle(color: cat.color, fontSize: 24)),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => _showVerse(cat, item),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? cat.color.withAlpha(70) : cat.color.withAlpha(25),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: cat.color.withAlpha(isSelected ? 255 : 140),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Text(item.en,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cat.color,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  )),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerseCard(ConnectionItem item, bool canNavigate) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text.rich(
              TextSpan(
                children: AllahHighlighter.spans(
                  item.verseArabic,
                  const TextStyle(color: Colors.white, fontSize: 15, height: 1.5),
                  isArabic: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: AllahHighlighter.spans(
                item.verseEn,
                const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: canNavigate
                ? () => _playRef(item.ref)
                : (widget.onLoadTafsirRef != null
                    ? () => widget.onLoadTafsirRef!(item.ref)
                    : null),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canNavigate) ...[
                  const Icon(
                    Icons.play_circle_outline,
                    size: 14,
                    color: Colors.lightBlueAccent,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(item.ref,
                    style: TextStyle(
                      color: canNavigate
                          ? Colors.lightBlueAccent
                          : (widget.onLoadTafsirRef != null
                              ? Colors.amber
                              : Colors.white38),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    )),
                if (!canNavigate) ...[
                  const SizedBox(width: 6),
                  _buildLoadTafsirPrompt(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScrambleCard(ScrambleData scramble) {
    const orange = Colors.orange;
    final gameActive = _scrambleGameActive;
    final isComplete = !gameActive || _scrambleSolvedCount >= scramble.words.length;

    final canNavigate = widget.isQuranLoaded &&
        widget.onVerseSelected != null &&
        scramble.verseRef != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: orange.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: orange.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: orange.withAlpha(25),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: orange.withAlpha(140)),
            ),
            child: Text(scramble.hint, style: const TextStyle(color: orange, fontSize: 16)),
          ),
          const SizedBox(height: 12),
          if (gameActive) ...[
            if (_scrambleSolvedCount > 0) ...[
              Directionality(
                textDirection: TextDirection.rtl,
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.start,
                    spacing: 16,
                    runSpacing: 12,
                    children: List.generate(
                      _scrambleSolvedCount,
                      (i) => _buildScrambleWordColumn(scramble, i, solved: true),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!isComplete) ...[
              Text(
                'Tap the words in order (${_scrambleSolvedCount + 1} of ${scramble.words.length})',
                style: TextStyle(color: orange.withAlpha(180), fontSize: 12, fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.rtl,
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.start,
                    spacing: 16,
                    runSpacing: 12,
                    children: _scramblePool
                        .map((i) => _buildScrambleWordColumn(scramble, i, solved: false))
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ],
          if (isComplete) ...[
            const SizedBox(height: 4),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text.rich(
                TextSpan(
                  children: AllahHighlighter.spans(
                    scramble.arabic,
                    const TextStyle(color: Colors.white, fontSize: 16, height: 1.6),
                    isArabic: true,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                children: AllahHighlighter.spans(
                  scramble.verseEn,
                  const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(scramble.reference,
                style: const TextStyle(color: orange, fontSize: 12, fontWeight: FontWeight.bold)),
            if (scramble.verseRef != null) ...[
              const SizedBox(height: 2),
              GestureDetector(
                onTap: canNavigate
                    ? () => _playRef(scramble.verseRef)
                    : (widget.onLoadTafsirRef != null
                        ? () => widget.onLoadTafsirRef!(scramble.verseRef!)
                        : null),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canNavigate) ...[
                      const Icon(
                        Icons.play_circle_outline,
                        size: 14,
                        color: Colors.lightBlueAccent,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(scramble.verseRef!,
                        style: TextStyle(
                          color: canNavigate
                              ? Colors.lightBlueAccent
                              : (widget.onLoadTafsirRef != null
                                  ? Colors.amber
                                  : Colors.white38),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        )),
                    if (!canNavigate) ...[
                      const SizedBox(width: 6),
                      _buildLoadTafsirPrompt(),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildScrambleWordColumn(ScrambleData scramble, int wordIndex, {required bool solved}) {
    const orange = Colors.orange;
    final isWrong = _scrambleWrongFlash.contains(wordIndex);
    final color = isWrong ? Colors.redAccent : (solved ? orange : Colors.white70);
    return IntrinsicWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(scramble.words[wordIndex],
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontSize: 32)),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: solved ? null : () => _guessScramble(wordIndex),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isWrong
                    ? Colors.redAccent.withAlpha(40)
                    : (solved ? orange.withAlpha(25) : Colors.white.withAlpha(20)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isWrong
                      ? Colors.redAccent
                      : (solved ? orange.withAlpha(140) : Colors.white38),
                ),
              ),
              child: Text(scramble.translations[wordIndex],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: _hideEnglish && !solved ? Colors.transparent : color,
                      fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHarfCard(HarfItem harf, int index) {
    final pillColor = Colors.deepPurple;
    final revealed = _harfRevealed.contains(index);

    final match = RootHighlighter.findMatch(
      harf.arabicVerse,
      harf.word,
      override: harf.matchOverride,
    );
    final ref = harf.verseRef;
    final canNavigate =
        widget.isQuranLoaded && widget.onVerseSelected != null && ref != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pillColor.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: pillColor.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: pillColor.withAlpha(40),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: pillColor.withAlpha(160)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    harf.display,
                    style: TextStyle(
                      color: Colors.purple.shade300,
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  harf.hint,
                  style: TextStyle(color: Colors.purple.shade100, fontSize: 14, height: 1.3),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    harf.word,
                    style: TextStyle(
                      color: Colors.purple.shade100,
                      fontSize: 40,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    if (revealed) {
                      _harfRevealed = {..._harfRevealed}..remove(index);
                    } else {
                      _harfRevealed = {..._harfRevealed, index};
                    }
                  });
                  if (!revealed) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted || !_contentScrollController.hasClients) return;
                      _contentScrollController.animateTo(
                        _contentScrollController.position.maxScrollExtent,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    });
                  }
                },
                icon: Icon(
                  revealed ? Icons.visibility_off : Icons.visibility,
                  size: 16,
                  color: Colors.purple.shade200,
                ),
                label: Text(
                  revealed ? 'Hide' : 'Highlight',
                  style: TextStyle(color: Colors.purple.shade200, fontSize: 12),
                ),
              ),
            ],
          ),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text.rich(
              TextSpan(
                children: _buildVerseSpans(
                  harf.arabicVerse,
                  match,
                  Colors.purple.shade100,
                  revealed: revealed,
                ),
              ),
              style: const TextStyle(fontSize: 40, height: 1.7),
            ),
          ),
          if (match != null && revealed) ...[
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text.rich(
                TextSpan(children: _buildWordBreakdownSpans(match, Colors.purple.shade300)),
                style: const TextStyle(fontSize: 44, height: 1.3),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              children: AllahHighlighter.spans(
                harf.verse,
                const TextStyle(color: Colors.white70, fontSize: 16, height: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (ref != null)
            GestureDetector(
              onTap: canNavigate
                  ? () => _playRef(ref)
                  : (widget.onLoadTafsirRef != null
                      ? () => widget.onLoadTafsirRef!(ref)
                      : null),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canNavigate) ...[
                    const Icon(Icons.play_circle_outline, size: 14, color: Colors.lightBlueAccent),
                    const SizedBox(width: 4),
                  ],
                  Text(ref,
                      style: TextStyle(
                        color: canNavigate
                            ? Colors.lightBlueAccent
                            : (widget.onLoadTafsirRef != null ? Colors.amber : Colors.white38),
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      )),
                  if (!canNavigate) ...[
                    const SizedBox(width: 6),
                    _buildLoadTafsirPrompt(),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The Arabic verse with the same highlighting as the other cards, plus the
  /// matched word in purple once revealed.
  List<InlineSpan> _buildVerseSpans(String verse, WordMatch? match, Color highlight, {required bool revealed}) {
    const base = TextStyle(color: Colors.white, fontSize: 40, height: 1.7);
    List<InlineSpan> plain(String text) =>
        [...AllahHighlighter.spans(text, base, isArabic: true)];

    if (match == null || !revealed) return plain(verse);
    return [
      ...plain(verse.substring(0, match.wordStart)),
      TextSpan(
        text: verse.substring(match.wordStart, match.wordEnd),
        style: TextStyle(
          color: Colors.purple.shade500,
          fontWeight: FontWeight.bold,
        ),
      ),
      ...plain(verse.substring(match.wordEnd)),
    ];
  }

  List<InlineSpan> _buildWordBreakdownSpans(WordMatch match, Color rootColor) {
    final w = match.word;
    return [
      TextSpan(text: w.substring(0, match.rootStartInWord), style: const TextStyle(color: Colors.white38)),
      TextSpan(
        text: w.substring(match.rootStartInWord, match.rootEndInWord),
        style: TextStyle(color: rootColor, fontWeight: FontWeight.w900),
      ),
      TextSpan(text: w.substring(match.rootEndInWord), style: const TextStyle(color: Colors.white38)),
    ];
  }

  // ---------------- Root Hive (display only) ----------------

  static const Color _hive = Colors.redAccent;
  static const Color _hiveLight = Color(0xFFFF8A80); // redAccent.shade100

  // Same palette as the List panel's POS chips.
  Color _hivePosColor(String type) {
    switch (type) {
      case 'noun':
        return const Color(0xFFCB93F5);
      case 'verb':
        return Colors.amber;
      case 'particle':
        return Colors.grey[300]!;
      case 'adjective':
        return Colors.brown[300]!;
      case 'proper noun':
        return Colors.lightGreenAccent;
      default:
        return Colors.lightBlueAccent;
    }
  }

  // Verb forms I–X reuse the same palette, in the same order.
  Color _hiveFormColor(int form) {
    const colors = <Color>[
      Color(0xFFCB93F5), // I
      Colors.amber, // II
      Color(0xFFE0E0E0), // III
      Color(0xFFA1887F), // IV
      Colors.lightGreenAccent, // V
      Colors.lightBlueAccent, // VI
      Colors.orangeAccent, // VII
      Colors.tealAccent, // VIII
      Colors.pinkAccent, // IX
      Colors.indigoAccent, // X
    ];
    return colors[(form - 1).clamp(0, colors.length - 1)];
  }

  static const Map<int, String> _formNames = {
    1: 'I', 2: 'II', 3: 'III', 4: 'IV', 5: 'V',
    6: 'VI', 7: 'VII', 8: 'VIII', 9: 'IX', 10: 'X',
  };

  Widget _buildRootHiveCard(RootHiveData hive) {
    final family = hive.familyWords;
    final others = hive.otherWords;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _hive.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _hive.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Root Hive',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            '7 letters, one in center. Every Quranic word below can be made '
            'from them.',
            style: TextStyle(color: _hive.withAlpha(180), fontSize: 12),
          ),
          const SizedBox(height: 14),
          _buildHiveRootBox(hive),
          if (family.isNotEmpty) ...[
            const SizedBox(height: 18),
            _hiveTitle('Words from the root'),
            const SizedBox(height: 8),
            _hiveGrid(
              [for (final w in family) ...w.senses],
              highlight: true,
            ),
          ],
          if (others.isNotEmpty) ...[
            const SizedBox(height: 18),
            _hiveTitle('Other words in the hive'),
            const SizedBox(height: 8),
            _hiveGrid([for (final w in others) ...w.senses]),
          ],
          if (hive.otherFamily.isNotEmpty) ...[
            const SizedBox(height: 18),
            _hiveTitle(
              'More from '
              '${hive.root.letters.replaceAll(' ', '').split('').join(' ')}'
              ' in the Quran',
            ),
            const SizedBox(height: 4),
            const Text(
              "These can't be spelled with today's letters, but they share "
              'the same root.',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 8),
            _hiveGrid(hive.otherFamily),
          ],
        ],
      ),
    );
  }

  /// Even grid: each row is as tall as its tallest card, and cards in a row
  /// stretch to match, so uneven content never leaves a ragged grid.
  Widget _hiveGrid(List<RootHiveSense> senses, {bool highlight = false}) {
    return LayoutBuilder(builder: (context, c) {
      const gap = 10.0;
      final cols = c.maxWidth >= 420 ? 2 : 1;
      final rows = <Widget>[];
      for (int i = 0; i < senses.length; i += cols) {
        final cells = <Widget>[];
        for (int k = 0; k < cols; k++) {
          if (k > 0) cells.add(const SizedBox(width: gap));
          final idx = i + k;
          cells.add(Expanded(
            child: idx < senses.length
                ? _buildHiveLemmaCard(senses[idx], highlight: highlight)
                : const SizedBox.shrink(),
          ));
        }
        if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
        rows.add(IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cells,
          ),
        ));
      }
      return Column(children: rows);
    });
  }

  Widget _buildHiveLemmaCard(RootHiveSense s, {bool highlight = false}) {
    final canSearch = widget.onSearchLemma != null;
    final hasForm = s.form != null && _formNames[s.form] != null;

    return _hiveInnerCard(
      highlight: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: gloss + alt
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.gloss,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                    if (s.alt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(s.alt.join('; '),
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Right: root + lemma
              Flexible(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(s.root,
                          style: TextStyle(
                              color: _hiveLight,
                              fontSize: 28,
                              height: 1.5,
                              fontFamily: 'Amiri Quran')),
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: canSearch
                          ? () => widget.onSearchLemma!(s.lemma)
                          : null,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(s.lemma,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 50,
                                height: 1.7,
                                fontFamily: 'Amiri Quran',
                              )),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Spacer(),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Bottom left: form (if any) above type
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasForm) ...[
                    _hiveChip('form ${_formNames[s.form]!.toLowerCase()}',
                        _hiveFormColor(s.form!)),
                    const SizedBox(height: 6),
                  ],
                  _hiveChip(s.type.toLowerCase(), _hivePosColor(s.type)),
                ],
              ),
              const Spacer(),
              // Bottom right: count + ref
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${s.count}x',
                        style: const TextStyle(
                            color: Colors.cyan, fontSize: 13)),
                    if (s.ref.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      _buildHiveRefLink(s.ref),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hiveTitle(String text) => Text(text,
      style: TextStyle(
          color: _hiveLight, fontSize: 14, fontWeight: FontWeight.bold));

  /// Small tag in the same style as the List panel's noun/verb chips.
  Widget _hiveChip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(35),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: color.withAlpha(140)),
        ),
        child: Text(text,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            )),
      );

  Widget _hiveInnerCard({required Widget child, bool highlight = false}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(8),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlight ? _hive.withAlpha(180) : Colors.white12,
            width: highlight ? 1.5 : 1,
          ),
        ),
        child: child,
      );

      /// Honeycomb: center letter with the six outer letters around it.
      /// Letters that belong to the featured root are brighter.
      Widget _buildHiveLetters(RootHiveData hive) {
        const w = 60.0;
        final h = w * 0.8660254; // flat-top hexagon height
        const g = 1.06; // small gap between hexagons
        final dx = 0.75 * w * g;
        final dy = h * g;
        final totalW = 2 * dx + w;
        final totalH = 2 * dy + h;
        final cx = totalW / 2;
        final cy = totalH / 2;

        Widget hex(String ch, double ox, double oy, {bool center = false}) {
          final inRoot = hive.root.letters.contains(ch);
          final fill = center
              ? Colors.amber.shade700 // dark yellow
              : (inRoot ? Colors.amber.withAlpha(110) : Colors.white.withAlpha(14));
          final stroke = center
              ? Colors.amber.shade700
              : (inRoot ? Colors.amber : Colors.white24);
          final textColor = center
              ? Colors.black87
              : (inRoot ? Colors.amber.shade200 : Colors.white70);
          return Positioned(
            left: cx + ox - w / 2,
            top: cy + oy - h / 2,
            width: w,
            height: h,
            child: CustomPaint(
              painter: _HexPainter(fill: fill, stroke: stroke),
              child: FutureBuilder<Offset>(
                future: _inkCenters.putIfAbsent(ch, () => _measureInkCenter(ch)),
                builder: (context, snap) {
                  final inkCenter = snap.data;
                  if (inkCenter == null) return const SizedBox.shrink();
                  return Semantics(
                    label: ch,
                    child: CustomPaint(
                      painter: _LetterPainter(
                          letter: ch, color: textColor, inkCenter: inkCenter),
                    ),
                  );
                },
              ),
            ),
          );
        }

    // top, upper-right, lower-right, bottom, lower-left, upper-left
    final ring = <Offset>[
      Offset(0, -dy),
      Offset(dx, -dy / 2),
      Offset(dx, dy / 2),
      Offset(0, dy),
      Offset(-dx, dy / 2),
      Offset(-dx, -dy / 2),
    ];

    return Column(
      children: [
        SizedBox(
          width: totalW,
          height: totalH,
          child: Stack(
            children: [
              for (int i = 0; i < hive.outer.length && i < ring.length; i++)
                hex(hive.outer[i], ring[i].dx, ring[i].dy),
              hex(hive.center, 0, 0, center: true),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Text('Dark = center letter  •  yellow = letters of the root',
              style: TextStyle(fontSize: 11, color: Colors.white38)),
      ],
    );
  }

  Widget _buildHiveRootBox(RootHiveData hive) {
    final r = hive.root;
    return _hiveInnerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Featured root',
              style: TextStyle(color: Colors.white38, fontSize: 12)),
          const SizedBox(height: 10),
          Center(child: _buildHiveLetters(hive)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 24,
                  runSpacing: 28,
                  children: [
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(r.display,
                          style: TextStyle(
                              color: _hiveLight,
                              fontSize: 55,
                              height: 1.5,
                              fontFamily: 'Amiri Quran')),
                    ),
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(r.letters,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 55,
                              height: 1.5,
                              fontFamily: 'Amiri Quran')),
                    ),
                    Text(r.translit,
                        style: const TextStyle(
                            color: Colors.amber, fontSize: 13)),
                  ],
                ),
              ),
              Text('${r.occurrences}x',
                  style: const TextStyle(color: Colors.cyan, fontSize: 13)),
            ],
          ),
          // Amiri Quran's deep tails paint below the line box, so leave room.
          const SizedBox(height: 28),
          Text(r.meaning,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 13, height: 1.4)),
          const SizedBox(height: 8),
          Text('${r.lemmaCount} word forms',
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ],
      ),
    );
  }

  /// Same ref link behaviour as the harf / scramble cards:
  /// blue + play icon when audio is loaded, amber when it can load a tafsir,
  /// grey otherwise (with the info tooltip).
  Widget _buildHiveRefLink(String ref) {
    final canNavigate = widget.isQuranLoaded && widget.onVerseSelected != null;
    return GestureDetector(
      onTap: canNavigate
          ? () => _playRef(ref)
          : (widget.onLoadTafsirRef != null
              ? () => widget.onLoadTafsirRef!(ref)
              : null),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canNavigate) ...[
            const Icon(Icons.play_circle_outline,
                size: 14, color: Colors.lightBlueAccent),
            const SizedBox(width: 4),
          ],
          Text(ref,
              style: TextStyle(
                color: canNavigate
                    ? Colors.lightBlueAccent
                    : (widget.onLoadTafsirRef != null
                        ? Colors.amber
                        : Colors.white38),
                fontSize: 14,
                fontWeight: FontWeight.bold,
              )),
          if (!canNavigate) ...[
            const SizedBox(width: 6),
            _buildLoadTafsirPrompt(),
          ],
        ],
      ),
    );
  }
}

// ---------------- Centred hive letters ----------------
//
// Arabic letters sit at very different heights around the baseline, so
// centring the text box leaves tails hanging out of the hexagon. Instead,
// measure each letter's visible pixels and centre those.

TextPainter _layoutHiveLetter(String letter, Color color) => TextPainter(
      text: TextSpan(
        text: letter,
        style: TextStyle(fontSize: 30, fontFamily: 'Amiri Quran', color: color),
      ),
      textDirection: TextDirection.rtl,
    )..layout();

/// One measurement per letter, reused across days and rebuilds.
final Map<String, Future<Offset>> _inkCenters = {};

/// Centre of the letter's visible shape, measured from where it is painted.
Future<Offset> _measureInkCenter(String letter) async {
  const pad = 60.0; // room for tails that paint outside the text box
  final text = _layoutHiveLetter(letter, Colors.white);
  final boxCenter = Offset(text.width / 2, text.height / 2);
  final width = (text.width + pad * 2).ceil();
  final height = (text.height + pad * 2).ceil();

  final recorder = ui.PictureRecorder();
  text.paint(Canvas(recorder), const Offset(pad, pad));
  text.dispose();
  final picture = recorder.endRecording();

  try {
    final image = await picture.toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (bytes == null) return boxCenter;

    var left = width, top = height, right = -1, bottom = -1;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        if (bytes.getUint8((y * width + x) * 4 + 3) > 32) {
          left = math.min(left, x);
          right = math.max(right, x);
          top = math.min(top, y);
          bottom = math.max(bottom, y);
        }
      }
    }
    if (right < 0) return boxCenter;
    return Offset((left + right + 1) / 2 - pad, (top + bottom + 1) / 2 - pad);
  } catch (_) {
    return boxCenter;
  } finally {
    picture.dispose();
  }
}

class _LetterPainter extends CustomPainter {
  final String letter;
  final Color color;
  final Offset inkCenter;
  const _LetterPainter({
    required this.letter,
    required this.color,
    required this.inkCenter,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final text = _layoutHiveLetter(letter, color);
    text.paint(canvas, size.center(Offset.zero) - inkCenter);
    text.dispose();
  }

  @override
  bool shouldRepaint(_LetterPainter old) =>
      old.letter != letter || old.color != color || old.inkCenter != inkCenter;
}

/// Flat-top hexagon, same shape as the Root Hive game board.
class _HexPainter extends CustomPainter {
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  const _HexPainter({
    required this.fill,
    required this.stroke,
    this.strokeWidth = 1.5,
  });

  Path _path(Size s) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(w * 0.25, 0)
      ..lineTo(w * 0.75, 0)
      ..lineTo(w, h / 2)
      ..lineTo(w * 0.75, h)
      ..lineTo(w * 0.25, h)
      ..lineTo(0, h / 2)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = _path(size);
    canvas.drawPath(p, Paint()..color = fill);
    canvas.drawPath(
      p,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_HexPainter old) =>
      old.fill != fill || old.stroke != stroke || old.strokeWidth != strokeWidth;
}
