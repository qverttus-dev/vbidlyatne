import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:image_picker/image_picker.dart';
import 'app_config.dart';
import 'feed_tab.dart';
import 'settings_screen.dart';

class GalleryScreen extends StatefulWidget {
final String sessionCookie;
final String? userId;
const GalleryScreen({super.key, required this.sessionCookie, this.userId});
@override
State createState() => GalleryScreenState();
}
class GalleryScreenState extends State<GalleryScreen> {
final List<Map<String, String>> photos = [];
bool isLoading = true;
bool isUploading = false;
@override
void initState() {
super.initState();
loadGallery();
}
Future loadGallery() async {
final cacheKey = 'gallery_${widget.userId ?? 'me'}';
if (photos.isEmpty) {
final cached = await OfflineCache.read(cacheKey);
if (cached != null) {
try {
final list = jsonDecode(cached) as List;
if (mounted && list.isNotEmpty) {
setState(() {
photos.addAll(list.map((e) => Map<String, String>.from(e as Map)));
isLoading = false;
});
}
} catch (_) {}
}
}
if (photos.isEmpty) setState(() => isLoading = true);
try {
final url = widget.userId == null
? '$baseUrl/pages/profile/gallery.php'
: '$baseUrl/pages/profile/gallery.php?user_id=${widget.userId}';
final res = await ApiClient.get(url, widget.sessionCookie);
if (res.statusCode == 200) {
final doc = html_parser.parse(res.body);
final fresh = <Map<String, String>>[];
for (final img in doc.querySelectorAll('.gallery-item img')) {
final rawPath = img.attributes['data-image-path'] ?? img.attributes['src'] ?? '';
final fullUrl = fixUrl(rawPath);
if (fullUrl.isNotEmpty) {
fresh.add({'url': fullUrl, 'rawPath': rawPath});
}
}
photos
..clear()
..addAll(fresh);
await OfflineCache.write(cacheKey, jsonEncode(fresh));
}
} catch (e) {
debugPrint('$e');
}
if (mounted) setState(() => isLoading = false);
}
Future uploadPhoto() async {
final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
if (picked == null || !mounted) return;
final confirm = await showDialog<bool>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: Text(AppLocale.tr('Загрузить фото?', 'Upload photo?')),
    content: ClipRRect(
      borderRadius: BorderRadius.circular(AppSettingsController.instance.cornerRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: Image.file(File(picked.path), fit: BoxFit.contain),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx, false),
        child: Text(AppLocale.tr('Отмена', 'Cancel')),
      ),
      ElevatedButton(
        onPressed: () => Navigator.pop(ctx, true),
        child: Text(AppLocale.tr('Загрузить', 'Upload')),
      ),
    ],
  ),
);
if (confirm != true) return;
setState(() => isUploading = true);
try {
await ApiClient.multipartPost(
        '$baseUrl/pages/profile/gallery.php',
        widget.sessionCookie,
        fields: {},
        files: [MapEntry('photo', picked.path)],
      );

await loadGallery();
} catch (e) {
debugPrint('$e');
}
if (mounted) setState(() => isUploading = false);
}
Future deletePhoto(String rawPath) async {
final confirm = await showDialog(
context: context,
builder: (ctx) => AlertDialog(
title: Text(AppLocale.tr('Удаление фото', 'Delete photo')),
content: Text(AppLocale.tr('Удалить эту фотографию из галереи?', 'Delete this photo from gallery?')),
actions: [
TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocale.tr('Отмена', 'Cancel'))),
TextButton(
onPressed: () => Navigator.pop(ctx, true),
child: Text(AppLocale.tr('Удалить', 'Delete'), style: const TextStyle(color: Colors.red)),
),
],
),
);
if (confirm != true) return;
try {
await ApiClient.post(
        '$baseUrl/pages/profile/delete_photo.php',
        widget.sessionCookie,
        body: {'image_src': rawPath},
      );
loadGallery();
} catch (e) {
debugPrint('$e');
}
}
@override
Widget build(BuildContext context) {
return AnimatedBuilder(
animation: Listenable.merge([AppLocale.langNotifier, AppLocale.brailleNotifier]),
builder: (context, _) => Scaffold(
appBar: AppBar(
title: Text(AppLocale.tr('Фотографии', 'Photos')),
actions: [
if (widget.userId == null)
IconButton(
icon: isUploading
? const SizedBox(
width: 20,
height: 20,
child: CircularProgressIndicator(strokeWidth: 2),
)
: const Icon(Icons.add_a_photo),
tooltip: AppLocale.tr('Загрузить фото', 'Upload photo'),
onPressed: isUploading ? null : uploadPhoto,
),
],
),
body: isLoading
? const Center(child: CircularProgressIndicator())
: photos.isEmpty
? Center(child: Text(AppLocale.tr('Фотографий пока нет', 'No photos yet')))
: GridView.builder(
padding: const EdgeInsets.all(8),
gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
crossAxisCount: 3,
crossAxisSpacing: 6,
mainAxisSpacing: 6,
),
itemCount: photos.length,
itemBuilder: (context, index) {
final p = photos[index];
return GestureDetector(
onTap: () => Navigator.push(
context,
MaterialPageRoute(
builder: (ctx) => MediaGalleryViewerScreen(
items: photos.map((e) => MediaGalleryItem(url: e['url']!)).toList(),
initialIndex: index,
sessionCookie: widget.sessionCookie,
),
),
),
onLongPress: widget.userId == null
? () => deletePhoto(p['rawPath']!)
: null,
child: ClipRRect(
borderRadius: BorderRadius.circular(AppSettingsController.instance.cornerRadius),
child: CachedNetImage(
url: p['url']!,
sessionCookie: widget.sessionCookie,
fit: BoxFit.cover,
),
),
);
},
),
),
);
}
}