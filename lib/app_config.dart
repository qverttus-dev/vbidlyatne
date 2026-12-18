import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

const String baseUrl = 'https://vbidlyatne.ru';
const String currentAppVersion = '1.0.2';
const String githubRepo = 'qverttus-dev/vbidlyatne';

final Map<String, ThemeData> appThemes = {
  'Тёмная': ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFF71AAEB),
      secondary: Color(0xFF71AAEB),
      surface: Color(0xFF232324),
      surfaceContainer: Color(0xFF2C2D2E),
    ),
    primaryColor: const Color(0xFF2C2D2E),
    scaffoldBackgroundColor: const Color(0xFF19191A),
    cardColor: const Color(0xFF232324),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF232324),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: Color(0xFF232324),
      selectedItemColor: Color(0xFF71AAEB),
      unselectedItemColor: Colors.grey,
    ),
  ),
  'Светлая': ThemeData(
    brightness: Brightness.light,
    useMaterial3: true,
    colorScheme: const ColorScheme.light(
      primary: Color(0xFF4A76A8),
      secondary: Color(0xFF4A76A8),
      surface: Colors.white,
      surfaceContainer: Color(0xFFEDEEF0),
    ),
    primaryColor: const Color(0xFF4A76A8),
    scaffoldBackgroundColor: const Color(0xFFEDEEF0),
    cardColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF4A76A8),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: Colors.white,
      selectedItemColor: Color(0xFF4A76A8),
      unselectedItemColor: Colors.grey,
    ),
  ),
  'AMOLED': ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: Colors.white,
      secondary: Colors.white,
      surface: Color(0xFF121212),
      surfaceContainer: Color(0xFF1A1A1A),
    ),
    primaryColor: Colors.black,
    scaffoldBackgroundColor: Colors.black,
    cardColor: const Color(0xFF121212),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: Colors.black,
      selectedItemColor: Colors.white,
      unselectedItemColor: Colors.grey,
    ),
  ),
};

const String defaultAvatarUrl = '$baseUrl/assets/img/avatars/Default-avatar.jpg';

String fixUrl(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  if (raw.startsWith('http')) return raw;
  return '$baseUrl/${raw.replaceFirst(RegExp(r'^/'), '')}';
}

String userAvatarUrl(String? raw) {
  final u = fixUrl(raw);
  return u.isNotEmpty ? u : defaultAvatarUrl;
}

String formatServerDateTime(String raw, {bool timeOnly = false}) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  final m = RegExp(r'^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2})(:\d{2})?(Z|[+-]\d\d:?\d\d)?$')
      .firstMatch(s);
  if (m == null) return s;

  final tzSuffix = m.group(4) ?? 'Z';
  final sec = m.group(3) ?? ':00';
  final iso = '${m.group(1)}T${m.group(2)}$sec$tzSuffix';
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return s;

  final local = parsed.toLocal();
  String p2(int n) => n.toString().padLeft(2, '0');
  if (timeOnly) {
    return '${p2(local.hour)}:${p2(local.minute)}';
  }
  return '${p2(local.day)}.${p2(local.month)}.${local.year} ${p2(local.hour)}:${p2(local.minute)}';
}

class UserAvatar extends StatelessWidget {
  final String? rawUrl;
  final String sessionCookie;
  final double radius;
  final bool isGroup;

  const UserAvatar({
    super.key,
    required this.rawUrl,
    required this.sessionCookie,
    this.radius = 20,
    this.isGroup = false,
  });

  Widget _groupPlaceholder(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return CircleAvatar(
      radius: radius,
      backgroundColor: isDark ? const Color(0xFF2B2E36) : const Color(0xFFF0F2F5),
      child: Icon(
        Icons.folder_rounded,
        size: radius * 1.15,
        color: Colors.amber.shade600,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fixed = fixUrl(rawUrl);
    final url = fixed.isNotEmpty ? fixed : (isGroup ? '' : defaultAvatarUrl);
    if (url.isEmpty) {
      return isGroup
          ? _groupPlaceholder(context)
          : CircleAvatar(
              radius: radius,
              child: Icon(Icons.person, size: radius),
            );
    }
    final size = radius * 2;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: CachedNetImage(
          url: url,
          sessionCookie: sessionCookie,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) {
            if (!isGroup && url != defaultAvatarUrl) {
              return CachedNetImage(
                url: defaultAvatarUrl,
                sessionCookie: sessionCookie,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => CircleAvatar(
                  radius: radius,
                  child: Icon(Icons.person, size: radius),
                ),
              );
            }
            return isGroup
                ? _groupPlaceholder(context)
                : CircleAvatar(
                    radius: radius,
                    child: Icon(Icons.person, size: radius),
                  );
          },
        ),
      ),
    );
  }
}

class MediaSanitizer {
  static final _rand = Random();

  static String randomFileName(String ext) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final r = 10000 + _rand.nextInt(90000);
    final cleanExt = ext.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
    return cleanExt.isEmpty ? 'media_${ts}_$r' : 'media_${ts}_$r.$cleanExt';
  }

  static Uint8List stripImageMetadata(Uint8List bytes, String ext) {
    try {
      switch (ext.toLowerCase()) {
        case 'jpg':
        case 'jpeg':
          return _stripJpeg(bytes);
        case 'png':
          return _stripPng(bytes);
        case 'webp':
          return _stripWebp(bytes);
        case 'gif':
          return _stripGif(bytes);
        default:
          return bytes;
      }
    } catch (_) {
      return bytes;
    }
  }

  static Uint8List _stripJpeg(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return b;
    final out = BytesBuilder(copy: false)..add([0xFF, 0xD8]);
    int i = 2;
    while (i < b.length) {
      while (i < b.length && b[i] != 0xFF) {
        i++;
      }
      if (i + 1 >= b.length) break;
      while (i + 1 < b.length && b[i + 1] == 0xFF) {
        i++;
      }
      if (i + 1 >= b.length) break;
      final marker = b[i + 1];
      if (marker == 0xDA || marker == 0xD9) {
        out.add(b.sublist(i));
        return out.toBytes();
      }
      if (marker == 0x00 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
        out.add([0xFF, marker]);
        i += 2;
        continue;
      }
      if (i + 3 >= b.length) return b;
      final segLen = (b[i + 2] << 8) | b[i + 3];
      if (segLen < 2 || i + 2 + segLen > b.length) return b;
      final isMeta = (marker >= 0xE1 && marker <= 0xEF) || marker == 0xFE;
      if (!isMeta) {
        out.add(b.sublist(i, i + 2 + segLen));
      }
      i += 2 + segLen;
    }
    return out.toBytes();
  }

  static Uint8List _stripPng(Uint8List b) {
    const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    if (b.length < 8) return b;
    for (int k = 0; k < 8; k++) {
      if (b[k] != sig[k]) return b;
    }
    const drop = {'tEXt', 'zTXt', 'iTXt', 'eXIf', 'tIME'};
    final out = BytesBuilder(copy: false)..add(sig);
    int i = 8;
    while (i + 12 <= b.length) {
      final len = (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
      if (len < 0 || i + 12 + len > b.length) return b;
      final type = ascii.decode(b.sublist(i + 4, i + 8), allowInvalid: true);
      if (!drop.contains(type)) {
        out.add(b.sublist(i, i + 12 + len));
      }
      i += 12 + len;
    }
    return out.toBytes();
  }

  static Uint8List _stripWebp(Uint8List b) {
    if (b.length < 12) return b;
    if (ascii.decode(b.sublist(0, 4), allowInvalid: true) != 'RIFF' ||
        ascii.decode(b.sublist(8, 12), allowInvalid: true) != 'WEBP') {
      return b;
    }
    final out = BytesBuilder(copy: false)..add(b.sublist(0, 12));
    int i = 12;
    while (i + 8 <= b.length) {
      final fourCC = ascii.decode(b.sublist(i, i + 4), allowInvalid: true);
      final size = b[i + 4] | (b[i + 5] << 8) | (b[i + 6] << 16) | (b[i + 7] << 24);
      if (size < 0) return b;
      final padded = size + (size.isOdd ? 1 : 0);
      if (i + 8 + padded > b.length) return b;
      if (fourCC != 'EXIF' && fourCC != 'XMP ') {
        final chunk = Uint8List.fromList(b.sublist(i, i + 8 + padded));
        if (fourCC == 'VP8X' && size >= 10) {
          chunk[8] = chunk[8] & ~0x0C;
        }
        out.add(chunk);
      }
      i += 8 + padded;
    }
    final res = out.toBytes();
    final riffSize = res.length - 8;
    res[4] = riffSize & 0xFF;
    res[5] = (riffSize >> 8) & 0xFF;
    res[6] = (riffSize >> 16) & 0xFF;
    res[7] = (riffSize >> 24) & 0xFF;
    return res;
  }

  static Uint8List _stripGif(Uint8List b) {
    if (b.length < 13) return b;
    final hdr = ascii.decode(b.sublist(0, 6), allowInvalid: true);
    if (hdr != 'GIF87a' && hdr != 'GIF89a') return b;
    final out = BytesBuilder(copy: false);
    int i = 13;
    if ((b[10] & 0x80) != 0) {
      final gctSize = 3 * (1 << ((b[10] & 0x07) + 1));
      i += gctSize;
    }
    if (i > b.length) return b;
    out.add(b.sublist(0, i));

    int skipSubBlocks(int pos) {
      while (pos < b.length) {
        final sz = b[pos];
        pos++;
        if (sz == 0) return pos;
        pos += sz;
        if (pos > b.length) return -1;
      }
      return -1;
    }

    while (i < b.length) {
      final tag = b[i];
      if (tag == 0x3B) {
        out.addByte(0x3B);
        return out.toBytes();
      }
      if (tag == 0x2C) {
        if (i + 10 >= b.length) return b;
        int end = i + 10;
        if ((b[i + 9] & 0x80) != 0) {
          end += 3 * (1 << ((b[i + 9] & 0x07) + 1));
        }
        if (end >= b.length) return b;
        end++;
        final next = skipSubBlocks(end);
        if (next < 0) return b;
        out.add(b.sublist(i, next));
        i = next;
      } else if (tag == 0x21) {
        if (i + 2 >= b.length) return b;
        final label = b[i + 1];
        if (label == 0xFE) {
          final next = skipSubBlocks(i + 2);
          if (next < 0) return b;
          i = next;
        } else if (label == 0xFF) {
          if (i + 3 >= b.length) return b;
          final blkLen = b[i + 2];
          if (i + 3 + blkLen > b.length) return b;
          final appId = ascii.decode(b.sublist(i + 3, i + 3 + blkLen), allowInvalid: true);
          final next = skipSubBlocks(i + 3 + blkLen);
          if (next < 0) return b;
          if (appId.startsWith('NETSCAPE') || appId.startsWith('ANIMEXTS')) {
            out.add(b.sublist(i, next));
          }
          i = next;
        } else {
          final next = skipSubBlocks(i + 2);
          if (next < 0) return b;
          out.add(b.sublist(i, next));
          i = next;
        }
      } else {
        return b;
      }
    }
    return out.toBytes();
  }
}

class ApiClient {
  static String timezoneOverride = 'auto';
  static bool stripUploadMetadata = true;

  static String resolveIanaTimezone() {
    if (timezoneOverride != 'auto' && timezoneOverride.isNotEmpty) {
      return timezoneOverride;
    }
    final offsetMin = DateTime.now().timeZoneOffset.inMinutes;
    if (offsetMin == 5 * 60 + 30) return 'Asia/Kolkata';
    if (offsetMin == 3 * 60 + 30) return 'Asia/Tehran';
    final hours = (offsetMin / 60).round();
    const map = <int, String>{
      -8: 'America/Los_Angeles',
      -7: 'America/Denver',
      -6: 'America/Chicago',
      -5: 'America/New_York',
      -4: 'America/Halifax',
      -3: 'America/Sao_Paulo',
      0: 'UTC',
      1: 'Europe/Berlin',
      2: 'Europe/Kaliningrad',
      3: 'Europe/Moscow',
      4: 'Europe/Samara',
      5: 'Asia/Yekaterinburg',
      6: 'Asia/Omsk',
      7: 'Asia/Novosibirsk',
      8: 'Asia/Irkutsk',
      9: 'Asia/Yakutsk',
      10: 'Asia/Vladivostok',
      11: 'Asia/Magadan',
      12: 'Asia/Kamchatka',
    };
    if (map.containsKey(hours)) return map[hours]!;
    if (hours > 0) return 'Etc/GMT-$hours';
    if (hours < 0) return 'Etc/GMT+${-hours}';
    return 'UTC';
  }

  static String withTimezoneCookie(String rawCookie) {
    final clean = rawCookie.trim();
    final tz = Uri.encodeComponent(resolveIanaTimezone());
    if (clean.isEmpty) return 'vb_tz=$tz';
    if (clean.contains('vb_tz=')) return clean;
    return '$clean; vb_tz=$tz';
  }

  static String extractSessionCookie(String? rawCookie) {
    if (rawCookie == null || rawCookie.isEmpty) return '';
    final matches = RegExp(r'PHPSESSID=[^;,\s]+').allMatches(rawCookie);
    if (matches.isNotEmpty) {
      return matches.last.group(0)!;
    }
    return rawCookie.split(';').first.trim();
  }

  static Future<void> _captureUserIdIfPresent(String body, SharedPreferences prefs) async {
    final m = RegExp(r'window\.(?:currentUserId|__currentUserId)\s*=\s*(\d+)').firstMatch(body);
    if (m != null) {
      final uid = m.group(1) ?? '';
      if (uid.isNotEmpty && prefs.getString('cfg_my_user_id') != uid) {
        await prefs.setString('cfg_my_user_id', uid);
      }
    }
  }

  static bool _isSessionExpired(http.Response res, bool expectJson) {
    final bodyTrim = res.body.trimLeft();
    return (expectJson && bodyTrim.startsWith('<')) ||
        res.body.contains('action="/pages/auth/login.php');
  }

  static Future<String?> reLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString('saved_email') ?? '';
    final password = prefs.getString('saved_password') ?? '';
    if (email.isEmpty || password.isEmpty) return null;

    final url = Uri.parse('$baseUrl/pages/auth/login.php?tab=login');
    final request = http.Request('POST', url)
      ..followRedirects = false
      ..bodyFields = {'email': email, 'password': password, 'login': '1'};

    final response = await http.Response.fromStream(await request.send());
    final rawCookie = response.headers['set-cookie'];
    final cookie = extractSessionCookie(rawCookie);
    if (cookie.contains('PHPSESSID')) {
      await prefs.setString('session_cookie', cookie);
      return cookie;
    }
    return null;
  }

  static Future<http.Response> get(String url, String currentCookie,
      {bool expectJson = false}) async {
    final prefs = await SharedPreferences.getInstance();
    String cookie = prefs.getString('session_cookie') ?? currentCookie;

    var res = await http
        .get(Uri.parse(url), headers: {'Cookie': withTimezoneCookie(cookie)})
        .timeout(const Duration(seconds: 12));

    if (_isSessionExpired(res, expectJson)) {
      final newCookie = await reLogin();
      if (newCookie != null) {
        res = await http
            .get(Uri.parse(url), headers: {'Cookie': withTimezoneCookie(newCookie)})
            .timeout(const Duration(seconds: 12));
      }
    }
    if (res.statusCode == 200 && !expectJson) {
      await _captureUserIdIfPresent(res.body, prefs);
    }
    return res;
  }

  static Future<http.Response> post(
    String url,
    String currentCookie, {
    Object? body,
    Map<String, String>? extraHeaders,
    bool expectJson = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    String cookie = prefs.getString('session_cookie') ?? currentCookie;

    Future<http.Response> send(String ck) => http
        .post(
          Uri.parse(url),
          headers: {'Cookie': withTimezoneCookie(ck), ...?extraHeaders},
          body: body,
        )
        .timeout(const Duration(seconds: 15));

    var res = await send(cookie);
    if (_isSessionExpired(res, expectJson)) {
      final newCookie = await reLogin();
      if (newCookie != null) {
        res = await send(newCookie);
      }
    }
    return res;
  }

  static Future<http.Response> multipartPost(
    String url,
    String currentCookie, {
    required Map<String, String> fields,
    required List<MapEntry<String, String>> files,
    bool expectJson = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    String cookie = prefs.getString('session_cookie') ?? currentCookie;

    Future<http.Response> send(String ck) async {
      final req = http.MultipartRequest('POST', Uri.parse(url));
      req.headers['Cookie'] = withTimezoneCookie(ck);
      req.fields.addAll(fields);
      for (final f in files) {
        if (stripUploadMetadata) {
          final file = File(f.value);
          final rawBytes = await file.readAsBytes();
          final ext = f.value.contains('.')
              ? f.value.split('.').last.toLowerCase()
              : '';
          final cleanBytes = MediaSanitizer.stripImageMetadata(rawBytes, ext);
          final safeName = MediaSanitizer.randomFileName(ext);
          req.files.add(
            http.MultipartFile.fromBytes(f.key, cleanBytes, filename: safeName),
          );
        } else {
          req.files.add(await http.MultipartFile.fromPath(f.key, f.value));
        }
      }
      return http.Response.fromStream(await req.send())
          .timeout(const Duration(seconds: 30));
    }

    var res = await send(cookie);
    if (_isSessionExpired(res, expectJson)) {
      final newCookie = await reLogin();
      if (newCookie != null) {
        res = await send(newCookie);
      }
    }
    return res;
  }

  static const MethodChannel _mediaChannel =
      MethodChannel('dev.qverttus.vbidlyatne/media');

  static String _sanitizeFileName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isNotEmpty
        ? cleaned
        : 'file_${DateTime.now().millisecondsSinceEpoch}';
  }

  static String _mimeTypeForFileName(
    String fileName, {
    bool isImage = false,
    bool isVideo = false,
  }) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.mp4')) return 'video/mp4';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.mkv')) return 'video/x-matroska';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.json')) return 'application/json';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.txt')) return 'text/plain';
    if (isVideo) return 'video/mp4';
    if (isImage) return 'image/jpeg';
    return 'application/octet-stream';
  }

  static Future<String> saveMediaToGallery(
    String rawName,
    List<int> bytes, {
    bool isVideo = false,
  }) async {
    String cleanName = _sanitizeFileName(rawName);
    final lower = cleanName.toLowerCase();
    if (isVideo) {
      if (!lower.endsWith('.mp4') &&
          !lower.endsWith('.mov') &&
          !lower.endsWith('.webm') &&
          !lower.endsWith('.mkv')) {
        cleanName = '$cleanName.mp4';
      }
    } else {
      if (!lower.endsWith('.jpg') &&
          !lower.endsWith('.jpeg') &&
          !lower.endsWith('.png') &&
          !lower.endsWith('.gif') &&
          !lower.endsWith('.webp')) {
        cleanName = '$cleanName.jpg';
      }
    }

    final tempDir = await getTemporaryDirectory();
    final tmpFile = File(
      '${tempDir.path}/vb_tmp_${DateTime.now().millisecondsSinceEpoch}_$cleanName',
    );
    await tmpFile.writeAsBytes(bytes);
    try {
      final saved = await _mediaChannel.invokeMethod<String>(
        'saveToMediaStore',
        {
          'sourcePath': tmpFile.path,
          'fileName': cleanName,
          'kind': isVideo ? 'video' : 'image',
          'mimeType': _mimeTypeForFileName(
            cleanName,
            isImage: !isVideo,
            isVideo: isVideo,
          ),
        },
      );
      if (saved == null || saved.isEmpty) {
        throw Exception('Empty MediaStore path');
      }
      return saved;
    } finally {
      if (await tmpFile.exists()) {
        await tmpFile.delete().catchError((_) => tmpFile);
      }
    }
  }

  static Future<File> saveDownloadedFile(String fileName, List<int> bytes) async {
    final cleanName = _sanitizeFileName(fileName);
    final appDir = (await getExternalStorageDirectory()) ??
        await getApplicationDocumentsDirectory();
    final file = File('${appDir.path}/$cleanName');
    await file.writeAsBytes(bytes);

    if (Platform.isAndroid) {
      try {
        await _mediaChannel.invokeMethod<String>(
          'saveToMediaStore',
          {
            'sourcePath': file.path,
            'fileName': cleanName,
            'kind': 'download',
            'mimeType': _mimeTypeForFileName(cleanName),
          },
        );
      } catch (_) {}
    }

    return file;
  }

  static Future<void> downloadAndOpen(
    BuildContext context,
    String url,
    String currentCookie, {
    String? fileName,
  }) async {
    try {
      final res = await get(url, currentCookie);
      if (res.statusCode == 200) {
        final rawName = (fileName != null && fileName.isNotEmpty)
            ? fileName
            : Uri.decodeFull(url.split('/').last.split('?').first);
        final safeName = rawName.isNotEmpty
            ? rawName
            : 'file_${DateTime.now().millisecondsSinceEpoch}';
        final file = await saveDownloadedFile(safeName, res.bodyBytes);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocale.tr('Сохранено: ${file.path}', 'Saved: ${file.path}'))),
          );
        }
        await OpenFilex.open(file.path);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocale.tr(
              'Ошибка скачивания (${res.statusCode})',
              'Download error (${res.statusCode})',
            )),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка: $e', 'Error: $e'))),
        );
      }
    }
  }

  static Future<void> checkAndInstallOta(BuildContext context) async {
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'),
      );
      if (res.statusCode != 200) return;

      final data = jsonDecode(res.body);
      final rawTag = (data['tag_name']?.toString() ?? '').trim();
      final latestTag = rawTag.replaceFirst(RegExp(r'^v', caseSensitive: false), '');
      final assets = (data['assets'] as List<dynamic>?) ?? [];
      if (latestTag.isEmpty || latestTag == currentAppVersion || assets.isEmpty) {
        return;
      }

      final ver = Platform.version.toLowerCase();
      String preferredAbi = '';
      if (ver.contains('arm64') || ver.contains('aarch64')) {
        preferredAbi = 'arm64-v8a';
      } else if (ver.contains('x86_64') || ver.contains('x64')) {
        preferredAbi = 'x86_64';
      } else if (ver.contains('arm')) {
        preferredAbi = 'armeabi-v7a';
      }

      final apkList = assets
          .cast<Map<String, dynamic>?>()
          .where((a) => (a?['name']?.toString().toLowerCase() ?? '').endsWith('.apk'))
          .toList();

      Map<String, dynamic>? apkAsset;
      if (preferredAbi.isNotEmpty) {
        apkAsset = apkList.firstWhere(
          (a) => (a?['name']?.toString().toLowerCase() ?? '').contains(preferredAbi),
          orElse: () => null,
        );
      }
      apkAsset ??= apkList.firstWhere(
        (a) {
          final n = a?['name']?.toString().toLowerCase() ?? '';
          return !n.contains('arm64') && !n.contains('armeabi') && !n.contains('x86');
        },
        orElse: () => apkList.isNotEmpty ? apkList.first : null,
      );
      final apkUrl = apkAsset?['browser_download_url']?.toString() ?? '';
      if (apkUrl.isEmpty || !context.mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _OtaUpdateDialog(version: latestTag, apkUrl: apkUrl),
      );
    } catch (_) {}
  }
}

class _OtaUpdateDialog extends StatefulWidget {
  final String version;
  final String apkUrl;
  const _OtaUpdateDialog({required this.version, required this.apkUrl});

  @override
  State<_OtaUpdateDialog> createState() => _OtaUpdateDialogState();
}

class _OtaUpdateDialogState extends State<_OtaUpdateDialog> {
  bool _downloading = false;
  String _status = '';

  Future<void> _startDownloadAndInstall() async {
    setState(() {
      _downloading = true;
      _status = AppLocale.tr('Скачивание обновления', 'Downloading update');
    });

    try {
      final res = await http.get(Uri.parse(widget.apkUrl));
      if (res.statusCode == 200) {
        final tempDir = await getTemporaryDirectory();
        final apkFile = File('${tempDir.path}/vb_update_${widget.version}.apk');
        await apkFile.writeAsBytes(res.bodyBytes);
        setState(() => _status = AppLocale.tr('Запуск установщика', 'Launching installer'));
        await OpenFilex.open(apkFile.path);
        if (mounted) Navigator.pop(context);
      } else {
        setState(() {
          _downloading = false;
          _status = AppLocale.tr(
            'Ошибка загрузки (${res.statusCode})',
            'Download error (${res.statusCode})',
          );
        });
      }
    } catch (e) {
      setState(() {
        _downloading = false;
        _status = AppLocale.tr('Ошибка: $e', 'Error: $e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(AppLocale.tr(
        'Доступно обновление ${widget.version}',
        'Update ${widget.version} available',
      )),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AppLocale.tr(
            'Новая версия готова к установке прямо внутри приложения',
            'A new version is ready to install right inside the app',
          )),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_status, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
          if (_downloading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
        ],
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocale.tr('Позже', 'Later')),
          ),
        if (!_downloading)
          ElevatedButton(
            onPressed: _startDownloadAndInstall,
            child: Text(AppLocale.tr('Обновить сейчас', 'Update now')),
          ),
      ],
    );
  }
}

class CommentItem {
  final String? id;
  final String? parentId;
  final String? rootId;
  final String? userId;
  final String username;
  final String avatar;
  final String content;
  final String createdAt;
  final String? replyToName;
  final int depth;
  final bool canDelete;

  CommentItem({
    this.id,
    this.parentId,
    this.rootId,
    this.userId,
    required this.username,
    required this.avatar,
    required this.content,
    this.createdAt = '',
    this.replyToName,
    this.depth = 0,
    this.canDelete = false,
  });

  factory CommentItem.fromJson(Map<String, dynamic> json) {
    final rawDate = (json['created_at'] ?? json['date'] ?? json['time'])?.toString() ?? '';
    final rawDel = json['can_delete'];
    return CommentItem(
      id: json['id']?.toString(),
      parentId: json['parent_id']?.toString(),
      rootId: json['root_id']?.toString(),
      userId: (json['user_id'] ?? json['author_id'] ?? json['uid'])?.toString(),
      username: json['username']?.toString() ?? AppLocale.tr('Пользователь', 'User'),
      avatar: fixUrl(json['avatar']?.toString()),
      content: json['content']?.toString() ?? '',
      createdAt: formatServerDateTime(rawDate),
      replyToName: json['reply_to_name']?.toString(),
      depth: int.tryParse(json['depth']?.toString() ?? '0') ?? 0,
      canDelete: rawDel == true || rawDel == 1 || rawDel?.toString() == '1',
    );
  }
}

String _extractFileNameFromUrl(String url) {
  final raw = url.split('/').last.split('?').first;
  if (raw.isEmpty) return AppLocale.tr('Файл', 'File');
  final decoded = Uri.decodeFull(raw);
  final m = RegExp(r'^[0-9a-f]{10,16}_(.+)$').firstMatch(decoded);
  return m != null ? m.group(1)! : decoded;
}

class Post {
  final int id;
  final String content;
  final String createdAt;
  final String authorName;
  final String? authorId;
  final String authorAvatar;
  final String? groupId;
  final String? groupName;
  final bool postAsGroup;
  final List<String> images;
  final List<String> videos;
  final List<Map<String, String>> audios;
  final List<Map<String, String>> documents;
  int likes;
  int dislikes;
  String? userReaction;
  final List<CommentItem> comments;
  final bool hasNext;
  final bool hasPrev;
  final int currentPosition;
  final int totalPosts;

  Post({
    required this.id,
    required this.content,
    required this.createdAt,
    required this.authorName,
    this.authorId,
    required this.authorAvatar,
    this.groupId,
    this.groupName,
    required this.postAsGroup,
    required this.images,
    required this.videos,
    required this.audios,
    required this.documents,
    required this.likes,
    required this.dislikes,
    this.userReaction,
    required this.comments,
    required this.hasNext,
    required this.hasPrev,
    required this.currentPosition,
    required this.totalPosts,
  });

  factory Post.fromJson(Map<String, dynamic> json) {
    final mediaList = (json['media'] as List<dynamic>?) ?? [];
    final imageUrls = mediaList
        .where((m) => m['media_type'] == 'image' || m['media_type'] == 'gif')
        .map((m) => fixUrl(m['media_path']?.toString()))
        .where((u) => u.isNotEmpty)
        .toList();
    final videoUrls = mediaList
        .where((m) => m['media_type'] == 'video')
        .map((m) => fixUrl(m['media_path']?.toString()))
        .where((u) => u.isNotEmpty)
        .toList();
    final audioItems = <Map<String, String>>[];
    final docItems = <Map<String, String>>[];
    for (final m in mediaList) {
      final type = m['media_type']?.toString() ?? '';
      final url = fixUrl(m['media_path']?.toString());
      if (url.isEmpty) continue;
      if (type == 'audio') {
        audioItems.add({
          'title': _extractFileNameFromUrl(url),
          'url': Uri.encodeFull(url),
        });
      } else if (!['image', 'gif', 'video'].contains(type)) {
        docItems.add({
          'name': _extractFileNameFromUrl(url),
          'url': Uri.encodeFull(url),
        });
      }
    }

    final commentsList = (json['comments'] as List<dynamic>?) ?? [];
    final parsedComments = commentsList.map((c) => CommentItem.fromJson(c)).toList();

    final rawAsGroup = json['post_as_group'];
    final isPostAsGroup =
        rawAsGroup == true || rawAsGroup == 1 || rawAsGroup?.toString() == '1';

    final rawGroupId = json['group_id']?.toString().trim();
    final parsedGroupId = (rawGroupId != null &&
            rawGroupId.isNotEmpty &&
            rawGroupId != '0' &&
            rawGroupId != 'null')
        ? rawGroupId
        : null;

    final rawAvatar = isPostAsGroup
        ? json['group_avatar']?.toString()
        : json['author_avatar']?.toString();

    return Post(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      content: json['content']?.toString() ?? '',
      createdAt: formatServerDateTime(json['created_at']?.toString() ?? ''),
      authorName: isPostAsGroup
          ? (json['group_name']?.toString() ?? AppLocale.tr('Сообщество', 'Group'))
          : (json['author_name']?.toString() ?? AppLocale.tr('Неизвестный', 'Unknown')),
      authorId: (json['author_id'] ?? json['user_id'])?.toString(),
      authorAvatar: fixUrl(rawAvatar),
      groupId: parsedGroupId,
      groupName: json['group_name']?.toString(),
      postAsGroup: isPostAsGroup,
      images: imageUrls,
      videos: videoUrls,
      audios: audioItems,
      documents: docItems,
      likes: int.tryParse(json['reactions']?['likes']?.toString() ?? '0') ?? 0,
      dislikes: int.tryParse(json['reactions']?['dislikes']?.toString() ?? '0') ?? 0,
      userReaction: json['reactions']?['user_reaction']?.toString(),
      comments: parsedComments,
      hasNext: json['navigation']?['has_next'] == true,
      hasPrev: json['navigation']?['has_prev'] == true,
      currentPosition: int.tryParse(json['navigation']?['current_position']?.toString() ?? '0') ?? 0,
      totalPosts: int.tryParse(json['navigation']?['total_posts']?.toString() ?? '0') ?? 0,
    );
  }
}

class VbWebSocketService {
  VbWebSocketService._();
  static final VbWebSocketService instance = VbWebSocketService._();

  WebSocket? _socket;
  bool _connecting = false;
  bool _authenticated = false;
  String? _cookie;
  String _wsUrl = '';
  String _wsToken = '';
  int? _activeConversationId;
  int _reconnectDelaySec = 2;
  Timer? _reconnectTimer;

  final StreamController<Map<String, dynamic>> _eventsCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get events => _eventsCtrl.stream;
  bool get isConnected =>
      _authenticated && _socket != null && _socket!.readyState == WebSocket.open;

  void updateCredentialsFromHtml(String html, String cookie) {
    _cookie = cookie;
    final urlMatch = RegExp(r'window\.__wsUrl\s*=\s*"([^"]+)"').firstMatch(html);
    final tokMatch = RegExp(r'window\.__wsToken\s*=\s*"([^"]+)"').firstMatch(html);
    final parsedUrl = (urlMatch?.group(1) ?? '').replaceAll(r'\/', '/');
    final parsedTok = tokMatch?.group(1) ?? '';
    if (parsedUrl.isNotEmpty) _wsUrl = parsedUrl;
    if (parsedTok.isNotEmpty) _wsToken = parsedTok;
  }

  Future<void> ensureConnected(String cookie) async {
    _cookie = cookie;
    if (isConnected || _connecting) return;
    _connecting = true;
    try {
      if (_wsUrl.isEmpty || _wsToken.isEmpty) {
        final res = await ApiClient.get('$baseUrl/pages/messages/messages.php', cookie);
        if (res.statusCode == 200) {
          updateCredentialsFromHtml(res.body, cookie);
        }
      }
      if (_wsUrl.isEmpty || _wsToken.isEmpty) {
        _connecting = false;
        _scheduleReconnect();
        return;
      }

      _socket = await WebSocket.connect(
        _wsUrl,
        headers: {'Cookie': ApiClient.withTimezoneCookie(cookie)},
      ).timeout(const Duration(seconds: 10));

      _reconnectDelaySec = 2;
      _authenticated = false;
      _socket!.listen(
        _onRawMessage,
        onDone: _handleClose,
        onError: (_) => _handleClose(),
      );
      _sendRaw({'type': 'auth', 'token': _wsToken});
    } catch (_) {
      _socket = null;
      _authenticated = false;
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _onRawMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map) return;
      final msg = Map<String, dynamic>.from(decoded);
      if (msg['type'] == 'auth_ok') {
        _authenticated = true;
        if (_activeConversationId != null) {
          _sendRaw({'type': 'join', 'conversation_id': _activeConversationId});
        }
      }
      _eventsCtrl.add(msg);
    } catch (_) {}
  }

  void _handleClose() {
    _authenticated = false;
    _wsToken = '';
    _socket = null;
    if (_cookie != null) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_cookie == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: _reconnectDelaySec), () {
      _reconnectDelaySec = (_reconnectDelaySec * 2).clamp(2, 30);
      if (_cookie != null) {
        ensureConnected(_cookie!);
      }
    });
  }

  void _sendRaw(Map<String, dynamic> data) {
    if (_socket != null && _socket!.readyState == WebSocket.open) {
      _socket!.add(jsonEncode(data));
    }
  }

  void joinConversation(int convId) {
    _activeConversationId = convId;
    if (_authenticated) {
      _sendRaw({'type': 'join', 'conversation_id': convId});
    }
  }

  void leaveConversation(int convId) {
    if (_activeConversationId == convId) {
      _activeConversationId = null;
    }
    if (_authenticated) {
      _sendRaw({'type': 'leave', 'conversation_id': convId});
    }
  }

  void sendTyping(int convId, String state) {
    if (_authenticated) {
      _sendRaw({'type': 'typing', 'conversation_id': convId, 'state': state});
    }
  }

  void disconnect() {
    _cookie = null;
    _wsToken = '';
    _activeConversationId = null;
    _authenticated = false;
    _reconnectTimer?.cancel();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }
}

class ChatDrafts {
  static String _key(int convId) => 'chat_draft_$convId';

  static Future<String> getDraft(int convId) async {
    if (convId <= 0) return '';
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(convId)) ?? '';
  }

  static Future<void> saveDraft(int convId, String text) async {
    if (convId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    if (text.trim().isEmpty) {
      await prefs.remove(_key(convId));
    } else {
      await prefs.setString(_key(convId), text);
    }
  }

  static Future<Map<int, String>> getAllDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <int, String>{};
    for (final k in prefs.getKeys()) {
      if (k.startsWith('chat_draft_')) {
        final id = int.tryParse(k.substring('chat_draft_'.length));
        final val = prefs.getString(k) ?? '';
        if (id != null && val.trim().isNotEmpty) {
          result[id] = val;
        }
      }
    }
    return result;
  }
}

class MediaCache {
  MediaCache._();
  static String? _dirPath;
  static final Map<String, File> _memFiles = {};
  static final Map<String, Future<File?>> _pending = {};

  static String _hashUrl(String url) {
    var h1 = 0x811c9dc5;
    var h2 = 0x12345678;
    for (final unit in url.codeUnits) {
      h1 = ((h1 ^ unit) * 0x01000193) & 0xFFFFFFFF;
      h2 = ((h2 * 31) + unit) & 0xFFFFFFFF;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  static String _extForUrl(String url) {
    final pathPart = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final e in ['.jpg', '.jpeg', '.png', '.gif', '.webp']) {
      if (pathPart.endsWith(e)) return e.substring(1);
    }
    return 'img';
  }

  static Future<String> _ensureDir() async {
    if (_dirPath != null) return _dirPath!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/vb_media_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    _dirPath = dir.path;
    return _dirPath!;
  }

  static File? getCachedSync(String url) {
    if (url.isEmpty) return null;
    final mem = _memFiles[url];
    if (mem != null && mem.existsSync()) return mem;
    if (_dirPath != null) {
      final f = File('$_dirPath/${_hashUrl(url)}.${_extForUrl(url)}');
      if (f.existsSync()) {
        _memFiles[url] = f;
        return f;
      }
    }
    return null;
  }

  static Future<File?> getOrFetch(String url, String cookie,
      {bool useAuthCookie = true}) async {
    if (url.isEmpty) return null;
    final mem = getCachedSync(url);
    if (mem != null) return mem;

    final dirPath = await _ensureDir();
    final file = File('$dirPath/${_hashUrl(url)}.${_extForUrl(url)}');
    if (await file.exists()) {
      _memFiles[url] = file;
      return file;
    }

    if (_pending.containsKey(url)) return _pending[url];

    final future = () async {
      try {
        final headers = useAuthCookie && cookie.isNotEmpty
            ? {'Cookie': ApiClient.withTimezoneCookie(cookie)}
            : <String, String>{};
        final res = await http
            .get(Uri.parse(url), headers: headers)
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          await file.writeAsBytes(res.bodyBytes, flush: false);
          _memFiles[url] = file;
          return file;
        }
      } catch (_) {}
      return null;
    }();

    _pending[url] = future;
    try {
      return await future;
    } finally {
      _pending.remove(url);
    }
  }
}

class CachedNetImage extends StatefulWidget {
  final String url;
  final String sessionCookie;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;

  const CachedNetImage({
    super.key,
    required this.url,
    required this.sessionCookie,
    this.fit,
    this.width,
    this.height,
    this.errorBuilder,
  });

  @override
  State<CachedNetImage> createState() => _CachedNetImageState();
}

class _CachedNetImageState extends State<CachedNetImage> {
  File? _file;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  @override
  void didUpdateWidget(CachedNetImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _failed = false;
      _file = null;
      _initLoad();
    }
  }

  void _initLoad() {
    final syncFile = MediaCache.getCachedSync(widget.url);
    if (syncFile != null) {
      _file = syncFile;
      return;
    }
    _fetch();
  }

  Future<void> _fetch() async {
    final target = widget.url;
    final f = await MediaCache.getOrFetch(target, widget.sessionCookie);
    if (!mounted || widget.url != target) return;
    setState(() {
      if (f != null) {
        _file = f;
        _failed = false;
      } else {
        _failed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_file != null) {
      return Image.file(
        _file!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: widget.errorBuilder,
      );
    }
    if (_failed) {
      if (widget.errorBuilder != null) {
        return widget.errorBuilder!(context, 'load_error', null);
      }
      return SizedBox(width: widget.width, height: widget.height);
    }
    return Container(
      width: widget.width,
      height: widget.height ?? 140,
      color: Colors.black12,
    );
  }
}

class OfflineCache {
  OfflineCache._();
  static String? _dirPath;

  static Future<String> _ensureDir() async {
    if (_dirPath != null) return _dirPath!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/vb_offline_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    _dirPath = dir.path;
    return _dirPath!;
  }

  static Future<void> write(String key, String content) async {
    try {
      final dirPath = await _ensureDir();
      final safe = key.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      await File('$dirPath/$safe.json').writeAsString(content);
    } catch (_) {}
  }

  static Future<String?> read(String key) async {
    try {
      final dirPath = await _ensureDir();
      final safe = key.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      final f = File('$dirPath/$safe.json');
      if (await f.exists()) return await f.readAsString();
    } catch (_) {}
    return null;
  }

  static Future<void> clearAll() async {
    try {
      final dirPath = await _ensureDir();
      final dir = Directory(dirPath);
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          await entity.delete(recursive: true).catchError((_) => entity);
        }
      }
    } catch (_) {}
  }
}

class AppLocale {
  static final ValueNotifier<String> langNotifier = ValueNotifier<String>('ru');
  static final ValueNotifier<bool> brailleNotifier = ValueNotifier<bool>(false);

  static String get lang => langNotifier.value;
  static bool get isBraille => brailleNotifier.value;

  static const Map<String, String> _brailleMap = {
    'а': '⠁', 'б': '⠃', 'в': '⠺', 'г': '⠛', 'д': '⠙', 'е': '⠑', 'ё': '⠡', 'ж': '⠚',
    'з': '⠵', 'и': '⠊', 'й': '⠯', 'к': '⠅', 'л': '⠇', 'м': '⠍', 'н': '⠝', 'о': '⠕',
    'п': '⠏', 'р': '⠗', 'с': '⠎', 'т': '⠞', 'у': '⠥', 'ф': '⠋', 'х': '⠓', 'ц': '⠉',
    'ч': '⠟', 'ш': '⠱', 'щ': '⠭', 'ъ': '⠷', 'ы': '⠮', 'ь': '⠾', 'э': '⠪', 'ю': '⠳',
    'я': '⠫',
    'a': '⠁', 'b': '⠃', 'c': '⠉', 'd': '⠙', 'e': '⠑', 'f': '⠋', 'g': '⠛', 'h': '⠓',
    'i': '⠊', 'j': '⠚', 'k': '⠅', 'l': '⠇', 'm': '⠍', 'n': '⠝', 'o': '⠕', 'p': '⠏',
    'q': '⠟', 'r': '⠗', 's': '⠎', 't': '⠞', 'u': '⠥', 'v': '⠧', 'w': '⠺', 'x': '⠭',
    'y': '⠽', 'z': '⠵',
    ' ': ' ', '.': '⠄', ',': '⠂', '!': '⠖', '?': '⠦', ':': '⠒', ';': '⠆',
    '-': '⠤', '(': '⠶', ')': '⠶',
    '0': '⠚', '1': '⠁', '2': '⠃', '3': '⠉', '4': '⠙',
    '5': '⠑', '6': '⠋', '7': '⠛', '8': '⠓', '9': '⠊',
  };

  static String toBraille(String text) {
    final sb = StringBuffer();
    for (final rune in text.toLowerCase().runes) {
      final ch = String.fromCharCode(rune);
      sb.write(_brailleMap[ch] ?? ch);
    }
    return sb.toString();
  }

  static String tr(String ru, String en) {
    final base = lang == 'en' ? en : ru;
    return isBraille ? toBraille(base) : base;
  }
}

class AppEmojiConfig {
  static final ValueNotifier<String> setNotifier = ValueNotifier<String>('system');
  static String get currentSet => setNotifier.value;

  static List<String> urlsForCluster(String cluster, String setKey) {
    if (setKey == 'system' || cluster.isEmpty) return const [];
    final runes = cluster.runes.toList();
    final noFe0fRunes = runes.where((r) => r != 0xFE0F && r != 0xFE0E).toList();
    final activeNoFe0f = noFe0fRunes.isNotEmpty ? noFe0fRunes : runes;

    final withFe0f = runes.map((r) => r.toRadixString(16)).join('-');
    final noFe0f = activeNoFe0f.map((r) => r.toRadixString(16)).join('-');
    final paddedWithFe0f =
        runes.map((r) => r.toRadixString(16).padLeft(4, '0')).join('-');
    final paddedNoFe0f =
        activeNoFe0f.map((r) => r.toRadixString(16).padLeft(4, '0')).join('-');

    List<String> datasourceUrls(String pkg, String folder) {
      final list = <String>[
        'https://cdn.jsdelivr.net/npm/$pkg/img/$folder/64/$paddedWithFe0f.png',
        if (paddedNoFe0f != paddedWithFe0f)
          'https://cdn.jsdelivr.net/npm/$pkg/img/$folder/64/$paddedNoFe0f.png',
        if (withFe0f != paddedWithFe0f)
          'https://cdn.jsdelivr.net/npm/$pkg/img/$folder/64/$withFe0f.png',
        if (noFe0f != paddedNoFe0f && noFe0f != withFe0f)
          'https://cdn.jsdelivr.net/npm/$pkg/img/$folder/64/$noFe0f.png',
      ];
      return list;
    }

    switch (setKey) {
      case 'apple':
        return datasourceUrls('emoji-datasource-apple', 'apple');
      case 'google':
        final notoHex = activeNoFe0f
            .map((r) => r.toRadixString(16).padLeft(4, '0'))
            .join('_');
        return [
          ...datasourceUrls('emoji-datasource-google', 'google'),
          'https://cdn.jsdelivr.net/gh/googlefonts/noto-emoji@main/png/72/emoji_u$notoHex.png',
        ];
      case 'facebook':
        return datasourceUrls('emoji-datasource-facebook', 'facebook');
      case 'windows':
        return [
          'https://cdn.jsdelivr.net/gh/withxat/fluentui-emoji-unicode@webp/assets/${noFe0f}_3d.webp',
          if (withFe0f != noFe0f)
            'https://cdn.jsdelivr.net/gh/withxat/fluentui-emoji-unicode@webp/assets/${withFe0f}_3d.webp',
          'https://cdn.jsdelivr.net/gh/shuding/fluentui-emoji-unicode/assets/${Uri.encodeComponent(cluster)}_3d.png',
        ];
      case 'twemoji':
        return [
          'https://cdn.jsdelivr.net/gh/jdecked/twemoji@latest/assets/72x72/$noFe0f.png',
          if (withFe0f != noFe0f)
            'https://cdn.jsdelivr.net/gh/jdecked/twemoji@latest/assets/72x72/$withFe0f.png',
        ];
      case 'openmoji':
        final upperNoFe0f = paddedNoFe0f.toUpperCase();
        final upperWithFe0f = paddedWithFe0f.toUpperCase();
        return [
          'https://cdn.jsdelivr.net/gh/hfg-gmuend/openmoji@latest/color/72x72/$upperNoFe0f.png',
          if (upperWithFe0f != upperNoFe0f)
            'https://cdn.jsdelivr.net/gh/hfg-gmuend/openmoji@latest/color/72x72/$upperWithFe0f.png',
        ];
      default:
        return const [];
    }
  }
}

class _EmojiToken {
  final String text;
  final bool isEmoji;
  const _EmojiToken(this.text, this.isEmoji);
}

bool _isEmojiBaseRune(int r) {
  if (r >= 0x1F3FB && r <= 0x1F3FF) return false;
  if (r >= 0x1F300 && r <= 0x1FAFF) return true;
  if (r >= 0x1F170 && r <= 0x1F251) return true;
  if (r == 0x1F004 || r == 0x1F0CF) return true;
  if (r >= 0x2600 && r <= 0x27BF) return true;
  if (r == 0x231A || r == 0x231B || r == 0x2328 || r == 0x23CF) return true;
  if (r >= 0x23E9 && r <= 0x23F3) return true;
  if (r >= 0x23F8 && r <= 0x23FA) return true;
  if (r == 0x24C2 || r == 0x25AA || r == 0x25AB || r == 0x25B6 || r == 0x25C0) return true;
  if (r >= 0x25FB && r <= 0x25FE) return true;
  if (r == 0x2934 || r == 0x2935 || (r >= 0x2B05 && r <= 0x2B07)) return true;
  if (r == 0x2B1B || r == 0x2B1C || r == 0x2B50 || r == 0x2B55) return true;
  if (r == 0x3030 || r == 0x303D || r == 0x3297 || r == 0x3299) return true;
  return false;
}

List<_EmojiToken> _tokenizeEmojiText(String input) {
  final runes = input.runes.toList();
  final tokens = <_EmojiToken>[];
  final buf = <int>[];
  int i = 0;

  void flushPlain() {
    if (buf.isNotEmpty) {
      tokens.add(_EmojiToken(String.fromCharCodes(buf), false));
      buf.clear();
    }
  }

  while (i < runes.length) {
    final r = runes[i];
    int end = -1;

    if (((r >= 0x30 && r <= 0x39) || r == 0x23 || r == 0x2A) &&
        i + 1 < runes.length) {
      if (runes[i + 1] == 0x20E3) {
        end = i + 2;
      } else if (runes[i + 1] == 0xFE0F &&
          i + 2 < runes.length &&
          runes[i + 2] == 0x20E3) {
        end = i + 3;
      }
    } else if (r >= 0x1F1E6 &&
        r <= 0x1F1FF &&
        i + 1 < runes.length &&
        runes[i + 1] >= 0x1F1E6 &&
        runes[i + 1] <= 0x1F1FF) {
      end = i + 2;
    } else if ((r == 0x00A9 || r == 0x00AE || r == 0x2122 || r == 0x2139) &&
        i + 1 < runes.length &&
        runes[i + 1] == 0xFE0F) {
      end = i + 2;
    } else if (_isEmojiBaseRune(r)) {
      end = i + 1;
      while (end < runes.length) {
        final next = runes[end];
        if (next == 0xFE0F ||
            next == 0xFE0E ||
            (next >= 0x1F3FB && next <= 0x1F3FF)) {
          end++;
        } else if (next == 0x200D && end + 1 < runes.length) {
          end += 2;
        } else {
          break;
        }
      }
    }

    if (end > i) {
      flushPlain();
      tokens.add(_EmojiToken(String.fromCharCodes(runes.sublist(i, end)), true));
      i = end;
    } else {
      buf.add(r);
      i++;
    }
  }

  flushPlain();
  return tokens;
}

class _TextLinkChunk {
  final String text;
  final String? url;
  const _TextLinkChunk(this.text, {this.url});
}

class EmojiText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final String? emojiSetOverride;
  final bool enableLinks;
  final Color? linkColor;

  const EmojiText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.emojiSetOverride,
    this.enableLinks = false,
    this.linkColor,
  });

  @override
  State<EmojiText> createState() => _EmojiTextState();
}

class _EmojiTextState extends State<EmojiText> {
  static final RegExp _urlRegex = RegExp(
    r'((?:https?:\/\/|tg:\/\/)[^\s<>]+|(?:www\.|t\.me\/|telegram\.me\/|vbidlyatne\.ru)[^\s<>]*)',
    caseSensitive: false,
  );

  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  List<_TextLinkChunk> _splitLinkChunks(String input) {
    final matches = _urlRegex.allMatches(input).toList();
    if (matches.isEmpty) return [_TextLinkChunk(input)];

    final chunks = <_TextLinkChunk>[];
    var cursor = 0;

    for (final m in matches) {
      if (m.start > 0 &&
          !m.group(0)!.toLowerCase().startsWith('http') &&
          !m.group(0)!.toLowerCase().startsWith('tg://')) {
        final prev = input[m.start - 1];
        if (RegExp(r'[a-zA-Z0-9_@.]').hasMatch(prev)) {
          continue;
        }
      }

      if (m.start > cursor) {
        chunks.add(_TextLinkChunk(input.substring(cursor, m.start)));
      }

      var url = m.group(0)!;
      var suffix = '';
      while (url.isNotEmpty) {
        final last = url[url.length - 1];
        if ('.,!?;:\'"'.contains(last)) {
          suffix = '$last$suffix';
          url = url.substring(0, url.length - 1);
          continue;
        }
        if (last == ')' &&
            '('.allMatches(url).length < ')'.allMatches(url).length) {
          suffix = '$last$suffix';
          url = url.substring(0, url.length - 1);
          continue;
        }
        if ((last == ']' || last == '}') &&
            '['.allMatches(url).length < ']'.allMatches(url).length) {
          suffix = '$last$suffix';
          url = url.substring(0, url.length - 1);
          continue;
        }
        break;
      }

      if (url.isNotEmpty) {
        chunks.add(_TextLinkChunk(url, url: url));
      }
      if (suffix.isNotEmpty) {
        chunks.add(_TextLinkChunk(suffix));
      }
      cursor = m.end;
    }

    if (cursor < input.length) {
      chunks.add(_TextLinkChunk(input.substring(cursor)));
    }
    return chunks;
  }

  void _appendChunkSpans({
    required List<InlineSpan> out,
    required String chunkText,
    required String setKey,
    required double glyphSize,
    required TextStyle effectiveStyle,
    TextStyle? linkStyle,
    TapGestureRecognizer? recognizer,
  }) {
    if (setKey == 'system') {
      out.add(
        TextSpan(
          text: chunkText,
          style: linkStyle,
          recognizer: recognizer,
        ),
      );
      return;
    }

    final tokens = _tokenizeEmojiText(chunkText);
    for (final tok in tokens) {
      if (!tok.isEmoji) {
        out.add(
          TextSpan(
            text: tok.text,
            style: linkStyle,
            recognizer: recognizer,
          ),
        );
      } else {
        out.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: _EmojiGlyphImage(
                cluster: tok.text,
                setKey: setKey,
                size: glyphSize,
                fallbackStyle: effectiveStyle,
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppEmojiConfig.setNotifier,
      builder: (context, activeSet, _) {
        for (final r in _recognizers) {
          r.dispose();
        }
        _recognizers.clear();

        final setKey = widget.emojiSetOverride ?? activeSet;
        final text = widget.text;
        if (text.isEmpty) {
          return Text(
            text,
            style: widget.style,
            maxLines: widget.maxLines,
            overflow: widget.overflow,
            textAlign: widget.textAlign,
          );
        }

        final chunks = widget.enableLinks
            ? _splitLinkChunks(text)
            : [_TextLinkChunk(text)];
        final hasLinks = chunks.any((c) => c.url != null);
        final hasEmojis =
            setKey != 'system' && _tokenizeEmojiText(text).any((t) => t.isEmoji);

        if (!hasLinks && !hasEmojis) {
          return Text(
            text,
            style: widget.style,
            maxLines: widget.maxLines,
            overflow: widget.overflow,
            textAlign: widget.textAlign,
          );
        }

        final effectiveStyle = widget.style ?? DefaultTextStyle.of(context).style;
        final glyphSize =
            ((effectiveStyle.fontSize ?? 14.5) * 1.22).clamp(14.0, 42.0);
        final resolvedLinkColor =
            widget.linkColor ?? Theme.of(context).colorScheme.primary;
        final linkStyle = TextStyle(
          color: resolvedLinkColor,
          decoration: TextDecoration.underline,
          decorationColor: resolvedLinkColor,
        );

        final spans = <InlineSpan>[];
        for (final chunk in chunks) {
          TapGestureRecognizer? rec;
          if (chunk.url != null) {
            rec = TapGestureRecognizer()
              ..onTap = () => AppLinkHandler.openUrl(context, chunk.url!);
            _recognizers.add(rec);
          }
          _appendChunkSpans(
            out: spans,
            chunkText: chunk.text,
            setKey: setKey,
            glyphSize: glyphSize,
            effectiveStyle: effectiveStyle,
            linkStyle: chunk.url != null ? linkStyle : null,
            recognizer: rec,
          );
        }

        return Text.rich(
          TextSpan(style: effectiveStyle, children: spans),
          maxLines: widget.maxLines,
          overflow: widget.overflow ??
              (widget.maxLines != null
                  ? TextOverflow.ellipsis
                  : TextOverflow.clip),
          textAlign: widget.textAlign ?? TextAlign.start,
        );
      },
    );
  }
}

class _EmojiGlyphImage extends StatefulWidget {
  final String cluster;
  final String setKey;
  final double size;
  final TextStyle fallbackStyle;

  const _EmojiGlyphImage({
    required this.cluster,
    required this.setKey,
    required this.size,
    required this.fallbackStyle,
  });

  @override
  State<_EmojiGlyphImage> createState() => _EmojiGlyphImageState();
}

class _EmojiGlyphImageState extends State<_EmojiGlyphImage> {
  static final Map<String, File?> _resolved = {};
  File? _file;
  bool _failed = false;

  String get _cacheKey => '${widget.setKey}:${widget.cluster}';

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(_EmojiGlyphImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cluster != widget.cluster || oldWidget.setKey != widget.setKey) {
      _file = null;
      _failed = false;
      _init();
    }
  }

  void _init() {
    final key = _cacheKey;
    if (_resolved.containsKey(key)) {
      final cached = _resolved[key];
      if (cached != null && cached.existsSync()) {
        _file = cached;
      } else {
        _failed = true;
      }
      return;
    }

    final urls = AppEmojiConfig.urlsForCluster(widget.cluster, widget.setKey);
    for (final u in urls) {
      final syncFile = MediaCache.getCachedSync(u);
      if (syncFile != null) {
        _resolved[key] = syncFile;
        _file = syncFile;
        return;
      }
    }
    _fetch(urls, key);
  }

  Future<void> _fetch(List<String> urls, String key) async {
    for (final u in urls) {
      final f = await MediaCache.getOrFetch(u, '', useAuthCookie: false);
      if (f != null) {
        _resolved[key] = f;
        if (mounted && _cacheKey == key) {
          setState(() {
            _file = f;
            _failed = false;
          });
        }
        return;
      }
    }
    _resolved[key] = null;
    if (mounted && _cacheKey == key) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_file != null) {
      final img = Image.file(
        _file!,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Text(widget.cluster, style: widget.fallbackStyle),
      );
      if (widget.setKey == 'openmoji') {
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: Transform.scale(scale: 1.35, child: img),
        );
      }
      return img;
    }
    if (_failed) {
      return Text(widget.cluster, style: widget.fallbackStyle);
    }
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Center(
        child: Text(widget.cluster, style: widget.fallbackStyle),
      ),
    );
  }
}

class MediaAttachmentPreviewStrip extends StatelessWidget {
  final List<File> files;
  final void Function(int index) onRemove;
  final VoidCallback? onClearAll;

  const MediaAttachmentPreviewStrip({
    super.key,
    required this.files,
    required this.onRemove,
    this.onClearAll,
  });

  static bool _isImage(String ext) =>
      const {'jpg', 'jpeg', 'png', 'gif', 'webp'}.contains(ext);

  static bool _isVideo(String ext) =>
      const {'mp4', 'mov', 'm4v', 'webm', '3gp', 'mkv'}.contains(ext);

  static bool _isAudio(String ext) =>
      const {'mp3', 'wav', 'ogg', 'm4a', 'flac'}.contains(ext);

  static String _formatSize(File file) {
    try {
      final bytes = file.lengthSync();
      if (bytes < 1024) return AppLocale.tr('$bytes Б', '$bytes B');
      if (bytes < 1024 * 1024) {
        return AppLocale.tr(
          '${(bytes / 1024).toStringAsFixed(0)} КБ',
          '${(bytes / 1024).toStringAsFixed(0)} KB',
        );
      }
      return AppLocale.tr(
        '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ',
        '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB',
      );
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) return const SizedBox.shrink();
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: files.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final f = files[i];
                final name = f.path.split(Platform.pathSeparator).last;
                final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
                final isImg = _isImage(ext);
                final isVid = _isVideo(ext);
                final isAud = _isAudio(ext);
                final sizeStr = _formatSize(f);

                return GestureDetector(
                  onTap: () async {
                    final res = await showDialog<String>(
                      context: context,
                      builder: (_) => _LocalMediaPreviewDialog(file: f, ext: ext),
                    );
                    if (res == 'remove') {
                      onRemove(i);
                    }
                  },
                  child: SizedBox(
                    width: 80,
                    height: 82,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              color: Theme.of(context).colorScheme.surfaceContainer,
                              child: isImg
                                  ? Image.file(
                                      f,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const Icon(Icons.broken_image_outlined),
                                    )
                                  : Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          isVid
                                              ? Icons.videocam_rounded
                                              : isAud
                                                  ? Icons.audiotrack_rounded
                                                  : Icons.insert_drive_file_rounded,
                                          size: 26,
                                          color: accent,
                                        ),
                                        const SizedBox(height: 3),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4),
                                          child: Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(fontSize: 10),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                        if (sizeStr.isNotEmpty)
                          Positioned(
                            left: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isVid ? '▶ $sizeStr' : sizeStr,
                                style: const TextStyle(fontSize: 9, color: Colors.white),
                              ),
                            ),
                          ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: GestureDetector(
                            onTap: () => onRemove(i),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: Colors.black87,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close, size: 13, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (onClearAll != null) ...[
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined, color: Colors.red),
            tooltip: AppLocale.tr('Очистить', 'Clear'),
            onPressed: onClearAll,
          ),
        ],
      ],
    );
  }
}

class _LocalMediaPreviewDialog extends StatefulWidget {
  final File file;
  final String ext;
  const _LocalMediaPreviewDialog({required this.file, required this.ext});

  @override
  State<_LocalMediaPreviewDialog> createState() => _LocalMediaPreviewDialogState();
}

class _LocalMediaPreviewDialogState extends State<_LocalMediaPreviewDialog> {
  VideoPlayerController? _videoCtrl;
  bool _videoReady = false;

  bool get _isImage => MediaAttachmentPreviewStrip._isImage(widget.ext);
  bool get _isVideo => MediaAttachmentPreviewStrip._isVideo(widget.ext);

  @override
  void initState() {
    super.initState();
    if (_isVideo) {
      _videoCtrl = VideoPlayerController.file(widget.file)
        ..initialize().then((_) {
          if (mounted) {
            setState(() => _videoReady = true);
            _videoCtrl?.play();
          }
        }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _videoCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.file.path.split(Platform.pathSeparator).last;
    final sizeStr = MediaAttachmentPreviewStrip._formatSize(widget.file);

    return AlertDialog(
      title: Text(
        AppLocale.tr('Предпросмотр медиа', 'Media preview'),
        style: const TextStyle(fontSize: 16),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: InteractiveViewer(
                  child: Image.file(widget.file, fit: BoxFit.contain),
                ),
              ),
            )
          else if (_isVideo)
            _videoReady && _videoCtrl != null
                ? GestureDetector(
                    onTap: () => setState(() {
                      _videoCtrl!.value.isPlaying
                          ? _videoCtrl!.pause()
                          : _videoCtrl!.play();
                    }),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: AspectRatio(
                          aspectRatio: _videoCtrl!.value.aspectRatio > 0
                              ? _videoCtrl!.value.aspectRatio
                              : 16 / 9,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              VideoPlayer(_videoCtrl!),
                              if (!_videoCtrl!.value.isPlaying)
                                const CircleAvatar(
                                  radius: 26,
                                  backgroundColor: Colors.black54,
                                  child: Icon(Icons.play_arrow, color: Colors.white, size: 32),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox(
                    height: 180,
                    child: Center(child: CircularProgressIndicator()),
                  )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Icon(
                MediaAttachmentPreviewStrip._isAudio(widget.ext)
                    ? Icons.audiotrack_rounded
                    : Icons.insert_drive_file_rounded,
                size: 56,
              ),
            ),
          const SizedBox(height: 10),
          Text(
            sizeStr.isNotEmpty ? '$name ($sizeStr)' : name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 'remove'),
          child: Text(
            AppLocale.tr('Убрать', 'Remove'),
            style: const TextStyle(color: Colors.red),
          ),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocale.tr('Готово', 'Done')),
        ),
      ],
    );
  }
}

class AppLinkHandler {
  AppLinkHandler._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const MethodChannel _deepLinkChannel =
      MethodChannel('vbidlyatne/deep_links');
  static const MethodChannel _externalChannel =
      MethodChannel('vbidlyatne/external_links');

  static Future<void> Function(Uri uri)? _internalRouteHandler;
  static Future<bool> Function(Uri uri)? _guestRouteHandler;
  static Uri? _pendingInternalUri;
  static bool _deepLinksInitialized = false;

  static Future<void> initDeepLinks() async {
    if (_deepLinksInitialized) return;
    _deepLinksInitialized = true;
    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onLink') {
        final raw = call.arguments?.toString() ?? '';
        if (raw.isNotEmpty) {
          await handleIncomingDeepLink(raw);
        }
      }
    });
    try {
      final initial =
          await _deepLinkChannel.invokeMethod<String>('getInitialLink');
      if (initial != null && initial.trim().isNotEmpty) {
        await handleIncomingDeepLink(initial);
      }
    } catch (_) {}
  }

  static void setInternalRouteHandler(
      Future<void> Function(Uri uri)? handler) {
    _internalRouteHandler = handler;
    if (handler != null && _pendingInternalUri != null) {
      final pending = _pendingInternalUri!;
      _pendingInternalUri = null;
      Future.microtask(() => handler(pending));
    }
  }

  static void setGuestRouteHandler(Future<bool> Function(Uri uri)? handler) {
    _guestRouteHandler = handler;
  }

  static Uri? normalizeUri(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return null;
    if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(s)) {
      s = 'https://$s';
    }
    return Uri.tryParse(s);
  }

  static bool isVbidlyatneUri(Uri uri) {
    final host = uri.host.toLowerCase();
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') &&
        (host == 'vbidlyatne.ru' || host == 'www.vbidlyatne.ru');
  }

  static bool isTelegramVbidlyatneUrl(String url) {
    final lower = url.trim().toLowerCase();
    return lower.contains('t.me/vbidlyatne') ||
        lower.contains('tg://resolve?domain=vbidlyatne');
  }

  static String normalizeExternalUrl(String raw) {
    return toTelegramUri(raw) ?? raw.trim();
  }

  static String? toTelegramUri(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (s.toLowerCase().startsWith('tg://')) return s;

    final uri = normalizeUri(s);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host != 't.me' &&
        host != 'www.t.me' &&
        host != 'telegram.me' &&
        host != 'www.telegram.me' &&
        host != 'telegram.dog') {
      return null;
    }

    final segs = uri.pathSegments.where((e) => e.isNotEmpty).toList();
    if (segs.isEmpty) return 'tg://';

    final first = segs.first;
    if (first.startsWith('+')) {
      return 'tg://join?invite=${Uri.encodeComponent(first.substring(1))}';
    }
    if (first.toLowerCase() == 'joinchat' && segs.length >= 2) {
      return 'tg://join?invite=${Uri.encodeComponent(segs[1])}';
    }
    if (first.toLowerCase() == 'addstickers' && segs.length >= 2) {
      return 'tg://addstickers?set=${Uri.encodeComponent(segs[1])}';
    }
    if (first.toLowerCase() == 'addemoji' && segs.length >= 2) {
      return 'tg://addemoji?set=${Uri.encodeComponent(segs[1])}';
    }
    if (first.toLowerCase() == 'c' && segs.length >= 3) {
      return 'tg://privatepost?channel=${Uri.encodeComponent(segs[1])}&post=${Uri.encodeComponent(segs[2])}';
    }
    if (first.toLowerCase() == 'share') {
      return null;
    }

    final offset = (first.toLowerCase() == 's' && segs.length >= 2) ? 1 : 0;
    final domain = segs[offset];
    if (domain.isEmpty) return null;

    final postId = (segs.length > offset + 1) ? segs[offset + 1] : '';
    final buf =
        StringBuffer('tg://resolve?domain=${Uri.encodeComponent(domain)}');
    if (postId.isNotEmpty && int.tryParse(postId) != null) {
      buf.write('&post=$postId');
    }
    return buf.toString();
  }

  static String? _telegramWebFallback(String raw) {
    final trimmed = raw.trim();
    if (trimmed.toLowerCase().startsWith('tg://resolve?')) {
      final uri = Uri.tryParse(trimmed);
      final domain = uri?.queryParameters['domain'] ?? '';
      if (domain.isNotEmpty) {
        final post = uri?.queryParameters['post'] ?? '';
        return post.isNotEmpty
            ? 'https://t.me/$domain/$post'
            : 'https://t.me/$domain';
      }
    }
    final uri = normalizeUri(trimmed);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return uri.toString();
    }
    return null;
  }

  static Future<bool> openExternal(String url, {String? fallbackUrl}) async {
    try {
      return await _externalChannel.invokeMethod<bool>('openUrl', {
            'url': url,
            if (fallbackUrl != null && fallbackUrl.isNotEmpty)
              'fallbackUrl': fallbackUrl,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> handleIncomingDeepLink(String raw) async {
    final uri = normalizeUri(raw);
    if (uri == null) return;
    if (isVbidlyatneUri(uri)) {
      if (_internalRouteHandler != null) {
        await _internalRouteHandler!(uri);
        return;
      }
      if (_guestRouteHandler != null) {
        final handled = await _guestRouteHandler!(uri);
        if (handled) return;
      }
      _pendingInternalUri = uri;
      return;
    }
    await openUrl(navigatorKey.currentContext, uri.toString());
  }

  static Future<void> openUrl(
    BuildContext? context,
    String rawUrl, {
    bool forceExternal = false,
  }) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;

    final lower = trimmed.toLowerCase();
    final ctx = context ?? navigatorKey.currentContext;

    if (lower.startsWith('mailto:') ||
        lower.startsWith('tel:') ||
        lower.startsWith('intent:')) {
      final ok = await openExternal(trimmed);
      if (!ok && ctx != null && ctx.mounted) {
        await Clipboard.setData(ClipboardData(text: trimmed));
        if (!ctx.mounted) return;
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.tr('Скопировано: $trimmed', 'Copied: $trimmed'),
            ),
          ),
        );
      }
      return;
    }

    final tgUri = toTelegramUri(trimmed);
    if (tgUri != null) {
      final openedTg = await openExternal(tgUri);
      if (openedTg) return;

      final webFallback = _telegramWebFallback(trimmed);
      if (webFallback != null && ctx != null && ctx.mounted) {
        await InAppBrowserSheet.show(
          ctx,
          Uri.parse(webFallback),
          interceptTelegram: false,
        );
        return;
      }
      final fallbackOpened =
          webFallback != null && await openExternal(webFallback);
      if (!fallbackOpened && ctx != null && ctx.mounted) {
        await Clipboard.setData(ClipboardData(text: webFallback ?? trimmed));
        if (!ctx.mounted) return;
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.tr(
                'Telegram не установлен. Ссылка скопирована',
                'Telegram is not installed. Link copied',
              ),
            ),
          ),
        );
      }
      return;
    }

    final uri = normalizeUri(trimmed);
    if (uri == null) return;

    if (!forceExternal && isVbidlyatneUri(uri)) {
      if (_internalRouteHandler != null) {
        await _internalRouteHandler!(uri);
        return;
      }
      if (_guestRouteHandler != null) {
        final handled = await _guestRouteHandler!(uri);
        if (handled) return;
      }
      _pendingInternalUri = uri;
      if (ctx != null && ctx.mounted) {
        await InAppBrowserSheet.show(ctx, uri);
      }
      return;
    }

    if (forceExternal) {
      final ok = await openExternal(uri.toString());
      if (!ok && ctx != null && ctx.mounted) {
        await Clipboard.setData(ClipboardData(text: uri.toString()));
        if (!ctx.mounted) return;
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.tr(
                'Не удалось открыть ссылку. Скопировано',
                'Could not open link. Copied',
              ),
            ),
          ),
        );
      }
      return;
    }

    if (ctx != null && ctx.mounted) {
      await InAppBrowserSheet.show(ctx, uri);
      return;
    }
    await openExternal(uri.toString());
  }
}

class InAppBrowserSheet extends StatefulWidget {
  final Uri initialUri;
  final bool interceptTelegram;

  const InAppBrowserSheet({
    super.key,
    required this.initialUri,
    this.interceptTelegram = true,
  });

  static Future<void> show(
    BuildContext context,
    Uri uri, {
    bool interceptTelegram = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.94,
        child: InAppBrowserSheet(
          initialUri: uri,
          interceptTelegram: interceptTelegram,
        ),
      ),
    );
  }

  @override
  State<InAppBrowserSheet> createState() => _InAppBrowserSheetState();
}

class _InAppBrowserSheetState extends State<InAppBrowserSheet> {
  late final WebViewController _controller;
  late String _currentUrl;
  String _pageTitle = '';
  int _progress = 0;
  bool _canGoBack = false;
  bool _canGoForward = false;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUri.toString();
    _pageTitle = widget.initialUri.host;

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageStarted: (url) {
            if (mounted) setState(() => _currentUrl = url);
            _refreshNavState();
          },
          onPageFinished: (url) async {
            if (mounted) setState(() => _currentUrl = url);
            final title = await _controller.getTitle();
            if (mounted && title != null && title.trim().isNotEmpty) {
              setState(() => _pageTitle = title.trim());
            }
            _refreshNavState();
          },
          onNavigationRequest: (request) {
            final url = request.url;
            final lower = url.toLowerCase();

            if (lower.startsWith('mailto:') ||
                lower.startsWith('tel:') ||
                lower.startsWith('intent:')) {
              AppLinkHandler.openExternal(url);
              return NavigationDecision.prevent;
            }

            if (lower.startsWith('tg://') ||
                (widget.interceptTelegram &&
                    AppLinkHandler.toTelegramUri(url) != null)) {
              AppLinkHandler.openUrl(context, url);
              return NavigationDecision.prevent;
            }

            if (request.isMainFrame) {
              final navUri = Uri.tryParse(url);
              if (navUri != null &&
                  AppLinkHandler.isVbidlyatneUri(navUri) &&
                  AppLinkHandler._internalRouteHandler != null) {
                Navigator.of(context).pop();
                AppLinkHandler.openUrl(AppLinkHandler.navigatorKey.currentContext, url);
                return NavigationDecision.prevent;
              }
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(widget.initialUri);
  }

  Future<void> _refreshNavState() async {
    final back = await _controller.canGoBack();
    final forward = await _controller.canGoForward();
    if (mounted) {
      setState(() {
        _canGoBack = back;
        _canGoForward = forward;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final parsed = Uri.tryParse(_currentUrl);
    final host = (parsed?.host.isNotEmpty ?? false) ? parsed!.host : _currentUrl;
    final isHttps = parsed?.scheme.toLowerCase() == 'https';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
          _refreshNavState();
        } else if (mounted) {
          Navigator.of(context).pop();
        }
      },
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close, size: 22),
                        tooltip: AppLocale.tr('Закрыть', 'Close'),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Icon(
                        isHttps ? Icons.lock_outline : Icons.public,
                        size: 16,
                        color: isHttps ? Colors.green : Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _pageTitle.isNotEmpty ? _pageTitle : host,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              host,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_canGoBack)
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                          tooltip: AppLocale.tr('Назад', 'Back'),
                          onPressed: () async {
                            await _controller.goBack();
                            _refreshNavState();
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.refresh, size: 20),
                        tooltip: AppLocale.tr('Обновить', 'Refresh'),
                        onPressed: () => _controller.reload(),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, size: 20),
                        onSelected: (val) async {
                          if (val == 'forward' && _canGoForward) {
                            await _controller.goForward();
                            _refreshNavState();
                          } else if (val == 'copy') {
                            await Clipboard.setData(
                              ClipboardData(text: _currentUrl),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppLocale.tr(
                                      'Ссылка скопирована',
                                      'Link copied',
                                    ),
                                  ),
                                ),
                              );
                            }
                          } else if (val == 'external') {
                            await AppLinkHandler.openExternal(_currentUrl);
                          }
                        },
                        itemBuilder: (_) => [
                          if (_canGoForward)
                            PopupMenuItem(
                              value: 'forward',
                              child: Row(
                                children: [
                                  const Icon(Icons.arrow_forward, size: 18),
                                  const SizedBox(width: 8),
                                  Text(AppLocale.tr('Вперёд', 'Forward')),
                                ],
                              ),
                            ),
                          PopupMenuItem(
                            value: 'copy',
                            child: Row(
                              children: [
                                const Icon(Icons.copy, size: 18),
                                const SizedBox(width: 8),
                                Text(AppLocale.tr('Копировать ссылку', 'Copy link')),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'external',
                            child: Row(
                              children: [
                                const Icon(Icons.open_in_browser, size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  AppLocale.tr(
                                    'Открыть в браузере',
                                    'Open in browser',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_progress > 0 && _progress < 100)
              LinearProgressIndicator(
                value: _progress / 100.0,
                minHeight: 2.5,
              ),
            Expanded(
              child: WebViewWidget(controller: _controller),
            ),
          ],
        ),
      ),
    );
  }
}