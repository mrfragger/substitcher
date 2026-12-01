import '../models/font_category.dart';

class FontDatabase {
  static final Map<String, FontMetadata> _fonts = {

    // ==================== free/ligatures/Gluk ====================
    'FoglihtenNo07': FontMetadata(fontName: 'FoglihtenNo07', mainCategory: FontCategory.free, subCategories: [FontCategory.ligatures], studio: FontCategory.gluk),
    'Galberik': FontMetadata(fontName: 'Galberik', mainCategory: FontCategory.free, subCategories: [FontCategory.ligatures], studio: FontCategory.gluk),
    'QumpellkaNo12': FontMetadata(fontName: 'QumpellkaNo12', mainCategory: FontCategory.free, subCategories: [FontCategory.ligatures], studio: FontCategory.gluk),
    'ZnikomitNo24': FontMetadata(fontName: 'ZnikomitNo24', mainCategory: FontCategory.free, subCategories: [FontCategory.ligatures], studio: FontCategory.gluk),

    // ==================== free/Various ====================
    'Audiowide': FontMetadata(fontName: 'Audiowide', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Basenji': FontMetadata(fontName: 'Basenji', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Coaster Black': FontMetadata(fontName: 'Coaster Black', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Devinne Swash': FontMetadata(fontName: 'Devinne Swash', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Glf-Cikutra': FontMetadata(fontName: 'Glf-Cikutra', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Junegull': FontMetadata(fontName: 'Junegull', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Ketupat Ramadhan': FontMetadata(fontName: 'Ketupat Ramadhan', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Kinesthesia': FontMetadata(fontName: 'Kinesthesia', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Pricedown Black': FontMetadata(fontName: 'Pricedown Black', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Righteous': FontMetadata(fontName: 'Righteous', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Shojumaru': FontMetadata(fontName: 'Shojumaru', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Spicy Rice': FontMetadata(fontName: 'Spicy Rice', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Syndra': FontMetadata(fontName: 'Syndra', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),
    'Ultra': FontMetadata(fontName: 'Ultra', mainCategory: FontCategory.free, subCategories: [], studio: FontCategory.various),

 // ==================== free/foreign/languages ====================
     '0xProto': FontMetadata(fontName: '0xProto', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'Gentium': FontMetadata(fontName: 'Gentium', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'IBMPlexSans Japanese': FontMetadata(fontName: 'IBMPlexSans Japanese', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'IBMPlexSans Japanese Furigana': FontMetadata(fontName: 'IBMPlexSans Japanese Furigana', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'IBMPlexSans Korean': FontMetadata(fontName: 'IBMPlexSans Korean', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'Iskoola Pota Sinhalese': FontMetadata(fontName: 'Iskoola Pota Sinhalese', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'KaloSans Chinese (Simplified)': FontMetadata(fontName: 'KaloSans Chinese (Simplified)', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'Lato': FontMetadata(fontName: 'Lato', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'Mengshen-Handwritten Chinese': FontMetadata(fontName: 'Mengshen-Handwritten Chinese', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'MiSans Khmer': FontMetadata(fontName: 'MiSans Khmer', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'MiSans Thai': FontMetadata(fontName: 'MiSans Thai', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'Noto Serif Georgian': FontMetadata(fontName: 'Noto Serif Georgian', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),
     'SourceHanSansTW Chinese (Traditional)': FontMetadata(fontName: 'SourceHanSansTW Chinese (Traditional)', mainCategory: FontCategory.free, subCategories: [FontCategory.foreign], studio: null),

  // ==================== free/arabic ====================
      'El Messiri': FontMetadata(fontName: 'El Messiri', mainCategory: FontCategory.free, subCategories: [FontCategory.arabic], studio: null),
      'Marhey': FontMetadata(fontName: 'Marhey', mainCategory: FontCategory.free, subCategories: [FontCategory.arabic], studio: null),
      'Markazi Text': FontMetadata(fontName: 'Markazi Text', mainCategory: FontCategory.free, subCategories: [FontCategory.arabic], studio: null),
      'Scheherazade New Bold': FontMetadata(fontName: 'Scheherazade New Bold', mainCategory: FontCategory.free, subCategories: [FontCategory.arabic], studio: null),
      'Scheherazade New': FontMetadata(fontName: 'Scheherazade New', mainCategory: FontCategory.free, subCategories: [FontCategory.arabic], studio: null),
      'Scheherazade New Kurd': FontMetadata(fontName: 'Scheherazade New Kurd', mainCategory: FontCategory.free, subCategories: [FontCategory.arabic], studio: null),


 // ==================== free/foreign/Baloo2 ====================
      'Baloo2 Devanagari': FontMetadata(fontName: 'Baloo2 Devanagari', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooBhai2 Gujarati': FontMetadata(fontName: 'BalooBhai2 Gujarati', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooBhaijaan Urdu': FontMetadata(fontName: 'BalooBhaijaan Urdu', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooBhaina2 Odia': FontMetadata(fontName: 'BalooBhaina2 Odia', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooChettan2 Malayalam': FontMetadata(fontName: 'BalooChettan2 Malayalam', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooDa2 Bangla, Assamese': FontMetadata(fontName: 'BalooDa2 Bangla, Assamese', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooPaaji2 Gurmukhi': FontMetadata(fontName: 'BalooPaaji2 Gurmukhi', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooTamma2 Kannada': FontMetadata(fontName: 'BalooTamma2 Kannada', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooTammudu2 Telugu': FontMetadata(fontName: 'BalooTammudu2 Telugu', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),
      'BalooThambi2 Tamil': FontMetadata(fontName: 'BalooThambi2 Tamil', mainCategory: FontCategory.free, subCategories: [FontCategory.baloo], studio: null),

  // ==================== demo/sEeSaWcAsE ====================
       'Devo': FontMetadata(fontName: 'Devo', mainCategory: FontCategory.demo, subCategories: [FontCategory.seesawcase], studio: null),
       'Harquil': FontMetadata(fontName: 'Harquil', mainCategory: FontCategory.demo, subCategories: [FontCategory.seesawcase], studio: null),
       'Sidethree': FontMetadata(fontName: 'Sidethree', mainCategory: FontCategory.demo, subCategories: [FontCategory.seesawcase], studio: null),
       'Zigzageo': FontMetadata(fontName: 'Zigzageo', mainCategory: FontCategory.demo, subCategories: [FontCategory.seesawcase], studio: null),

     // ==================== demo/ligatures/177studio ====================
     'Creating Families demo': FontMetadata(fontName: 'Creating Families demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.studio177),
     'Reminder According demo': FontMetadata(fontName: 'Reminder According demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.studio177),
     'Roommate Surrealism demo': FontMetadata(fontName: 'Roommate Surrealism demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.studio177),
     'Salvador Abstract demo': FontMetadata(fontName: 'Salvador Abstract demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.studio177),
     'Traditional Civilization demo': FontMetadata(fontName: 'Traditional Civilization demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.studio177),

     // ==================== demo/ligatures/Various123 ====================
     'Axaria': FontMetadata(fontName: 'Axaria', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Bello Curve': FontMetadata(fontName: 'Bello Curve', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Carevo': FontMetadata(fontName: 'Carevo', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Efiafys': FontMetadata(fontName: 'Efiafys', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Emandline': FontMetadata(fontName: 'Emandline', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Maple Peachy': FontMetadata(fontName: 'Maple Peachy', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Fortunish': FontMetadata(fontName: 'Fortunish', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Sophia Melanie': FontMetadata(fontName: 'Sophia Melanie', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),
     'Zentaro': FontMetadata(fontName: 'Zentaro', mainCategory: FontCategory.demo, subCategories: [FontCategory.ligatures], studio: FontCategory.various123),

     // ==================== demo/misc123 ====================

     'Chocolate Chips': FontMetadata(fontName: 'Chocolate Chips', mainCategory: FontCategory.demo, subCategories: [FontCategory.misc123], studio: null),
     'De Latto': FontMetadata(fontName: 'De Latto', mainCategory: FontCategory.demo, subCategories: [FontCategory.misc123], studio: null),
     'Peace Begins': FontMetadata(fontName: 'Peace Begins', mainCategory: FontCategory.demo, subCategories: [FontCategory.misc123], studio: null),
     'Rebellion Squad': FontMetadata(fontName: 'Rebellion Squad', mainCategory: FontCategory.demo, subCategories: [FontCategory.misc123], studio: null),
     'Restco': FontMetadata(fontName: 'Restco', mainCategory: FontCategory.demo, subCategories: [FontCategory.misc123], studio: null),
     'Row Vatikano': FontMetadata(fontName: 'Row Vatikano', mainCategory: FontCategory.demo, subCategories: [FontCategory.misc123], studio: null),

     // ==================== demo/missingligatures/177studio ====================
     'Abstract Settings demo': FontMetadata(fontName: 'Abstract Settings demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["as", "be", "de", "es", "ha", "le", "ly", "ne", "of", "op", "pr", "rt", "so", "ur", "ic", "is"]),
     'Changing Material demo': FontMetadata(fontName: 'Changing Material demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["as", "ce", "de", "en", "ic", "is", "li", "me", "om", "ou", "ri", "si", "th", "ur"]),
     'Creates Presence demo': FontMetadata(fontName: 'Creates Presence demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["ac", "ar", "av", "ch", "di", "ee", "ep", "fe", "ha", "ic", "io", "ju", "li", "ma", "nd", "ns", "om", "or", "pa", "rt", "so", "te", "tr", "ur"]),
     'Coastline Classical demo': FontMetadata(fontName: 'Coastline Classical demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["ac", "ar", "di", "ee", "ha", "me", "ot", "se", "ve"]),
     'Engaging Realities demo': FontMetadata(fontName: 'Engaging Realities demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["ar", "be", "de", "ee", "er", "ge", "ic", "ir", "le", "ma", "mi", "ne", "nt", "of", "or", "pr", "rs", "ss", "ur"]),
     'Essential Gathering demo': FontMetadata(fontName: 'Essential Gathering demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["an", "au", "ce", "ec", "es", "fr", "ge", "ho", "in", "it", "le", "ly", "nc", "no", "of", "op", "ow", "rd", "rs", "si", "ta", "to", "un", "wo"]),
     'Fantastic Deception One demo': FontMetadata(fontName: 'Fantastic Deception One demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["ac", "ar", "av", "ch", "ea", "el", "er", "fo", "he", "ie", "ir", "ke", "ll", "me", "nt", "ot", "pr", "ri", "se", "ss", "um", "wi"]),
     'Healthcare Resilience demo': FontMetadata(fontName: 'Healthcare Resilience demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["an", "au", "ce", "de", "ec", "en", "et", "ge", "ho", "in", "it", "ie", "ly", "no", "oo", "ow", "rd", "rs", "so", "ta", "to", "un", "wi"]),
     'Historical Conditions demo': FontMetadata(fontName: 'Historical Conditions demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["ac", "ar", "av", "ch", "ee", "er", "fo", "he", "ic", "ir", "ke", "ll", "me", "ne", "nt", "ou", "ra", "ro", "sh", "st", "um", "wo"]),
     'Material Lettering demo': FontMetadata(fontName: 'Material Lettering demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["an", "co", "en", "he", "hi", "io", "li", "nd", "of", "om", "ou", "ro", "ur", "ve"]),
     'Radical Blending demo': FontMetadata(fontName: 'Radical Blending demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["an", "au", "ce", "de", "ed", "en", "et", "ge", "ho", "it", "ly", "nc", "no", "of", "op", "ow", "rd", "rs", "si", "ta", "to", "un", "wo"]),
     'Titanium Galleries demo': FontMetadata(fontName: 'Titanium Galleries demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.missingLigatures], studio: FontCategory.studio177, ligaturePairs: ["be", "ct", "ed", "er", "fr", "ho", "ir", "ly", "ne", "oc", "ot", "rd", "rt", "st", "tt", "ur"]),

     // ==================== demo/alternates ====================
    'Aloevera': FontMetadata(fontName: 'Aloevera', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Bentley Vintage': FontMetadata(fontName: 'Bentley Vintage', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Bisque Veloute demo': FontMetadata(fontName: 'Bisque Veloute demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Bremlin': FontMetadata(fontName: 'Bremlin', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Dantene': FontMetadata(fontName: 'Dantene', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Kambegi': FontMetadata(fontName: 'Kambegi', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Mount Hills': FontMetadata(fontName: 'Mount Hills', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),
    'Sorean': FontMetadata(fontName: 'Sorean', mainCategory: FontCategory.demo, subCategories: [FontCategory.alternates]),

 // ==================== demo/MustBeUPPERCASE/177studio ====================
     'Caroline Everett': FontMetadata(fontName: 'Caroline Everett', mainCategory: FontCategory.demo, subCategories: [FontCategory.mustBeUppercase], studio: FontCategory.studio177),
     'Children Interests demo': FontMetadata(fontName: 'Children Interests demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.mustBeUppercase], studio: FontCategory.studio177),
     'Intricate Narrative demo': FontMetadata(fontName: 'Intricate Narrative demo', mainCategory: FontCategory.demo, subCategories: [FontCategory.mustBeUppercase], studio: FontCategory.studio177),
     'Rocket Raccoon free': FontMetadata(fontName: 'Rocket Raccoon free', mainCategory: FontCategory.demo, subCategories: [FontCategory.mustBeUppercase], studio: FontCategory.studio177),
    };

   static FontMetadata? getMetadata(String fontName) => _fonts[fontName];

   static List<String> getAllFonts() => _fonts.keys.toList()..sort();

   static List<String> getFontsByMainCategory(String category) {
     return _fonts.entries
         .where((e) => e.value.mainCategory == category)
         .map((e) => e.key)
         .toList()
       ..sort();
   }

   static List<String> getFontsByPath(String mainCat, {String? subCat, String? studio}) {
     return _fonts.entries.where((e) {
       if (e.value.mainCategory != mainCat) return false;
       if (subCat != null && !e.value.subCategories.contains(subCat)) return false;
       if (studio != null && e.value.studio != studio) return false;
       return true;
     }).map((e) => e.key).toList()..sort();
   }

   static Map<String, dynamic> getCategoryTree() {
     final tree = <String, Map<String, Map<String, List<String>>>>{};

     for (var entry in _fonts.entries) {
       final font = entry.value;
       tree.putIfAbsent(font.mainCategory, () => {});

       final subKey = font.subCategories.isEmpty ? 'default' : font.subCategories.first;
       tree[font.mainCategory]!.putIfAbsent(subKey, () => {});

       final studioKey = font.studio ?? 'default';
       tree[font.mainCategory]![subKey]!.putIfAbsent(studioKey, () => []);
       tree[font.mainCategory]![subKey]![studioKey]!.add(entry.key);
     }

     return tree;
   }
 }
