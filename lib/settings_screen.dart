import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_config.dart';

class AppSettingsController extends ChangeNotifier {
  AppSettingsController._();
  static final AppSettingsController instance = AppSettingsController._();

  String themeName = 'Тёмная';
  bool useCustomAccent = false;
  int accentColorValue = 0xFF71AAEB;

  String fontKey = 'system';
  String customFontPath = '';
  String customFontName = '';
  String customFontFamily = '';
  bool _customFontLoaded = false;

  double fontScale = 1.0;
  double cornerRadius = 12.0;
  String feedLayout = 'vertical';

  String chatBgMode = 'default';
  int chatBgColorValue = 0xFF15202B;
  String chatBgImagePath = '';
  double chatBgDim = 0.35;

  bool notifyEnabled = true;
  bool notifyMessages = true;
  bool notifyFeed = true;
  bool notifyMyComments = true;
  bool notifyCommentReplies = true;
  bool notifyReactions = true;
  bool notifyFriendRequests = true;
  bool notifyWallPosts = true;
  String timezoneMode = 'auto';
  int startTabIndex = 0;
  String emojiSet = 'system';
  String languageCode = 'ru';
  bool brailleMode = false;
  bool autoMentionOnReply = false;
  bool useThumbReactions = false;
  bool stripUploadMetadata = true;

  String tr(String ru, String en) => AppLocale.tr(ru, en);

  static const List<MapEntry<String, String>> emojiSetOptions = [
    MapEntry('system', 'Системные'),
    MapEntry('windows', 'Windows'),
    MapEntry('apple', 'Apple'),
    MapEntry('google', 'Google'),
    MapEntry('facebook', 'Facebook'),
    MapEntry('twemoji', 'Twemoji'),
    MapEntry('openmoji', 'OpenMoji'),
  ];

  static const List<MapEntry<String, String>> languageOptions = [
    MapEntry('ru', 'Русский'),
    MapEntry('en', 'English'),
  ];

  List<MapEntry<int, String>> get startTabOptions => [
        MapEntry(0, tr('Лента', 'Feed')),
        MapEntry(1, tr('Сообщения', 'Messages')),
        MapEntry(2, tr('Друзья', 'Friends')),
        MapEntry(3, tr('Сообщества', 'Groups')),
        MapEntry(4, tr('Аудиозаписи', 'Audio')),
        MapEntry(5, tr('Профиль', 'Profile')),
      ];

  String themeLabel(String key) {
    if (key == 'Тёмная') return tr('Тёмная', 'Dark');
    if (key == 'Светлая') return tr('Светлая', 'Light');
    return key;
  }

  String fontOptionLabel(String key, String fallback) {
    if (languageCode != 'en') return fallback;
    switch (key) {
      case 'system':
        return 'System';
      case 'sans-serif-light':
        return 'Light';
      case 'sans-serif-condensed':
        return 'Condensed';
      case 'serif':
        return 'Serif';
      case 'monospace':
        return 'Monospace';
      case 'casual':
        return 'Casual';
      case 'custom_file':
        return 'Custom (.ttf/.otf)';
      default:
        return fallback;
    }
  }

  static const List<MapEntry<String, String>> fontOptions = [
    MapEntry('system', 'Системный'),
    MapEntry('sans-serif-light', 'Тонкий'),
    MapEntry('sans-serif-condensed', 'Сжатый'),
    MapEntry('serif', 'С засечками'),
    MapEntry('monospace', 'Моноширинный'),
    MapEntry('casual', 'Рукописный'),
    MapEntry('custom_file', 'Свой (.ttf/.otf)'),
  ];

  static const List<MapEntry<String, String>> timezoneOptions = [
    MapEntry('auto', 'Авто (как на телефоне)'),
    MapEntry('Europe/Kaliningrad', 'Калининград (UTC+2)'),
    MapEntry('Europe/Moscow', 'Москва (UTC+3)'),
    MapEntry('Europe/Samara', 'Самара (UTC+4)'),
    MapEntry('Asia/Yekaterinburg', 'Екатеринбург (UTC+5)'),
    MapEntry('Asia/Omsk', 'Омск (UTC+6)'),
    MapEntry('Asia/Novosibirsk', 'Новосибирск / Красноярск (UTC+7)'),
    MapEntry('Asia/Irkutsk', 'Иркутск (UTC+8)'),
    MapEntry('Asia/Yakutsk', 'Якутск (UTC+9)'),
    MapEntry('Asia/Vladivostok', 'Владивосток (UTC+10)'),
    MapEntry('Asia/Kamchatka', 'Камчатка (UTC+12)'),
    MapEntry('UTC', 'UTC (0)'),
  ];

  String timezoneLabel(String key, String fallback) {
    switch (key) {
      case 'auto':
        return tr('Авто (как на телефоне)', 'Auto (device time)');
      case 'Europe/Kaliningrad':
        return tr('Калининград (UTC+2)', 'Kaliningrad (UTC+2)');
      case 'Europe/Moscow':
        return tr('Москва (UTC+3)', 'Moscow (UTC+3)');
      case 'Europe/Samara':
        return tr('Самара (UTC+4)', 'Samara (UTC+4)');
      case 'Asia/Yekaterinburg':
        return tr('Екатеринбург (UTC+5)', 'Yekaterinburg (UTC+5)');
      case 'Asia/Omsk':
        return tr('Омск (UTC+6)', 'Omsk (UTC+6)');
      case 'Asia/Novosibirsk':
        return tr('Новосибирск / Красноярск (UTC+7)', 'Novosibirsk / Krasnoyarsk (UTC+7)');
      case 'Asia/Irkutsk':
        return tr('Иркутск (UTC+8)', 'Irkutsk (UTC+8)');
      case 'Asia/Yakutsk':
        return tr('Якутск (UTC+9)', 'Yakutsk (UTC+9)');
      case 'Asia/Vladivostok':
        return tr('Владивосток (UTC+10)', 'Vladivostok (UTC+10)');
      case 'Asia/Kamchatka':
        return tr('Камчатка (UTC+12)', 'Kamchatka (UTC+12)');
      default:
        return tr(fallback, fallback);
    }
  }

  static const List<int> accentPresets = [
    0xFF71AAEB,
    0xFF4A76A8,
    0xFF2EA6FF,
    0xFF7C4DFF,
    0xFFE91E63,
    0xFFFF5722,
    0xFFFF9800,
    0xFF00BFA5,
    0xFF4CAF50,
    0xFF90A4AE,
  ];

  static const List<int> chatBgColorPresets = [
    0xFF15202B,
    0xFF18222D,
    0xFF1E1A2B,
    0xFF1A2421,
    0xFF261C21,
    0xFF0D1117,
    0xFFE5EDF5,
    0xFFF4EFE6,
  ];

  String? get effectiveFontFamily {
    if (fontKey == 'system') return null;
    if (fontKey == 'custom_file') {
      return _customFontLoaded && customFontFamily.isNotEmpty
          ? customFontFamily
          : null;
    }
    return fontKey;
  }

  String previewFontFamilyForKey(String key) {
    if (key == 'system') return 'sans-serif';
    if (key == 'custom_file') {
      return _customFontLoaded && customFontFamily.isNotEmpty
          ? customFontFamily
          : 'sans-serif';
    }
    return key;
  }

  Color effectiveAccentColor(BuildContext context) {
    if (useCustomAccent) return Color(accentColorValue);
    return Theme.of(context).colorScheme.primary;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme =
        prefs.getString('cfg_theme_name') ?? prefs.getString('theme_name');
    if (savedTheme != null && appThemes.containsKey(savedTheme)) {
      themeName = savedTheme;
    }

    useCustomAccent = prefs.getBool('cfg_use_custom_accent') ?? false;
    accentColorValue = prefs.getInt('cfg_accent_color') ?? 0xFF71AAEB;

    fontKey = prefs.getString('cfg_font_key') ?? 'system';
    customFontPath = prefs.getString('cfg_custom_font_path') ?? '';
    customFontName = prefs.getString('cfg_custom_font_name') ?? '';
    customFontFamily = prefs.getString('cfg_custom_font_family') ?? '';

    fontScale = (prefs.getDouble('cfg_font_scale') ?? 1.0).clamp(0.85, 1.35);
    cornerRadius = (prefs.getDouble('cfg_corner_radius') ?? 12.0).clamp(0.0, 24.0);
    final rawFeedLayout = prefs.getString('cfg_feed_layout') ?? 'vertical';
    feedLayout = rawFeedLayout == 'horizontal' ? 'horizontal' : 'vertical';

    chatBgMode = prefs.getString('cfg_chat_bg_mode') ?? 'default';
    chatBgColorValue = prefs.getInt('cfg_chat_bg_color') ?? 0xFF15202B;
    chatBgImagePath = prefs.getString('cfg_chat_bg_image') ?? '';
    chatBgDim = (prefs.getDouble('cfg_chat_bg_dim') ?? 0.35).clamp(0.0, 0.75);

    notifyEnabled = prefs.getBool('cfg_notify_enabled') ?? true;
    notifyMessages = prefs.getBool('cfg_notify_messages') ?? true;
    notifyFeed = prefs.getBool('cfg_notify_feed') ?? true;
    notifyMyComments = prefs.getBool('cfg_notify_my_comments') ?? true;
    notifyCommentReplies = prefs.getBool('cfg_notify_comment_replies') ?? true;
    notifyReactions = prefs.getBool('cfg_notify_reactions') ?? true;
    notifyFriendRequests = prefs.getBool('cfg_notify_friend_requests') ?? true;
    notifyWallPosts = prefs.getBool('cfg_notify_wall_posts') ?? true;
    timezoneMode = prefs.getString('cfg_timezone') ?? 'auto';
    ApiClient.timezoneOverride = timezoneMode;

    startTabIndex = (prefs.getInt('cfg_start_tab') ?? 0).clamp(0, 5);
    final savedEmoji = prefs.getString('cfg_emoji_set') ?? 'system';
    emojiSet = emojiSetOptions.any((e) => e.key == savedEmoji)
        ? savedEmoji
        : 'system';
    AppEmojiConfig.setNotifier.value = emojiSet;

    final savedLang = prefs.getString('cfg_language') ?? 'ru';
    languageCode = savedLang == 'en' ? 'en' : 'ru';
    AppLocale.langNotifier.value = languageCode;

    brailleMode = prefs.getBool('cfg_braille_mode') ?? false;
    AppLocale.brailleNotifier.value = brailleMode;

    autoMentionOnReply = prefs.getBool('cfg_auto_mention_reply') ?? false;
    useThumbReactions = prefs.getBool('cfg_use_thumb_reactions') ?? false;
    stripUploadMetadata = prefs.getBool('cfg_strip_upload_metadata') ?? true;
    ApiClient.stripUploadMetadata = stripUploadMetadata;

    if (customFontPath.isNotEmpty && customFontFamily.isNotEmpty) {
      await _loadCustomFontFromFile(customFontPath, customFontFamily);
    }
    if (chatBgMode == 'image' &&
        (chatBgImagePath.isEmpty || !await File(chatBgImagePath).exists())) {
      chatBgMode = 'default';
    }
    notifyListeners();
  }

  Future<bool> _loadCustomFontFromFile(String path, String family) async {
    try {
      final f = File(path);
      if (!await f.exists()) {
        _customFontLoaded = false;
        return false;
      }
      final bytes = await f.readAsBytes();
      final loader = FontLoader(family);
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _customFontLoaded = true;
      return true;
    } catch (_) {
      _customFontLoaded = false;
      return false;
    }
  }

  Future<void> setThemeName(String name) async {
    if (!appThemes.containsKey(name)) return;
    themeName = name;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_theme_name', name);
    await prefs.setString('theme_name', name);
    notifyListeners();
  }

  Future<void> setAccentColor(int colorVal, {bool custom = true}) async {
    useCustomAccent = custom;
    accentColorValue = colorVal;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_use_custom_accent', custom);
    await prefs.setInt('cfg_accent_color', colorVal);
    notifyListeners();
  }

  Future<void> setUseCustomAccent(bool enabled) async {
    useCustomAccent = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_use_custom_accent', enabled);
    notifyListeners();
  }

  Future<void> setFontKey(String key) async {
    fontKey = key;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_font_key', key);
    notifyListeners();
  }

  Future<String?> pickAndInstallCustomFont() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    if (result == null || result.files.isEmpty) return null;
    final srcPath = result.files.single.path;
    if (srcPath == null) {
      return tr('Не удалось открыть файл', 'Could not open file');
    }

    final lower = srcPath.toLowerCase();
    if (!lower.endsWith('.ttf') && !lower.endsWith('.otf')) {
      return tr(
        'Выберите файл шрифта с расширением .ttf или .otf',
        'Please select a .ttf or .otf font file',
      );
    }

    try {
      final docs = await getApplicationDocumentsDirectory();
      final ext = lower.endsWith('.otf') ? 'otf' : 'ttf';
      final ts = DateTime.now().millisecondsSinceEpoch;
      final destPath = '${docs.path}/custom_font_$ts.$ext';

      if (customFontPath.isNotEmpty) {
        final old = File(customFontPath);
        if (await old.exists()) await old.delete();
      }

      await File(srcPath).copy(destPath);
      final family = 'CustomUserFont_$ts';
      final ok = await _loadCustomFontFromFile(destPath, family);
      if (!ok) {
        return tr(
          'Не удалось загрузить этот файл шрифта',
          'Could not load this font file',
        );
      }

      customFontPath = destPath;
      customFontName = result.files.single.name;
      customFontFamily = family;
      fontKey = 'custom_file';

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cfg_custom_font_path', destPath);
      await prefs.setString('cfg_custom_font_name', customFontName);
      await prefs.setString('cfg_custom_font_family', family);
      await prefs.setString('cfg_font_key', fontKey);

      notifyListeners();
      return null;
    } catch (e) {
      return tr('Ошибка загрузки шрифта: $e', 'Font load error: $e');
    }
  }

  Future<void> setFontScale(double val) async {
    fontScale = val.clamp(0.85, 1.35);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('cfg_font_scale', fontScale);
    notifyListeners();
  }

  Future<void> setCornerRadius(double val) async {
    cornerRadius = val.clamp(0.0, 24.0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('cfg_corner_radius', cornerRadius);
    notifyListeners();
  }

Future<void> setFeedLayout(String mode) async {
  feedLayout = mode == 'horizontal' ? 'horizontal' : 'vertical';
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('cfg_feed_layout', feedLayout);
  notifyListeners();
}

  Future<void> setChatBgMode(String mode) async {
    chatBgMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_chat_bg_mode', mode);
    notifyListeners();
  }

  Future<void> setChatBgColor(int colorVal) async {
    chatBgColorValue = colorVal;
    chatBgMode = 'color';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('cfg_chat_bg_color', colorVal);
    await prefs.setString('cfg_chat_bg_mode', 'color');
    notifyListeners();
  }

  Future<void> setChatBgDim(double val) async {
    chatBgDim = val.clamp(0.0, 0.75);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('cfg_chat_bg_dim', chatBgDim);
    notifyListeners();
  }

  Future<String?> pickChatWallpaper() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    if (result == null || result.files.isEmpty) return null;
    final srcPath = result.files.single.path;
    if (srcPath == null) {
      return tr('Не удалось выбрать изображение', 'Failed to pick image');
    }

    try {
      final docs = await getApplicationDocumentsDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final destPath = '${docs.path}/chat_wallpaper_$ts.jpg';

      if (chatBgImagePath.isNotEmpty) {
        final old = File(chatBgImagePath);
        if (await old.exists()) await old.delete();
      }

      await File(srcPath).copy(destPath);
      chatBgImagePath = destPath;
      chatBgMode = 'image';

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cfg_chat_bg_image', destPath);
      await prefs.setString('cfg_chat_bg_mode', 'image');
      notifyListeners();
      return null;
    } catch (e) {
      return tr('Ошибка сохранения обоев: $e', 'Failed to save wallpaper: $e');
    }
  }

  Future<void> setNotifyEnabled(bool val) async {
    notifyEnabled = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_enabled', val);
    notifyListeners();
  }

  Future<void> setNotifyMessages(bool val) async {
    notifyMessages = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_messages', val);
    notifyListeners();
  }

  Future<void> setNotifyFeed(bool val) async {
    notifyFeed = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_feed', val);
    notifyListeners();
  }

  Future<void> setNotifyMyComments(bool val) async {
    notifyMyComments = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_my_comments', val);
    notifyListeners();
  }

  Future<void> setNotifyCommentReplies(bool val) async {
    notifyCommentReplies = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_comment_replies', val);
    notifyListeners();
  }

  Future<void> setNotifyFriendRequests(bool val) async {
    notifyFriendRequests = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_friend_requests', val);
    notifyListeners();
  }

  Future<void> setNotifyWallPosts(bool val) async {
    notifyWallPosts = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_wall_posts', val);
    notifyListeners();
  }

  Future<void> setTimezoneMode(String tz) async {
    timezoneMode = tz;
    ApiClient.timezoneOverride = tz;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_timezone', tz);
    notifyListeners();
  }

  Future<void> setNotifyReactions(bool val) async {
    notifyReactions = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_notify_reactions', val);
    notifyListeners();
  }

  Future<void> setStartTabIndex(int idx) async {
    startTabIndex = idx.clamp(0, 5);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('cfg_start_tab', startTabIndex);
    notifyListeners();
  }

  Future<void> setEmojiSet(String key) async {
    if (!emojiSetOptions.any((e) => e.key == key)) return;
    emojiSet = key;
    AppEmojiConfig.setNotifier.value = key;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_emoji_set', key);
    notifyListeners();
  }

  Future<void> setLanguageCode(String code) async {
    languageCode = code == 'en' ? 'en' : 'ru';
    AppLocale.langNotifier.value = languageCode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_language', languageCode);
    notifyListeners();
  }

  Future<void> setBrailleMode(bool val) async {
    brailleMode = val;
    AppLocale.brailleNotifier.value = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_braille_mode', val);
    notifyListeners();
  }

  Future<void> setAutoMentionOnReply(bool val) async {
    autoMentionOnReply = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_auto_mention_reply', val);
    notifyListeners();
  }

  Future<void> setUseThumbReactions(bool val) async {
    useThumbReactions = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_use_thumb_reactions', val);
    notifyListeners();
  }

  Future<void> setStripUploadMetadata(bool val) async {
    stripUploadMetadata = val;
    ApiClient.stripUploadMetadata = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cfg_strip_upload_metadata', val);
    notifyListeners();
  }

  String exportPresetJson() {
    final map = <String, dynamic>{
      'v': 1,
      'themeName': themeName,
      'useCustomAccent': useCustomAccent,
      'accentColorValue': accentColorValue,
      'fontKey': fontKey,
      'fontScale': fontScale,
      'cornerRadius': cornerRadius,
      'feedLayout': feedLayout,
      'chatBgMode': chatBgMode,
      'chatBgColorValue': chatBgColorValue,
      'chatBgDim': chatBgDim,
      'startTabIndex': startTabIndex,
      'emojiSet': emojiSet,
      'languageCode': languageCode,
      'brailleMode': brailleMode,
      'timezoneMode': timezoneMode,
      'autoMentionOnReply': autoMentionOnReply,
      'useThumbReactions': useThumbReactions,
      'stripUploadMetadata': stripUploadMetadata,
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  Future<String?> exportPresetToFile() async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final file = await ApiClient.saveDownloadedFile(
        'vbidlyatne_preset_$ts.json',
        utf8.encode(exportPresetJson()),
      );
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> importPresetJson(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return tr('Неверный формат пресета', 'Invalid preset format');
      }
      final m = Map<String, dynamic>.from(decoded);
      final prefs = await SharedPreferences.getInstance();

      final tName = m['themeName']?.toString();
      if (tName != null && appThemes.containsKey(tName)) {
        themeName = tName;
        await prefs.setString('cfg_theme_name', tName);
        await prefs.setString('theme_name', tName);
      }

      if (m['useCustomAccent'] is bool) {
        useCustomAccent = m['useCustomAccent'] as bool;
        await prefs.setBool('cfg_use_custom_accent', useCustomAccent);
      }

      final acVal = int.tryParse(m['accentColorValue']?.toString() ?? '');
      if (acVal != null) {
        accentColorValue = acVal;
        await prefs.setInt('cfg_accent_color', acVal);
      }

      final fKey = m['fontKey']?.toString();
      if (fKey != null && fontOptions.any((e) => e.key == fKey)) {
        fontKey = (fKey == 'custom_file' && !_customFontLoaded) ? 'system' : fKey;
        await prefs.setString('cfg_font_key', fontKey);
      }

      final fScale = double.tryParse(m['fontScale']?.toString() ?? '');
      if (fScale != null) {
        fontScale = fScale.clamp(0.85, 1.35);
        await prefs.setDouble('cfg_font_scale', fontScale);
      }

      final cRad = double.tryParse(m['cornerRadius']?.toString() ?? '');
      if (cRad != null) {
        cornerRadius = cRad.clamp(0.0, 24.0);
        await prefs.setDouble('cfg_corner_radius', cornerRadius);
      }

      final fLayout = m['feedLayout']?.toString();
      if (fLayout == 'horizontal' || fLayout == 'vertical') {
        feedLayout = fLayout!;
        await prefs.setString('cfg_feed_layout', feedLayout);
      }

      final bgMode = m['chatBgMode']?.toString();
      if (bgMode == 'default' || bgMode == 'color' || bgMode == 'image') {
        chatBgMode = (bgMode == 'image' &&
                (chatBgImagePath.isEmpty || !await File(chatBgImagePath).exists()))
            ? 'default'
            : bgMode!;
        await prefs.setString('cfg_chat_bg_mode', chatBgMode);
      }

      final bgColor = int.tryParse(m['chatBgColorValue']?.toString() ?? '');
      if (bgColor != null) {
        chatBgColorValue = bgColor;
        await prefs.setInt('cfg_chat_bg_color', bgColor);
      }

      final bgDim = double.tryParse(m['chatBgDim']?.toString() ?? '');
      if (bgDim != null) {
        chatBgDim = bgDim.clamp(0.0, 0.75);
        await prefs.setDouble('cfg_chat_bg_dim', chatBgDim);
      }

      final sTab = int.tryParse(m['startTabIndex']?.toString() ?? '');
      if (sTab != null) {
        startTabIndex = sTab.clamp(0, 5);
        await prefs.setInt('cfg_start_tab', startTabIndex);
      }

      final eSet = m['emojiSet']?.toString();
      if (eSet != null && emojiSetOptions.any((e) => e.key == eSet)) {
        emojiSet = eSet;
        AppEmojiConfig.setNotifier.value = emojiSet;
        await prefs.setString('cfg_emoji_set', emojiSet);
      }

      final lang = m['languageCode']?.toString();
      if (lang == 'ru' || lang == 'en') {
        languageCode = lang!;
        AppLocale.langNotifier.value = languageCode;
        await prefs.setString('cfg_language', languageCode);
      }

      if (m['brailleMode'] is bool) {
        brailleMode = m['brailleMode'] as bool;
        AppLocale.brailleNotifier.value = brailleMode;
        await prefs.setBool('cfg_braille_mode', brailleMode);
      }

      final tz = m['timezoneMode']?.toString();
      if (tz != null && timezoneOptions.any((e) => e.key == tz)) {
        timezoneMode = tz;
        ApiClient.timezoneOverride = tz;
        await prefs.setString('cfg_timezone', tz);
      }

      if (m['autoMentionOnReply'] is bool) {
        autoMentionOnReply = m['autoMentionOnReply'] as bool;
        await prefs.setBool('cfg_auto_mention_reply', autoMentionOnReply);
      }

      if (m['useThumbReactions'] is bool) {
        useThumbReactions = m['useThumbReactions'] as bool;
        await prefs.setBool('cfg_use_thumb_reactions', useThumbReactions);
      }

      if (m['stripUploadMetadata'] is bool) {
        stripUploadMetadata = m['stripUploadMetadata'] as bool;
        ApiClient.stripUploadMetadata = stripUploadMetadata;
        await prefs.setBool('cfg_strip_upload_metadata', stripUploadMetadata);
      }

      notifyListeners();
      return null;
    } catch (_) {
      return tr('Не удалось прочитать JSON пресета', 'Failed to parse preset JSON');
    }
  }

  Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in [
      'cfg_theme_name',
      'cfg_use_custom_accent',
      'cfg_accent_color',
      'cfg_font_key',
      'cfg_custom_font_path',
      'cfg_custom_font_name',
      'cfg_custom_font_family',
      'cfg_font_scale',
      'cfg_corner_radius',
      'cfg_chat_bg_mode',
      'cfg_chat_bg_color',
      'cfg_chat_bg_image',
      'cfg_chat_bg_dim',
      'cfg_notify_enabled',
      'cfg_notify_messages',
      'cfg_notify_feed',
      'cfg_notify_my_comments',
      'cfg_notify_comment_replies',
      'cfg_notify_reactions',
      'cfg_notify_friend_requests',
      'cfg_notify_wall_posts',
      'cfg_timezone',
      'cfg_feed_layout',
      'cfg_start_tab',
      'cfg_emoji_set',
      'cfg_language',
      'cfg_braille_mode',
      'cfg_auto_mention_reply',
      'cfg_use_thumb_reactions',
      'cfg_strip_upload_metadata',
    ]) {
      await prefs.remove(k);
    }
    await prefs.setString('theme_name', 'Тёмная');

    themeName = 'Тёмная';
    useCustomAccent = false;
    accentColorValue = 0xFF71AAEB;
    fontKey = 'system';
    customFontPath = '';
    customFontName = '';
    customFontFamily = '';
    _customFontLoaded = false;
    fontScale = 1.0;
    cornerRadius = 12.0;
    feedLayout = 'vertical';
    chatBgMode = 'default';
    chatBgColorValue = 0xFF15202B;
    chatBgImagePath = '';
    chatBgDim = 0.35;
    notifyEnabled = true;
    notifyMessages = true;
    notifyFeed = true;
    notifyMyComments = true;
    notifyCommentReplies = true;
    notifyReactions = true;
    notifyFriendRequests = true;
    notifyWallPosts = true;
    timezoneMode = 'auto';
    startTabIndex = 0;
    emojiSet = 'system';
    languageCode = 'ru';
    brailleMode = false;
    autoMentionOnReply = false;
    useThumbReactions = false;
    stripUploadMetadata = true;
    AppEmojiConfig.setNotifier.value = 'system';
    AppLocale.langNotifier.value = 'ru';
    AppLocale.brailleNotifier.value = false;
    ApiClient.timezoneOverride = 'auto';
    ApiClient.stripUploadMetadata = true;
    notifyListeners();
  }
}

ThemeData buildAppTheme(AppSettingsController s) {
  final base = appThemes[s.themeName] ?? appThemes['Тёмная']!;
  final accent =
      s.useCustomAccent ? Color(s.accentColorValue) : base.colorScheme.primary;
  final onAccent =
      ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
          ? Colors.white
          : Colors.black;
  final font = s.effectiveFontFamily;
  final radius = BorderRadius.circular(s.cornerRadius);
  final surfaceBtn = base.colorScheme.surfaceContainer;

  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      primary: accent,
      secondary: accent,
      onPrimary: onAccent,
    ),
    textTheme: base.textTheme.apply(fontFamily: font),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: font),
    bottomNavigationBarTheme: base.bottomNavigationBarTheme.copyWith(
      selectedItemColor: accent,
    ),
    cardTheme: CardThemeData(
      color: base.cardColor,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: surfaceBtn,
        foregroundColor: accent,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide.none,
      backgroundColor: surfaceBtn,
      selectedColor: accent.withValues(alpha: 0.24),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(s.cornerRadius)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: onAccent,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? accent : null),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? accent.withValues(alpha: 0.45)
              : null),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      thumbColor: accent,
    ),
  );
}

class AppNotificationItem {
  final String id;
  final String type;
  final String title;
  final String body;
  final String payload;
  final int createdAtMs;
  bool isRead;

  AppNotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.payload,
    required this.createdAtMs,
    this.isRead = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'payload': payload,
        'createdAtMs': createdAtMs,
        'isRead': isRead,
      };

  factory AppNotificationItem.fromJson(Map<String, dynamic> j) {
    return AppNotificationItem(
      id: j['id']?.toString() ?? '',
      type: j['type']?.toString() ?? 'feed',
      title: j['title']?.toString() ?? '',
      body: j['body']?.toString() ?? '',
      payload: j['payload']?.toString() ?? 'feed',
      createdAtMs: int.tryParse(j['createdAtMs']?.toString() ?? '0') ?? 0,
      isRead: j['isRead'] == true,
    );
  }
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _inboxPrefsKey = 'cfg_inapp_notifications';
  static const String _pinnedConvsKey = 'cfg_pinned_conv_ids';
  static const String _mutedConvsKey = 'cfg_muted_conv_ids';
  final ValueNotifier<List<AppNotificationItem>> inboxNotifier =
      ValueNotifier<List<AppNotificationItem>>([]);

  bool _checkingUpdates = false;
  int? activeChatConversationId;

  Future<List<int>> getPinnedConversationIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_pinnedConvsKey) ?? [])
        .map((e) => int.tryParse(e) ?? 0)
        .where((e) => e > 0)
        .toList();
  }

  Future<bool> togglePinConversation(int convId) async {
    if (convId <= 0) return false;
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(prefs.getStringList(_pinnedConvsKey) ?? []);
    final key = '$convId';
    final bool pinned;
    if (list.contains(key)) {
      list.remove(key);
      pinned = false;
    } else {
      list.insert(0, key);
      pinned = true;
    }
    await prefs.setStringList(_pinnedConvsKey, list);
    return pinned;
  }

  Future<Set<int>> getMutedConversationIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_mutedConvsKey) ?? [])
        .map((e) => int.tryParse(e) ?? 0)
        .where((e) => e > 0)
        .toSet();
  }

  Future<bool> isConversationMuted(int convId) async {
    if (convId <= 0) return false;
    final muted = await getMutedConversationIds();
    return muted.contains(convId);
  }

  Future<bool> toggleMuteConversation(int convId) async {
    if (convId <= 0) return false;
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(prefs.getStringList(_mutedConvsKey) ?? []);
    final key = '$convId';
    final bool muted;
    if (list.contains(key)) {
      list.remove(key);
      muted = false;
    } else {
      list.add(key);
      muted = true;
    }
    await prefs.setStringList(_mutedConvsKey, list);
    return muted;
  }

  Future<void> init() async {
    await reloadInbox(forceReloadPrefs: false);
  }

  Future<void> reloadInbox({bool forceReloadPrefs = true}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (forceReloadPrefs) await prefs.reload();
      inboxNotifier.value = _readInboxFromPrefs(prefs);
    } catch (_) {}
  }

  List<AppNotificationItem> _readInboxFromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_inboxPrefsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => AppNotificationItem.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.id.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveInboxToPrefs(
      SharedPreferences prefs, List<AppNotificationItem> items) async {
    final trimmed = items.length > 100 ? items.sublist(0, 100) : items;
    await prefs.setString(
      _inboxPrefsKey,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
    inboxNotifier.value = List<AppNotificationItem>.from(trimmed);
  }

  Future<void> _addToInbox(
    SharedPreferences prefs, {
    required String id,
    required String type,
    required String title,
    required String body,
    required String payload,
  }) async {
    final items = _readInboxFromPrefs(prefs);
    if (items.any((e) => e.id == id)) return;
    if (type == 'message') {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final dup = items.any((e) =>
          e.type == 'message' &&
          e.payload == payload &&
          e.body == body &&
          (nowMs - e.createdAtMs).abs() < 300000);
      if (dup) return;
    }
    items.insert(
      0,
      AppNotificationItem(
        id: id,
        type: type,
        title: title,
        body: body,
        payload: payload,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
        isRead: false,
      ),
    );
    await _saveInboxToPrefs(prefs, items);
  }

  Future<void> markAllRead() async {
    final prefs = await SharedPreferences.getInstance();
    final items = _readInboxFromPrefs(prefs);
    for (final item in items) {
      item.isRead = true;
    }
    await _saveInboxToPrefs(prefs, items);
  }

  Future<void> markRead(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final items = _readInboxFromPrefs(prefs);
    bool changed = false;
    for (final item in items) {
      if (item.id == id && !item.isRead) {
        item.isRead = true;
        changed = true;
      }
    }
    if (changed) await _saveInboxToPrefs(prefs, items);
  }

  Future<void> removeNotification(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final items = _readInboxFromPrefs(prefs);
    final before = items.length;
    items.removeWhere((item) => item.id == id);
    if (items.length != before) {
      await _saveInboxToPrefs(prefs, items);
    }
  }

  Future<void> clearAllNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    await _saveInboxToPrefs(prefs, []);
  }

  Future<void> handleWsNotification(Map<String, dynamic> event) async {
    final s = AppSettingsController.instance;
    if (!s.notifyEnabled || !s.notifyMessages) return;

    final data = event['data'] is Map
        ? event['data'] as Map
        : (event['message'] is Map ? event['message'] as Map : event);

    final convId = int.tryParse(
        (data['conversation_id'] ?? event['conversation_id'] ?? '').toString());
    if (convId != null && convId == activeChatConversationId) return;
    if (convId != null && await isConversationMuted(convId)) return;

    final prefs = await SharedPreferences.getInstance();
    final myUid = prefs.getString('cfg_my_user_id') ?? '';
    final senderUid = (data['user_id'] ?? data['sender_id'] ?? '').toString();
    if (myUid.isNotEmpty && senderUid == myUid) return;

    final sender = (data['sender_name'] ??
            data['username'] ??
            event['sender_name'] ??
            event['username'] ??
            '')
        .toString()
        .trim();
    final content = (data['content'] ??
            data['message'] ??
            data['preview'] ??
            event['content'] ??
            '')
        .toString()
        .trim();

    final msgTitle = sender.isNotEmpty ? sender : AppLocale.tr('Новое сообщение', 'New message');
    final msgBody = content.isNotEmpty ? content : AppLocale.tr('У вас новое сообщение', 'You have a new message');
    final msgPayload = convId != null ? 'chat:$convId' : 'messages';
    await _addToInbox(
      prefs,
      id: 'ws_${convId ?? 0}_${sender.hashCode}_${content.hashCode}',
      type: 'message',
      title: msgTitle,
      body: msgBody,
      payload: msgPayload,
    );
  }

  Future<void> checkAllUpdates({required String cookie}) async {
    if (_checkingUpdates) return;
    _checkingUpdates = true;
    try {
      final prefs = await SharedPreferences.getInstance();

      final notifyEnabled = prefs.getBool('cfg_notify_enabled') ?? true;
      if (!notifyEnabled) return;

      final notifyMessages = prefs.getBool('cfg_notify_messages') ?? true;
      final notifyFeed = prefs.getBool('cfg_notify_feed') ?? true;
      final notifyComments = prefs.getBool('cfg_notify_my_comments') ?? true;
      final notifyReplies = prefs.getBool('cfg_notify_comment_replies') ?? true;
      final notifyReactions = prefs.getBool('cfg_notify_reactions') ?? true;
      final notifyFriends = prefs.getBool('cfg_notify_friend_requests') ?? true;
      final notifyWall = prefs.getBool('cfg_notify_wall_posts') ?? true;

      var myUserId = prefs.getString('cfg_my_user_id') ?? '';
      if (myUserId.isEmpty) {
        try {
          await ApiClient.get('$baseUrl/pages/profile/newsfeed.php', cookie);
          myUserId = prefs.getString('cfg_my_user_id') ?? '';
        } catch (_) {}
      }

      if (notifyMessages) {
        await _checkMessagesUpdates(cookie, prefs, myUserId);
      }

      if (notifyFeed ||
          ((notifyComments || notifyReplies || notifyReactions) && myUserId.isNotEmpty)) {
        await _checkFeedAndCommentUpdates(
          cookie: cookie,
          prefs: prefs,
          myUserId: myUserId,
          notifyFeed: notifyFeed,
          notifyComments: notifyComments && myUserId.isNotEmpty,
          notifyReplies: notifyReplies && myUserId.isNotEmpty,
          notifyReactions: notifyReactions && myUserId.isNotEmpty,
        );
      }

      if (notifyFriends || notifyWall) {
        await _checkFriendsAndWalls(
          cookie: cookie,
          prefs: prefs,
          myUserId: myUserId,
          notifyFriends: notifyFriends,
          notifyWall: notifyWall,
        );
      }
    } catch (_) {
    } finally {
      _checkingUpdates = false;
    }
  }

  Future<void> _checkMessagesUpdates(
    String cookie,
    SharedPreferences prefs,
    String myUserId,
  ) async {
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/messages/list_json.php',
        cookie,
        expectJson: true,
      );
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      if (data is! Map || data['conversations'] is! List) return;

      final mutedIds = (prefs.getStringList(_mutedConvsKey) ?? []).toSet();
      final prevRaw = prefs.getString('cfg_bg_conv_state');
      final isFirstSeed = prevRaw == null;
      final Map<String, dynamic> prevState =
          prevRaw != null ? Map<String, dynamic>.from(jsonDecode(prevRaw)) : {};
      final Map<String, dynamic> nextState = {};

      for (final conv in (data['conversations'] as List)) {
        final convId = conv['id']?.toString() ?? '';
        if (convId.isEmpty) continue;
        final convIdInt = int.tryParse(convId) ?? 0;
        final unread = int.tryParse(conv['unread_count']?.toString() ?? '0') ?? 0;
        final lastMsg = (conv['last_message']?.toString() ?? '').trim();
        final senderId = conv['last_msg_sender_id']?.toString() ?? '';
        final title = (conv['display_name']?.toString() ?? '').trim();

        nextState[convId] = {'u': unread, 'm': lastMsg};

        if (isFirstSeed) continue;
        if (convIdInt == activeChatConversationId) continue;
        if (mutedIds.contains(convId)) continue;
        if (unread <= 0) continue;
        if (myUserId.isNotEmpty && senderId == myUserId) continue;

        final prev = prevState[convId];
        final prevUnread = prev is Map ? (prev['u'] as int? ?? 0) : 0;
        final prevMsg = prev is Map ? (prev['m']?.toString() ?? '') : '';

        if (unread > prevUnread || (lastMsg.isNotEmpty && lastMsg != prevMsg)) {
          final mTitle = title.isNotEmpty ? title : AppLocale.tr('Новое сообщение', 'New message');
          final mBody = lastMsg.isNotEmpty
              ? lastMsg
              : AppLocale.tr('Непрочитанных сообщений: $unread', 'Unread messages: $unread');
          await _addToInbox(
            prefs,
            id: 'msg_${convId}_${unread}_${lastMsg.hashCode}',
            type: 'message',
            title: mTitle,
            body: mBody,
            payload: 'chat:$convId',
          );
        }
      }

      await prefs.setString('cfg_bg_conv_state', jsonEncode(nextState));
    } catch (_) {}
  }

  Future<void> _checkFeedAndCommentUpdates({
    required String cookie,
    required SharedPreferences prefs,
    required String myUserId,
    required bool notifyFeed,
    required bool notifyComments,
    required bool notifyReplies,
    required bool notifyReactions,
  }) async {
    try {
      final lastSeenPostId = prefs.getInt('cfg_last_seen_post_id') ?? 0;
      final seenRaw = prefs.getStringList('cfg_seen_comment_ids_v2');
      final commentsFirstSeed = seenRaw == null;
      final seenComments = (seenRaw ?? []).toSet();
      var myUsername = prefs.getString('cfg_my_username') ?? '';

      final needDeepScan = notifyComments || notifyReplies || notifyReactions;
      final maxPostsToScan = needDeepScan ? 18 : 12;
      final newPosts = <Map<String, dynamic>>[];
      final scannedPosts = <Map<String, dynamic>>[];

      int currentId = 0;
      String dir = 'first';
      int newestId = 0;

      for (int step = 0; step < maxPostsToScan; step++) {
        final res = await ApiClient.get(
          '$baseUrl/pages/profile/newsfeed.php?action=get_post&post_id=$currentId&direction=$dir',
          cookie,
          expectJson: true,
        );
        if (res.statusCode != 200) break;
        final data = jsonDecode(res.body);
        if (data is! Map || data['error'] != null) break;

        final postMap = Map<String, dynamic>.from(data);
        final postId = int.tryParse(postMap['id']?.toString() ?? '0') ?? 0;
        if (postId <= 0) break;
        if (step == 0) newestId = postId;

        scannedPosts.add(postMap);
        if (lastSeenPostId > 0 && postId > lastSeenPostId) {
          newPosts.add(postMap);
        }

        final hasNext = postMap['navigation']?['has_next'] == true;
        if (!hasNext) break;
        if (!needDeepScan && lastSeenPostId > 0 && postId <= lastSeenPostId) break;
        if (lastSeenPostId == 0 && !needDeepScan) break;

        currentId = postId;
        dir = 'next';
      }

      if (newestId > 0) {
        if (lastSeenPostId == 0) {
          await prefs.setInt('cfg_last_seen_post_id', newestId);
        } else if (notifyFeed && newPosts.isNotEmpty) {
          await prefs.setInt('cfg_last_seen_post_id', newestId);
          for (final p in newPosts.reversed) {
            final pid = int.tryParse(p['id']?.toString() ?? '0') ?? 0;
            final authorId = (p['author_id'] ?? p['user_id'])?.toString() ?? '';
            if (myUserId.isNotEmpty && authorId == myUserId) continue;

            final isGroup = p['post_as_group'] == true ||
                p['post_as_group'] == 1 ||
                p['post_as_group']?.toString() == '1';
            final author = isGroup
                ? (p['group_name']?.toString() ?? AppLocale.tr('Сообщество', 'Group'))
                : (p['author_name']?.toString() ?? AppLocale.tr('Пользователь', 'User'));
            final content = (p['content']?.toString() ?? '').trim();
            final preview = content.isEmpty
                ? AppLocale.tr('Новый пост от $author', 'New post from $author')
                : '$author: ${content.length > 90 ? '${content.substring(0, 90)}...' : content}';

            await _addToInbox(
              prefs,
              id: 'post_$pid',
              type: 'feed',
              title: AppLocale.tr('Новый пост в ленте', 'New feed post'),
              body: preview,
              payload: pid > 0 ? 'post:$pid' : 'feed',
            );
          }
        } else if (newestId > lastSeenPostId) {
          await prefs.setInt('cfg_last_seen_post_id', newestId);
        }
      }

      if ((notifyComments || notifyReplies) && myUserId.isNotEmpty) {
        for (final p in scannedPosts) {
          final postAuthorId = (p['author_id'] ?? p['user_id'])?.toString() ?? '';
          final isMyPost = postAuthorId == myUserId;
          final cPid = p['id']?.toString() ?? '';
          final comments = (p['comments'] as List<dynamic>?) ?? [];

          final Map<String, Map<String, dynamic>> commentById = {};
          for (final rawC in comments) {
            if (rawC is! Map) continue;
            final cMap = Map<String, dynamic>.from(rawC);
            final cid = cMap['id']?.toString() ?? '';
            if (cid.isNotEmpty) commentById[cid] = cMap;
            final cUid = (cMap['user_id'] ?? cMap['author_id'] ?? cMap['uid'])?.toString() ?? '';
            if (myUsername.isEmpty && cUid == myUserId) {
              final uname = (cMap['username']?.toString() ?? '').trim();
              if (uname.isNotEmpty) {
                myUsername = uname;
                await prefs.setString('cfg_my_username', uname);
              }
            }
          }

          for (final rawC in comments) {
            if (rawC is! Map) continue;
            final cid = rawC['id']?.toString() ?? '';
            if (cid.isEmpty || seenComments.contains(cid)) continue;

            seenComments.add(cid);
            final cUid = (rawC['user_id'] ?? rawC['author_id'] ?? rawC['uid'])?.toString() ?? '';
            if (commentsFirstSeed || cUid == myUserId) continue;

            final parentId = rawC['parent_id']?.toString() ?? '';
            final parentMap = parentId.isNotEmpty ? commentById[parentId] : null;
            final parentUid = parentMap != null
                ? ((parentMap['user_id'] ?? parentMap['author_id'] ?? parentMap['uid'])?.toString() ?? '')
                : '';
            final replyToName = (rawC['reply_to_name']?.toString() ?? '').trim();
            final isReplyToMe = (parentUid.isNotEmpty && parentUid == myUserId) ||
                (parentMap == null &&
                    myUsername.isNotEmpty &&
                    replyToName.toLowerCase() == myUsername.toLowerCase());

            final cUser = rawC['username']?.toString() ?? AppLocale.tr('Пользователь', 'User');
            final cText = (rawC['content']?.toString() ?? '').trim();

            if (notifyReplies && isReplyToMe) {
              await _addToInbox(
                prefs,
                id: 'cmt_$cid',
                type: 'reply',
                title: AppLocale.tr('Ответ от $cUser', 'Reply from $cUser'),
                body: cText.isNotEmpty
                    ? cText
                    : AppLocale.tr('Ответил(а) на ваш комментарий', 'Replied to your comment'),
                payload: cPid.isNotEmpty ? 'post:$cPid' : 'feed',
              );
            } else if (notifyComments && isMyPost) {
              await _addToInbox(
                prefs,
                id: 'cmt_$cid',
                type: 'comment',
                title: AppLocale.tr('Новый комментарий от $cUser', 'New comment from $cUser'),
                body: cText.isNotEmpty
                    ? cText
                    : AppLocale.tr('Прокомментировал(а) ваш пост', 'Commented on your post'),
                payload: cPid.isNotEmpty ? 'post:$cPid' : 'feed',
              );
            }
          }
        }

        final trimmed = seenComments.length > 600
            ? seenComments.skip(seenComments.length - 600).toList()
            : seenComments.toList();
        await prefs.setStringList('cfg_seen_comment_ids_v2', trimmed);
      }

      if (notifyReactions && myUserId.isNotEmpty) {
        final useThumbs = prefs.getBool('cfg_use_thumb_reactions') ?? false;
        final likeIcon = useThumbs ? '👍' : '💩';
        final dislikeIcon = useThumbs ? '👎' : '🤮';

        final prevReactRaw = prefs.getString('cfg_my_post_reactions');
        final reactionsFirstSeed = prevReactRaw == null;
        final Map<String, dynamic> prevReactMap = prevReactRaw != null
            ? Map<String, dynamic>.from(jsonDecode(prevReactRaw))
            : {};
        final Map<String, dynamic> nextReactMap = Map<String, dynamic>.from(prevReactMap);

        for (final p in scannedPosts) {
          final authorId = (p['author_id'] ?? p['user_id'])?.toString() ?? '';
          if (authorId != myUserId) continue;
          final pid = p['id']?.toString() ?? '';
          if (pid.isEmpty) continue;

          final likes = int.tryParse(p['reactions']?['likes']?.toString() ?? '0') ?? 0;
          final dislikes = int.tryParse(p['reactions']?['dislikes']?.toString() ?? '0') ?? 0;

          final prev = prevReactMap[pid];
          final prevLikes = prev is Map ? (int.tryParse(prev['l']?.toString() ?? '0') ?? 0) : 0;
          final prevDislikes = prev is Map ? (int.tryParse(prev['d']?.toString() ?? '0') ?? 0) : 0;
          nextReactMap[pid] = {'l': likes, 'd': dislikes};

          if (!reactionsFirstSeed &&
              prev != null &&
              (likes > prevLikes || dislikes > prevDislikes)) {
            final parts = <String>[];
            if (likes > prevLikes) parts.add('$likeIcon +${likes - prevLikes}');
            if (dislikes > prevDislikes) parts.add('$dislikeIcon +${dislikes - prevDislikes}');
            final content = (p['content']?.toString() ?? '').trim();
            final snippet = content.isEmpty
                ? AppLocale.tr('К вашему посту #$pid', 'On your post #$pid')
                : (content.length > 70 ? '${content.substring(0, 70)}...' : content);
            await _addToInbox(
              prefs,
              id: 'react_${pid}_${likes}_$dislikes',
              type: 'reaction',
              title: AppLocale.tr(
                'Новая реакция (${parts.join(' ')})',
                'New reaction (${parts.join(' ')})',
              ),
              body: snippet,
              payload: 'post:$pid',
            );
          }
        }

        if (nextReactMap.length > 80) {
          final keysToKeep = nextReactMap.keys.skip(nextReactMap.length - 80).toList();
          final trimmedMap = {for (final k in keysToKeep) k: nextReactMap[k]};
          await prefs.setString('cfg_my_post_reactions', jsonEncode(trimmedMap));
        } else {
          await prefs.setString('cfg_my_post_reactions', jsonEncode(nextReactMap));
        }
      }
    } catch (_) {}
  }

  Future<void> _checkFriendsAndWalls({
    required String cookie,
    required SharedPreferences prefs,
    required String myUserId,
    required bool notifyFriends,
    required bool notifyWall,
  }) async {
    try {
      if ((prefs.getString('cfg_my_username') ?? '').isEmpty) {
        try {
          final meRes = await ApiClient.get('$baseUrl/pages/profile/index.php', cookie);
          if (meRes.statusCode == 200) {
            final meDoc = html_parser.parse(meRes.body);
            final labels = meDoc.querySelectorAll('.info-label');
            final values = meDoc.querySelectorAll('.info-value');
            for (int i = 0; i < labels.length && i < values.length; i++) {
              if (labels[i].text.contains('Имя пользователя')) {
                final uName = values[i].text.trim();
                if (uName.isNotEmpty) {
                  await prefs.setString('cfg_my_username', uName);
                }
                break;
              }
            }
          }
        } catch (_) {}
      }

      final res = await ApiClient.get('$baseUrl/pages/profile/friends.php', cookie);
      if (res.statusCode != 200) return;
      final doc = html_parser.parse(res.body);

      if (notifyFriends) {
        final prevRaw = prefs.getStringList('cfg_seen_friend_req_ids');
        final firstSeed = prevRaw == null;
        final prevSet = (prevRaw ?? []).toSet();
        final currentKeys = <String>[];

        final reqElements = <dynamic>[
          ...doc.querySelectorAll('.request-item, .friend-request'),
          ...doc.querySelectorAll('.friend-item').where((item) =>
              item.querySelector(
                'form[action*="process_friend_request"], button[name="accept_friend"]',
              ) !=
              null),
        ];

        for (final reqItem in reqElements) {
          final nameEl = reqItem.querySelector('.friend-name, strong, a');
          final linkEl = reqItem.querySelector('a[href*="user_id="]');
          final href = linkEl?.attributes['href'] ?? '';
          final uidInput =
              reqItem.querySelector('input[name="user_id"]')?.attributes['value'] ?? '';
          final uid = uidInput.isNotEmpty
              ? uidInput
              : (href.contains('user_id=')
                  ? href.split('user_id=').last.split('&').first
                  : '');
          final reqId =
              reqItem.querySelector('input[name="request_id"]')?.attributes['value'] ?? uid;
          final key = reqId.isNotEmpty ? reqId : uid;
          if (key.isEmpty || currentKeys.contains(key)) continue;

          currentKeys.add(key);
          if (!firstSeed && !prevSet.contains(key)) {
            final reqName = nameEl?.text.trim() ?? '';
            await _addToInbox(
              prefs,
              id: 'freq_${key}_${DateTime.now().millisecondsSinceEpoch}',
              type: 'friend_request',
              title: AppLocale.tr('Заявка в друзья', 'Friend request'),
              body: reqName.isNotEmpty
                  ? AppLocale.tr(
                      '$reqName хочет добавить вас в друзья',
                      '$reqName sent you a friend request',
                    )
                  : AppLocale.tr(
                      'У вас новая заявка в друзья',
                      'You have a new friend request',
                    ),
              payload: 'friends',
            );
          }
        }

        await prefs.setStringList('cfg_seen_friend_req_ids', currentKeys);
      }

      if (notifyWall) {
        final friends = <MapEntry<String, String>>[];
        for (final item in doc.querySelectorAll('.friend-item')) {
          if (item.querySelector(
                'form[action*="process_friend_request"], button[name="accept_friend"]',
              ) !=
              null) {
            continue;
          }
          final nameEl = item.querySelector('.friend-name');
          final linkEl = item.querySelector('a[href*="user_id="], a');
          final href = linkEl?.attributes['href'] ?? '';
          final uid = href.contains('user_id=')
              ? href.split('user_id=').last.split('&').first
              : '';
          if (uid.isEmpty || uid == myUserId) continue;
          friends.add(MapEntry(uid, nameEl?.text.trim() ?? ''));
        }

        final seenFriendsRaw = prefs.getStringList('cfg_seen_wall_friends');
        final seenFriends = (seenFriendsRaw ?? []).toSet();
        final prevPostsRaw = prefs.getStringList('cfg_seen_wall_post_ids');
        final globalFirstSeed = prevPostsRaw == null || seenFriendsRaw == null;
        final seenWallIds = (prevPostsRaw ?? []).toSet();

        final toCheck = friends.take(20).toList();
        for (int i = 0; i < toCheck.length; i += 5) {
          final chunk = toCheck.sublist(i, (i + 5).clamp(0, toCheck.length));
          final pages = await Future.wait(
            chunk.map((entry) async {
              try {
                final r = await ApiClient.get(
                  '$baseUrl/pages/profile/index.php?user_id=${entry.key}',
                  cookie,
                );
                return MapEntry(entry, r.statusCode == 200 ? r.body : null);
              } catch (_) {
                return MapEntry(entry, null);
              }
            }),
          );

          for (final item in pages) {
            final uid = item.key.key;
            final friendName = item.key.value;
            final body = item.value;
            if (body == null) continue;

            final isFriendSeed = globalFirstSeed || !seenFriends.contains(uid);
            seenFriends.add(uid);

            final pDoc = html_parser.parse(body);
            for (final postEl in pDoc.querySelectorAll('.wall-post').take(10)) {
              final author = postEl.querySelector('.post-author')?.text.trim() ?? '';
              final date = postEl.querySelector('.post-date')?.text.trim() ?? '';
              final content = postEl.querySelector('.post-content')?.text.trim() ?? '';
              final mediaSrc = postEl
                      .querySelector(
                          '.wall-post-media img, .wall-post-media video source, .wall-post-media video')
                      ?.attributes['src'] ??
                  '';
              final postKey = '${uid}_${date.hashCode}_${content.hashCode}_${mediaSrc.hashCode}';

              final isNew = !seenWallIds.contains(postKey);
              seenWallIds.add(postKey);

              if (!isFriendSeed && isNew) {
                final who = author.isNotEmpty
                    ? author
                    : (friendName.isNotEmpty ? friendName : AppLocale.tr('Друг', 'Friend'));
                await _addToInbox(
                  prefs,
                  id: 'wall_$postKey',
                  type: 'wall',
                  title: AppLocale.tr('Запись на стене • $who', 'Wall post • $who'),
                  body: content.isNotEmpty
                      ? (content.length > 90 ? '${content.substring(0, 90)}...' : content)
                      : AppLocale.tr(
                          'Опубликовал(а) медиа на своей стене',
                          'Posted media on their wall',
                        ),
                  payload: 'wall:$uid',
                );
              }
            }
          }
        }

        final trimmedWall = seenWallIds.length > 500
            ? seenWallIds.skip(seenWallIds.length - 500).toList()
            : seenWallIds.toList();
        await prefs.setStringList('cfg_seen_wall_post_ids', trimmedWall);
        await prefs.setStringList('cfg_seen_wall_friends', seenFriends.toList());
      }
    } catch (_) {}
  }
}

class SettingsScreen extends StatefulWidget {
  final String? sessionCookie;
  const SettingsScreen({super.key, this.sessionCookie});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final settings = AppSettingsController.instance;

  Future<void> _pickCustomColorDialog() async {
    Color temp = Color(settings.accentColorValue);
    int r = (temp.r * 255).round();
    int g = (temp.g * 255).round();
    int b = (temp.b * 255).round();

    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final current = Color.fromARGB(255, r, g, b);
          return AlertDialog(
            title: Text(settings.tr('Свой цвет акцента', 'Custom accent color')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 48,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: current,
                    borderRadius: BorderRadius.circular(settings.cornerRadius),
                  ),
                ),
                const SizedBox(height: 12),
                _colorSlider(settings.tr('Красный', 'Red'), r, Colors.red,
                    (v) => setDlgState(() => r = v)),
                _colorSlider(settings.tr('Зелёный', 'Green'), g, Colors.green,
                    (v) => setDlgState(() => g = v)),
                _colorSlider(settings.tr('Синий', 'Blue'), b, Colors.blue,
                    (v) => setDlgState(() => b = v)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(settings.tr('Отмена', 'Cancel')),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, current.toARGB32()),
                child: Text(settings.tr('Применить', 'Apply')),
              ),
            ],
          );
        },
      ),
    );

    if (picked != null) {
      await settings.setAccentColor(picked, custom: true);
    }
  }

  Future<void> _pickCustomChatBgColorDialog() async {
    final temp = Color(settings.chatBgColorValue);
    int r = (temp.r * 255).round();
    int g = (temp.g * 255).round();
    int b = (temp.b * 255).round();

    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final current = Color.fromARGB(255, r, g, b);
          return AlertDialog(
            title: Text(settings.tr('Свой цвет фона чата', 'Custom chat background color')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 48,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: current,
                    borderRadius: BorderRadius.circular(settings.cornerRadius),
                  ),
                ),
                const SizedBox(height: 12),
                _colorSlider(settings.tr('Красный', 'Red'), r, Colors.red,
                    (v) => setDlgState(() => r = v)),
                _colorSlider(settings.tr('Зелёный', 'Green'), g, Colors.green,
                    (v) => setDlgState(() => g = v)),
                _colorSlider(settings.tr('Синий', 'Blue'), b, Colors.blue,
                    (v) => setDlgState(() => b = v)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(settings.tr('Отмена', 'Cancel')),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, current.toARGB32()),
                child: Text(settings.tr('Применить', 'Apply')),
              ),
            ],
          );
        },
      ),
    );

    if (picked != null) {
      await settings.setChatBgColor(picked);
    }
  }

  Widget _colorSlider(
      String label, int val, Color activeColor, ValueChanged<int> onChanged) {
    return Row(
      children: [
        SizedBox(width: 68, child: Text(label, style: const TextStyle(fontSize: 12))),
        Expanded(
          child: Slider(
            value: val.toDouble(),
            min: 0,
            max: 255,
            activeColor: activeColor,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(width: 30, child: Text('$val', style: const TextStyle(fontSize: 12))),
      ],
    );
  }

  Future<void> _showExportPresetDialog() async {
    final jsonStr = settings.exportPresetJson();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(settings.tr('Экспорт пресета', 'Export preset')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                settings.tr(
                  'Скопируйте код или сохраните JSON-файл в Загрузки.',
                  'Copy the JSON code or save it as a file to Downloads.',
                ),
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  jsonStr,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  maxLines: 10,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(settings.tr('Закрыть', 'Close')),
          ),
          TextButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: Text(settings.tr('Копировать', 'Copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(settings.tr('Пресет скопирован', 'Preset copied'))),
                );
              }
            },
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.save_alt, size: 16),
            label: Text(settings.tr('В файл', 'To file')),
            onPressed: () async {
              final path = await settings.exportPresetToFile();
              if (mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      path != null
                          ? settings.tr('Сохранено: $path', 'Saved: $path')
                          : settings.tr('Ошибка сохранения файла', 'Failed to save file'),
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showImportPresetDialog() async {
    final ctrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(settings.tr('Импорт пресета', 'Import preset')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.folder_open, size: 18),
                label: Text(settings.tr('Выбрать .json файл', 'Pick .json file')),
                onPressed: () async {
                  final picked = await FilePicker.platform.pickFiles(type: FileType.any);
                  final path = picked?.files.single.path;
                  if (path == null) return;
                  try {
                    final content = await File(path).readAsString();
                    if (ctx.mounted) Navigator.pop(ctx, content);
                  } catch (_) {}
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: settings.tr('Или вставьте JSON сюда', 'Or paste JSON here'),
                ),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(settings.tr('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(settings.tr('Применить', 'Apply')),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (raw == null || raw.isEmpty) return;
    final err = await settings.importPresetJson(raw);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err ?? settings.tr('Пресет успешно применён', 'Preset applied'),
          ),
        ),
      );
    }
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(settings.tr('Сбросить настройки?', 'Reset settings?')),
        content: Text(
          settings.tr(
            'Оформление, шрифты, фон чатов и уведомления вернутся к значениям по умолчанию.',
            'Theme, fonts, chat background and notifications will reset to defaults.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(settings.tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              settings.tr('Сбросить', 'Reset'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await settings.resetAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(settings.tr('Настройки сброшены', 'Settings reset'))),
        );
      }
    }
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: settings.effectiveAccentColor(context),
        ),
      ),
    );
  }

  Widget _buildLivePreview(BuildContext context) {
    final accent = settings.effectiveAccentColor(context);
    final bubbleText =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
            ? Colors.white
            : Colors.black87;
    final radius = BorderRadius.circular(settings.cornerRadius);

    return ClipRRect(
      borderRadius: radius,
      child: Container(
        height: 132,
        width: double.infinity,
        decoration: BoxDecoration(
          color: settings.chatBgMode == 'color'
              ? Color(settings.chatBgColorValue)
              : Theme.of(context).colorScheme.surfaceContainer,
          image: settings.chatBgMode == 'image' &&
                  settings.chatBgImagePath.isNotEmpty &&
                  File(settings.chatBgImagePath).existsSync()
              ? DecorationImage(
                  image: FileImage(File(settings.chatBgImagePath)),
                  fit: BoxFit.cover,
                )
              : null,
          borderRadius: radius,
        ),
        child: Container(
          color: settings.chatBgMode == 'image'
              ? Colors.black.withValues(alpha: settings.chatBgDim)
              : Colors.transparent,
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: radius,
                  ),
                  child: EmojiText(
                    settings.tr('Как выглядит этот интерфейс? 😎', 'How does this UI look? 😎'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: radius,
                  ),
                  child: EmojiText(
                    settings.tr('Настраивается полностью под себя! 🔥', 'Fully customizable! 🔥'),
                    style: TextStyle(color: bubbleText),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        final accent = settings.effectiveAccentColor(context);
        return Scaffold(
          appBar: AppBar(
            title: Text(settings.tr('Настройки и внешний вид', 'Settings & appearance')),
          ),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _sectionHeader(settings.tr('Предпросмотр', 'Preview')),
              _buildLivePreview(context),

              _sectionHeader(settings.tr('Язык и стартовая вкладка', 'Language & start tab')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settings.tr('Язык интерфейса', 'Interface language'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ...AppSettingsController.languageOptions.map((opt) {
                            return ChoiceChip(
                              label: Text(
                                AppLocale.isBraille
                                    ? AppLocale.toBraille(opt.value)
                                    : opt.value,
                              ),
                              selected: settings.languageCode == opt.key,
                              onSelected: (_) => settings.setLanguageCode(opt.key),
                            );
                          }),
                          FilterChip(
                            label: Text(
                              settings.tr('⠃ Шрифт Брайля', '⠃ Braille'),
                            ),
                            selected: settings.brailleMode,
                            onSelected: settings.setBrailleMode,
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Text(
                        settings.tr('Стартовая вкладка при входе', 'Start tab on launch'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        initialValue: settings.startTabIndex.clamp(0, 5),
                        isExpanded: true,
                        items: settings.startTabOptions
                            .map((e) => DropdownMenuItem<int>(
                                  value: e.key,
                                  child: Text(e.value),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) settings.setStartTabIndex(v);
                        },
                      ),
                    ],
                  ),
                ),
              ),

              _sectionHeader(settings.tr('Тема и акцент', 'Theme & accent')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(settings.tr('Базовая тема', 'Base theme'),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: appThemes.keys.map((name) {
                          return ChoiceChip(
                            label: Text(settings.themeLabel(name)),
                            selected: settings.themeName == name,
                            onSelected: (_) => settings.setThemeName(name),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 24),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(settings.tr('Свой акцентный цвет', 'Custom accent color')),
                        subtitle: Text(settings.tr('Кнопки, вкладки и ваши сообщения', 'Buttons, tabs and your messages')),
                        value: settings.useCustomAccent,
                        onChanged: settings.setUseCustomAccent,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          ...AppSettingsController.accentPresets.map((cVal) {
                            final selected = settings.useCustomAccent &&
                                settings.accentColorValue == cVal;
                            final checkColor = ThemeData.estimateBrightnessForColor(
                                        Color(cVal)) ==
                                    Brightness.dark
                                ? Colors.white
                                : Colors.black;
                            return GestureDetector(
                              onTap: () => settings.setAccentColor(cVal, custom: true),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Color(cVal),
                                  shape: BoxShape.circle,
                                ),
                                child: selected
                                    ? Icon(Icons.check, size: 18, color: checkColor)
                                    : null,
                              ),
                            );
                          }),
                          GestureDetector(
                            onTap: _pickCustomColorDialog,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainer,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.tune, size: 18),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              _sectionHeader(settings.tr('Шрифт и масштаб', 'Font & scale')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(settings.tr('Гарнитура шрифта', 'Font family'),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: AppSettingsController.fontOptions.map((opt) {
                          return ChoiceChip(
                            label: Text(
                              settings.fontOptionLabel(opt.key, opt.value),
                              style: TextStyle(
                                fontFamily: settings.previewFontFamilyForKey(opt.key),
                              ),
                            ),
                            selected: settings.fontKey == opt.key,
                            onSelected: (_) async {
                              if (opt.key == 'custom_file') {
                                if (settings.customFontPath.isEmpty ||
                                    settings.fontKey == 'custom_file') {
                                  final err = await settings.pickAndInstallCustomFont();
                                  if (err != null && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err)),
                                    );
                                  }
                                } else {
                                  await settings.setFontKey('custom_file');
                                }
                              } else {
                                await settings.setFontKey(opt.key);
                              }
                            },
                          );
                        }).toList(),
                      ),
                      if (settings.customFontName.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          settings.tr(
                            'Файл: ${settings.customFontName} (нажмите на кнопку ещё раз, чтобы заменить)',
                            'File: ${settings.customFontName} (tap again to replace)',
                          ),
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                      const Divider(height: 24),
                      Row(
                        children: [
                          Text(settings.tr('Размер текста', 'Text size'),
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text('${(settings.fontScale * 100).round()}%',
                              style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Slider(
                        value: settings.fontScale,
                        min: 0.85,
                        max: 1.35,
                        divisions: 10,
                        onChanged: settings.setFontScale,
                      ),
                    ],
                  ),
                ),
              ),

              _sectionHeader(settings.tr('Набор эмодзи', 'Emoji set')),
              Card(
                child: Column(
                  children: AppSettingsController.emojiSetOptions.map((opt) {
                    final selected = settings.emojiSet == opt.key;
                    final title = opt.key == 'system'
                        ? settings.tr('Системные', 'System')
                        : opt.value;
                    return ListTile(
                      onTap: () => settings.setEmojiSet(opt.key),
                      leading: EmojiText(
                        '😎🔥💩',
                        emojiSetOverride: opt.key,
                        style: const TextStyle(fontSize: 18),
                      ),
                      title: Text(title),
                      trailing: Icon(
                        selected ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: selected ? accent : Colors.grey,
                      ),
                    );
                  }).toList(),
                ),
              ),

              _sectionHeader(settings.tr('Форма и фон чатов', 'Shape & chat background')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(settings.tr('Скругление элементов', 'Corner radius'),
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text('${settings.cornerRadius.round()} px',
                              style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Slider(
                        value: settings.cornerRadius,
                        min: 0,
                        max: 24,
                        divisions: 12,
                        onChanged: settings.setCornerRadius,
                      ),
                      const Divider(height: 20),
                      Text(settings.tr('Фон в чатах', 'Chat background'),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(settings.tr('Стандартный', 'Default')),
                            selected: settings.chatBgMode == 'default',
                            onSelected: (_) => settings.setChatBgMode('default'),
                          ),
                          ChoiceChip(
                            label: Text(settings.tr('Цвет', 'Color')),
                            selected: settings.chatBgMode == 'color',
                            onSelected: (_) => settings.setChatBgMode('color'),
                          ),
                          ChoiceChip(
                            label: Text(settings.tr('Картинка', 'Wallpaper')),
                            selected: settings.chatBgMode == 'image',
                            onSelected: (_) async {
                              if (settings.chatBgImagePath.isEmpty) {
                                final err = await settings.pickChatWallpaper();
                                if (err != null && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(err)),
                                  );
                                }
                              } else {
                                await settings.setChatBgMode('image');
                              }
                            },
                          ),
                        ],
                      ),
                      if (settings.chatBgMode == 'color') ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            ...AppSettingsController.chatBgColorPresets.map((cVal) {
                              final selected = settings.chatBgColorValue == cVal;
                              final checkColor = ThemeData.estimateBrightnessForColor(
                                          Color(cVal)) ==
                                      Brightness.dark
                                  ? Colors.white
                                  : Colors.black;
                              return GestureDetector(
                                onTap: () => settings.setChatBgColor(cVal),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: Color(cVal),
                                    shape: BoxShape.circle,
                                  ),
                                  child: selected
                                      ? Icon(Icons.check, size: 18, color: checkColor)
                                      : null,
                                ),
                              );
                            }),
                            Builder(
                              builder: (_) {
                                final isCustom = !AppSettingsController.chatBgColorPresets
                                    .contains(settings.chatBgColorValue);
                                final iconColor = isCustom
                                    ? (ThemeData.estimateBrightnessForColor(
                                                Color(settings.chatBgColorValue)) ==
                                            Brightness.dark
                                        ? Colors.white
                                        : Colors.black)
                                    : null;
                                return GestureDetector(
                                  onTap: _pickCustomChatBgColorDialog,
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: isCustom
                                          ? Color(settings.chatBgColorValue)
                                          : Theme.of(context).colorScheme.surfaceContainer,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.tune, size: 18, color: iconColor),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                      if (settings.chatBgMode == 'image') ...[
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.wallpaper, size: 18),
                          label: Text(settings.tr('Выбрать обои из галереи', 'Choose wallpaper from gallery')),
                          onPressed: () async {
                            final err = await settings.pickChatWallpaper();
                            if (err != null && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(err)),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(settings.tr('Затемнение обоев', 'Wallpaper dim')),
                            const Spacer(),
                            Text('${(settings.chatBgDim * 100).round()}%'),
                          ],
                        ),
                        Slider(
                          value: settings.chatBgDim,
                          min: 0.0,
                          max: 0.75,
                          divisions: 15,
                          onChanged: settings.setChatBgDim,
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              _sectionHeader(settings.tr('Лента и комментарии', 'Newsfeed & comments')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settings.tr('Режим отображения ленты', 'Feed layout mode'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(settings.tr('Вертикальная', 'Vertical')),
                            selected: settings.feedLayout != 'horizontal',
                            onSelected: (_) => settings.setFeedLayout('vertical'),
                          ),
                          ChoiceChip(
                            label: Text(settings.tr('Горизонтальная (как на сайте)', 'Horizontal (web style)')),
                            selected: settings.feedLayout == 'horizontal',
                            onSelected: (_) => settings.setFeedLayout('horizontal'),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(settings.tr('Подставлять имя при ответе', 'Auto-mention on reply')),
                        subtitle: Text(settings.tr(
                          'Автоматически вставлять ник автора в поле комментария',
                          'Automatically insert the author name into the comment box',
                        )),
                        value: settings.autoMentionOnReply,
                        onChanged: settings.setAutoMentionOnReply,
                      ),
                      const Divider(height: 20),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(settings.tr(
                          'Обычные лайки и дизлайки',
                          'Classic like & dislike icons',
                        )),
                        subtitle: Text(settings.tr(
                          'Показывать иконки пальца вверх/вниз вместо 💩 и 🤮 под постами',
                          'Show thumbs up/down icons instead of 💩 and 🤮 on posts',
                        )),
                        value: settings.useThumbReactions,
                        onChanged: settings.setUseThumbReactions,
                      ),
                    ],
                  ),
                ),
              ),

              _sectionHeader(settings.tr('Приватность загрузки', 'Upload privacy')),
              Card(
                child: SwitchListTile(
                  title: Text(settings.tr('Удалять метаданные и имена', 'Strip metadata & filenames')),
                  subtitle: Text(settings.tr(
                    'Очищает EXIF/GPS в фото, GIF и WebP и заменяет имена всех файлов на случайные (включая видео)',
                    'Removes EXIF/GPS from photos, GIF & WebP and randomizes all filenames (including video)',
                  )),
                  value: settings.stripUploadMetadata,
                  onChanged: settings.setStripUploadMetadata,
                ),
              ),

              _sectionHeader(settings.tr('Время', 'Time')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settings.tr(
                          'Часовой пояс для постов, чатов и комментариев',
                          'Timezone for posts, chats and comments',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: AppSettingsController.timezoneOptions
                                .any((e) => e.key == settings.timezoneMode)
                            ? settings.timezoneMode
                            : 'auto',
                        isExpanded: true,
                        items: AppSettingsController.timezoneOptions
                            .map((e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(
                                    settings.timezoneLabel(e.key, e.value),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) settings.setTimezoneMode(v);
                        },
                      ),
                    ],
                  ),
                ),
              ),

              _sectionHeader(settings.tr('Колокольчик событий', 'Event bell')),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(settings.tr('Собирать события в колокольчик', 'Collect events in bell')),
                      subtitle: Text(settings.tr('Показывать события внутри приложения', 'Track events inside the app')),
                      value: settings.notifyEnabled,
                      onChanged: settings.setNotifyEnabled,
                    ),
                    if (settings.notifyEnabled) ...[
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Новые сообщения', 'New messages')),
                        subtitle: Text(settings.tr('Личные и групповые диалоги', 'Direct and group chats')),
                        value: settings.notifyMessages,
                        onChanged: settings.setNotifyMessages,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Новые посты в ленте', 'New feed posts')),
                        subtitle: Text(settings.tr('Публикации других пользователей и групп', 'Posts from other users and groups')),
                        value: settings.notifyFeed,
                        onChanged: settings.setNotifyFeed,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Комментарии под моими постами', 'Comments on my posts')),
                        subtitle: Text(settings.tr('Когда кто-то комментирует ваш пост', 'When someone comments on your post')),
                        value: settings.notifyMyComments,
                        onChanged: settings.setNotifyMyComments,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Ответы на мои комментарии', 'Replies to my comments')),
                        subtitle: Text(settings.tr('Когда вам отвечают под любым постом', 'When someone replies to your comment anywhere')),
                        value: settings.notifyCommentReplies,
                        onChanged: settings.setNotifyCommentReplies,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Реакции на мои посты', 'Reactions on my posts')),
                        subtitle: Text(
                          settings.tr(
                            'Когда растёт число ${settings.useThumbReactions ? '👍 / 👎' : '💩 / 🤮'} на ваших постах',
                            'When ${settings.useThumbReactions ? '👍 / 👎' : '💩 / 🤮'} reactions increase on your posts',
                          ),
                        ),
                        value: settings.notifyReactions,
                        onChanged: settings.setNotifyReactions,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Заявки в друзья', 'Friend requests')),
                        subtitle: Text(settings.tr('Новые входящие заявки в друзья', 'New incoming friend requests')),
                        value: settings.notifyFriendRequests,
                        onChanged: settings.setNotifyFriendRequests,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(settings.tr('Записи на стенах друзей', 'Friends\' wall posts')),
                        subtitle: Text(settings.tr('Новые публикации на стенах ваших друзей', 'New posts on your friends\' profile walls')),
                        value: settings.notifyWallPosts,
                        onChanged: settings.setNotifyWallPosts,
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.sessionCookie != null) ...[
                            OutlinedButton.icon(
                              icon: const Icon(Icons.sync),
                              label: Text(settings.tr('Проверить события сейчас', 'Check events now')),
                              onPressed: () async {
                                await NotificationService.instance.checkAllUpdates(
                                  cookie: widget.sessionCookie!,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(settings.tr('Проверка завершена', 'Check completed'))),
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 8),
                          ],
                          OutlinedButton.icon(
                            icon: const Icon(Icons.delete_sweep_outlined),
                            label: Text(settings.tr('Очистить историю колокольчика', 'Clear bell history')),
                            onPressed: () async {
                              await NotificationService.instance.clearAllNotifications();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(settings.tr('Колокольчик очищен', 'Bell cleared'))),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              _sectionHeader(settings.tr('Пресеты настроек', 'Settings presets')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        settings.tr(
                          'Сохраните тему, шрифт, эмодзи, фон и параметры в файл/текст или загрузите готовый пресет.',
                          'Save your theme, font, emojis, wallpaper and settings to file/text or import a preset.',
                        ),
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.download_outlined, size: 18),
                              label: Text(settings.tr('Экспорт', 'Export')),
                              onPressed: _showExportPresetDialog,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.upload_file_outlined, size: 18),
                              label: Text(settings.tr('Импорт', 'Import')),
                              onPressed: _showImportPresetDialog,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                icon: const Icon(Icons.restore, color: Colors.red),
                label: Text(
                  settings.tr('Сбросить всё оформление', 'Reset all appearance'),
                  style: const TextStyle(color: Colors.red),
                ),
                onPressed: _confirmReset,
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}

enum SiteInfoPageType { about, rules, jobs, terms, privacy }

class AppExternalLinks {
  AppExternalLinks._();

  static bool isTelegramVbidlyatneUrl(String url) =>
      AppLinkHandler.isTelegramVbidlyatneUrl(url);

  static String normalizeExternalUrl(String raw) =>
      AppLinkHandler.normalizeExternalUrl(raw);

  static Future<void> open(
    BuildContext context,
    String rawUrl, {
    bool forceExternal = false,
  }) =>
      AppLinkHandler.openUrl(context, rawUrl, forceExternal: forceExternal);
}

class _SiteTextRun {
  final String text;
  final bool bold;
  final String? href;
  const _SiteTextRun(this.text, {this.bold = false, this.href});
}

class _SiteParsedBlock {
  final String kind;
  final String? title;
  final String? subtitle;
  final String? imageUrl;
  final List<String> badges;
  final List<_SiteTextRun> runs;
  final List<List<_SiteTextRun>> listItems;

  const _SiteParsedBlock({
    required this.kind,
    this.title,
    this.subtitle,
    this.imageUrl,
    this.badges = const [],
    this.runs = const [],
    this.listItems = const [],
  });
}

class SiteInfoPageScreen extends StatefulWidget {
  final SiteInfoPageType type;
  const SiteInfoPageScreen({super.key, required this.type});

  @override
  State<SiteInfoPageScreen> createState() => _SiteInfoPageScreenState();
}

class _SiteInfoPageScreenState extends State<SiteInfoPageScreen> {
  bool _loading = true;
  String? _error;
  String _pageTitle = '';
  String? _pageSubtitle;
  List<_SiteParsedBlock> _blocks = const [];
  String _copyright = AppLocale.tr(
    'ВБыдлятне © 2025. Все права атакованы.',
    'VBidlyatne © 2025. All rights attacked.',
  );

  String get _endpoint {
    switch (widget.type) {
      case SiteInfoPageType.about:
        return '/pages/auth/about.php';
      case SiteInfoPageType.rules:
        return '/pages/auth/rules.php';
      case SiteInfoPageType.jobs:
        return '/pages/auth/jobs.php';
      case SiteInfoPageType.terms:
        return '/pages/auth/legal.php?doc=terms';
      case SiteInfoPageType.privacy:
        return '/pages/auth/legal.php?doc=privacy';
    }
  }

  String get _defaultTitle {
    switch (widget.type) {
      case SiteInfoPageType.about:
        return AppLocale.tr('О ВБыдлятне', 'About VBidlyatne');
      case SiteInfoPageType.rules:
        return AppLocale.tr('Правила ВБыдлятне', 'Rules');
      case SiteInfoPageType.jobs:
        return AppLocale.tr('Работа в ВБыдлятне', 'Jobs');
      case SiteInfoPageType.terms:
        return AppLocale.tr('Пользовательское соглашение', 'Terms of service');
      case SiteInfoPageType.privacy:
        return AppLocale.tr('Политика конфиденциальности', 'Privacy policy');
    }
  }

  @override
  void initState() {
    super.initState();
    _pageTitle = _defaultTitle;
    _load();
  }

  Future<void> _load() async {
    final cacheKey = 'site_info_${widget.type.name}';
    final cached = await OfflineCache.read(cacheKey);
    if (cached != null && cached.isNotEmpty && mounted) {
      _applyHtml(cached);
      setState(() => _loading = false);
    }

    try {
      final res = await http
          .get(Uri.parse('$baseUrl$_endpoint'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final htmlStr = utf8.decode(res.bodyBytes, allowMalformed: true);
        await OfflineCache.write(cacheKey, htmlStr);
        if (!mounted) return;
        _applyHtml(htmlStr);
        setState(() {
          _loading = false;
          _error = null;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_blocks.isEmpty) {
          _error = AppLocale.tr(
            'Не удалось загрузить страницу (код ${res.statusCode})',
            'Failed to load page (${res.statusCode})',
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_blocks.isEmpty) {
          _error = AppLocale.tr(
            'Нет подключения к серверу',
            'Unable to reach server',
          );
        }
      });
    }
  }

  String _resolveHref(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    if (AppExternalLinks.isTelegramVbidlyatneUrl(s)) {
      return 'tg://resolve?domain=vbidlyatne';
    }
    if (s.startsWith('mailto:') || s.startsWith('tel:') || s.startsWith('tg:')) {
      return s;
    }
    if (s.startsWith('http://') || s.startsWith('https://')) {
      return s;
    }
    try {
      return Uri.parse('$baseUrl/pages/auth/').resolve(s).toString();
    } catch (_) {
      return fixUrl(s);
    }
  }

  List<_SiteTextRun> _extractInlineRuns(
    html_dom.Node node, {
    bool bold = false,
    String? href,
  }) {
    final result = <_SiteTextRun>[];
    for (final child in node.nodes) {
      if (child is html_dom.Text) {
        final cleaned = child.text.replaceAll(RegExp(r'\s+'), ' ');
        if (cleaned.isNotEmpty) {
          result.add(_SiteTextRun(cleaned, bold: bold, href: href));
        }
      } else if (child is html_dom.Element) {
        final tag = child.localName?.toLowerCase() ?? '';
        if (tag == 'br') {
          result.add(const _SiteTextRun('\n'));
          continue;
        }
        final isBold = bold || tag == 'strong' || tag == 'b';
        final nextHref = tag == 'a'
            ? _resolveHref(child.attributes['href'] ?? '')
            : href;
        result.addAll(
          _extractInlineRuns(
            child,
            bold: isBold,
            href: (nextHref != null && nextHref.isNotEmpty) ? nextHref : null,
          ),
        );
      }
    }
    return result;
  }

  List<_SiteTextRun> _trimRuns(List<_SiteTextRun> runs) {
    if (runs.isEmpty) return const [];
    final out = List<_SiteTextRun>.from(runs);
    while (out.isNotEmpty && out.first.text.trim().isEmpty) {
      out.removeAt(0);
    }
    while (out.isNotEmpty && out.last.text.trim().isEmpty) {
      out.removeLast();
    }
    if (out.isNotEmpty) {
      final first = out.first;
      out[0] = _SiteTextRun(
        first.text.trimLeft(),
        bold: first.bold,
        href: first.href,
      );
      final last = out.last;
      out[out.length - 1] = _SiteTextRun(
        last.text.trimRight(),
        bold: last.bold,
        href: last.href,
      );
    }
    return out;
  }

  void _parseContentChildren(
    html_dom.Element root,
    List<_SiteParsedBlock> out,
  ) {
    for (final el in root.children) {
      final tag = el.localName?.toLowerCase() ?? '';
      if (tag == 'h2') {
        final t = el.text.trim();
        if (t.isNotEmpty) out.add(_SiteParsedBlock(kind: 'h2', title: t));
      } else if (tag == 'h3') {
        final t = el.text.trim();
        if (t.isNotEmpty) out.add(_SiteParsedBlock(kind: 'h3', title: t));
      } else if (tag == 'hr') {
        out.add(const _SiteParsedBlock(kind: 'hr'));
      } else if (tag == 'p') {
        final runs = _trimRuns(_extractInlineRuns(el));
        if (runs.isNotEmpty) {
          out.add(_SiteParsedBlock(kind: 'p', runs: runs));
        }
      } else if (tag == 'ul' || tag == 'ol') {
        final items = <List<_SiteTextRun>>[];
        for (final li in el.children) {
          if (li.localName?.toLowerCase() == 'li') {
            final runs = _trimRuns(_extractInlineRuns(li));
            if (runs.isNotEmpty) items.add(runs);
          }
        }
        if (items.isNotEmpty) {
          out.add(_SiteParsedBlock(kind: 'ul', listItems: items));
        }
      } else if (tag == 'a') {
        final href = _resolveHref(el.attributes['href'] ?? '');
        final txt = el.text.trim();
        if (txt.isNotEmpty) {
          out.add(_SiteParsedBlock(
            kind: 'p',
            runs: [_SiteTextRun(txt, href: href.isNotEmpty ? href : null)],
          ));
        }
      } else if (el.classes.contains('team-grid') ||
          el.classes.contains('team-member')) {
        final members = el.classes.contains('team-member')
            ? [el]
            : el.querySelectorAll('.team-member');
        for (final m in members) {
          final styleAttr =
              m.querySelector('.member-avatar')?.attributes['style'] ?? '';
          final match = RegExp(r'''url\(['"]?([^'")]+)['"]?\)''')
              .firstMatch(styleAttr);
          final imgRaw = match?.group(1) ?? '';
          final imgUrl = imgRaw.isNotEmpty ? _resolveHref(imgRaw) : null;
          final name = m.querySelector('h3')?.text.trim() ?? '';
          final role = m.querySelector('p')?.text.trim() ?? '';
          if (name.isNotEmpty || role.isNotEmpty) {
            out.add(_SiteParsedBlock(
              kind: 'team',
              title: name,
              subtitle: role,
              imageUrl: imgUrl,
            ));
          }
        }
      } else if (el.classes.contains('job-item')) {
        final title = el.querySelector('h2')?.text.trim() ?? '';
        final badges = el
            .querySelectorAll('.job-meta span')
            .map((s) => s.text.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        out.add(_SiteParsedBlock(
          kind: 'jobHeader',
          title: title,
          badges: badges,
        ));
        final desc = el.querySelector('.job-description');
        if (desc != null) {
          _parseContentChildren(desc, out);
        }
      } else {
        _parseContentChildren(el, out);
      }
    }
  }

  void _applyHtml(String htmlStr) {
    final doc = html_parser.parse(htmlStr);
    final header = doc.querySelector('.page-header');
    final h1 = header?.querySelector('h1')?.text.trim();
    final sub = header?.querySelector('p')?.text.trim();

    final parsed = <_SiteParsedBlock>[];
    final container = doc.querySelector('.page-container');
    if (container != null) {
      for (final child in container.children) {
        if (child.classes.contains('page-header')) continue;
        _parseContentChildren(child, parsed);
      }
    }

    final copyText = doc.querySelector('.copyright')?.text.trim();
    _pageTitle = (h1 != null && h1.isNotEmpty) ? h1 : _defaultTitle;
    _pageSubtitle = (sub != null && sub.isNotEmpty) ? sub : null;
    _blocks = parsed;
    if (copyText != null && copyText.isNotEmpty) {
      _copyright = copyText;
    }
  }

  void _handleHref(String rawHref) {
    final resolved = _resolveHref(rawHref);
    if (resolved.isEmpty) return;

    final lower = resolved.toLowerCase();
    if (lower.contains('pages/auth/about.php')) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.about),
        ),
      );
      return;
    }
    if (lower.contains('pages/auth/rules.php')) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.rules),
        ),
      );
      return;
    }
    if (lower.contains('pages/auth/jobs.php')) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.jobs),
        ),
      );
      return;
    }
    if (lower.contains('legal.php') && lower.contains('doc=privacy')) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.privacy),
        ),
      );
      return;
    }
    if (lower.contains('legal.php') && lower.contains('doc=terms')) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const SiteInfoPageScreen(type: SiteInfoPageType.terms),
        ),
      );
      return;
    }
    AppLinkHandler.openUrl(context, resolved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(height: 1.45) ??
        const TextStyle(fontSize: 14, height: 1.45);

    return Scaffold(
      appBar: AppBar(
        title: Text(_pageTitle),
        actions: [
          if (widget.type == SiteInfoPageType.terms ||
              widget.type == SiteInfoPageType.privacy)
            TextButton(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => SiteInfoPageScreen(
                    type: widget.type == SiteInfoPageType.terms
                        ? SiteInfoPageType.privacy
                        : SiteInfoPageType.terms,
                  ),
                ),
              ),
              child: Text(
                widget.type == SiteInfoPageType.terms
                    ? AppLocale.tr('Конфиденциальность', 'Privacy')
                    : AppLocale.tr('Соглашение', 'Terms'),
                style: TextStyle(color: theme.appBarTheme.foregroundColor),
              ),
            ),
          IconButton(
            tooltip: AppLocale.tr('Открыть в браузере', 'Open in browser'),
            icon: const Icon(Icons.open_in_browser),
            onPressed: () => AppExternalLinks.open(
              context,
              '$baseUrl$_endpoint',
              forceExternal: true,
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _blocks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _error = null;
                            });
                            _load();
                          },
                          child: Text(AppLocale.tr('Повторить', 'Retry')),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_pageSubtitle != null) ...[
                        Text(
                          _pageSubtitle!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      ..._blocks.map((b) {
                        switch (b.kind) {
                          case 'h2':
                            return Padding(
                              padding: const EdgeInsets.only(top: 14, bottom: 6),
                              child: Text(
                                b.title ?? '',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: accent,
                                ),
                              ),
                            );
                          case 'h3':
                            return Padding(
                              padding: const EdgeInsets.only(top: 10, bottom: 4),
                              child: Text(
                                b.title ?? '',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          case 'hr':
                            return const Divider(height: 24);
                          case 'team':
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              child: ListTile(
                                leading: ClipOval(
                                  child: b.imageUrl != null
                                      ? CachedNetImage(
                                          url: b.imageUrl!,
                                          sessionCookie: '',
                                          width: 48,
                                          height: 48,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const Icon(Icons.person, size: 32),
                                        )
                                      : const CircleAvatar(
                                          child: Icon(Icons.person),
                                        ),
                                ),
                                title: Text(
                                  b.title ?? '',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: (b.subtitle ?? '').isNotEmpty
                                    ? Text(b.subtitle!)
                                    : null,
                              ),
                            );
                          case 'jobHeader':
                            return Padding(
                              padding: const EdgeInsets.only(top: 14, bottom: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.title ?? '',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: accent,
                                    ),
                                  ),
                                  if (b.badges.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: b.badges
                                          .map(
                                            (badge) => Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: theme.colorScheme.surfaceContainer,
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                badge,
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          case 'ul':
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: b.listItems.map((itemRuns) {
                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      left: 8,
                                      bottom: 5,
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('•  ', style: bodyStyle),
                                        Expanded(
                                          child: _HtmlRichText(
                                            runs: itemRuns,
                                            baseStyle: bodyStyle,
                                            linkColor: accent,
                                            onLinkTap: _handleHref,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          default:
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: _HtmlRichText(
                                runs: b.runs,
                                baseStyle: bodyStyle,
                                linkColor: accent,
                                onLinkTap: _handleHref,
                              ),
                            );
                        }
                      }),
                      const SizedBox(height: 20),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          _copyright,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _HtmlRichText extends StatefulWidget {
  final List<_SiteTextRun> runs;
  final TextStyle baseStyle;
  final Color linkColor;
  final ValueChanged<String> onLinkTap;

  const _HtmlRichText({
    required this.runs,
    required this.baseStyle,
    required this.linkColor,
    required this.onLinkTap,
  });

  @override
  State<_HtmlRichText> createState() => _HtmlRichTextState();
}

class _HtmlRichTextState extends State<_HtmlRichText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    return SelectableText.rich(
      TextSpan(
        style: widget.baseStyle,
        children: widget.runs.map((run) {
          TapGestureRecognizer? recognizer;
          if (run.href != null && run.href!.isNotEmpty) {
            recognizer = TapGestureRecognizer()
              ..onTap = () => widget.onLinkTap(run.href!);
            _recognizers.add(recognizer);
          }
          return TextSpan(
            text: run.text,
            recognizer: recognizer,
            style: TextStyle(
              fontWeight: run.bold ? FontWeight.bold : null,
              color: run.href != null ? widget.linkColor : null,
              decoration:
                  run.href != null ? TextDecoration.underline : null,
            ),
          );
        }).toList(),
      ),
    );
  }
}