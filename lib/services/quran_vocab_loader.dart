import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/quran_lemma.dart';
import '../models/root_card.dart';

class QuranVocabData {
  final List<QuranLemma> lemmas;
  final Map<String, RootCard> roots;

  /// lemma id -> language code -> gloss
  final Map<int, Map<String, String>> glosses;

  const QuranVocabData({
    required this.lemmas,
    required this.roots,
    this.glosses = const {},
  });

  /// Gloss in [code], or English if that language is missing.
  String glossFor(QuranLemma lemma, String code) {
    final text = glosses[lemma.id]?[code] ?? '';
    return text.isNotEmpty ? text : lemma.en;
  }

  RootCard? rootFor(QuranLemma lemma) {
    if (lemma.root == null) return null;
    return roots[lemma.root];
  }
}

class QuranVocabLoader {
  static const _vocabPath = 'assets/quranroots/vocab.json';
  static const _rootsPath = 'assets/quranroots/roots.json';

  static QuranVocabData? _cached;
  static Future<QuranVocabData>? _inflight;

  static int cachedLemmaCount = 0;

  static Future<QuranVocabData> load() {
    if (_cached != null) return Future.value(_cached);
    return _inflight ??= _load();
  }

  static Future<QuranVocabData> _load() async {
    final results = await Future.wait([
      rootBundle.loadString(_vocabPath),
      rootBundle.loadString(_rootsPath),
    ]);

    final lemmasJson = jsonDecode(results[0]) as List;
    final rootsJson = jsonDecode(results[1]) as Map<String, dynamic>;

    final lemmas = <QuranLemma>[];
    final glosses = <int, Map<String, String>>{};
    for (final j in lemmasJson.cast<Map<String, dynamic>>()) {
      final lemma = QuranLemma.fromJson(j);
      lemmas.add(lemma);
      glosses[lemma.id] = _readGlosses(j);
    }

    final roots = rootsJson.map(
      (key, value) => MapEntry(
        key,
        RootCard.fromJson(value as Map<String, dynamic>),
      ),
    );

    final data =
        QuranVocabData(lemmas: lemmas, roots: roots, glosses: glosses);
    _cached = data;
    cachedLemmaCount = lemmas.length;
    return data;
  }

  /// The language keys may sit directly on the lemma or in a nested object.
  static Map<String, String> _readGlosses(Map<String, dynamic> json) {
    var source = json;
    if (!json.containsKey('en')) {
      for (final value in json.values) {
        if (value is Map<String, dynamic> && value.containsKey('en')) {
          source = value;
          break;
        }
      }
    }
    return {
      for (final entry in source.entries)
        if (entry.value is String) entry.key: entry.value as String,
    };
  }
}
