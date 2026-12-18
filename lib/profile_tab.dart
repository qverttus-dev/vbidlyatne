import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:image_picker/image_picker.dart';
import 'app_config.dart';
import 'audio_tab.dart';
import 'chat_screen.dart';
import 'edit_profile.dart';
import 'feed_tab.dart';
import 'gallery_screen.dart';
import 'friends_tab.dart';
import 'groups_module.dart';
import 'settings_screen.dart';

class ProfileTab extends StatefulWidget {
final String sessionCookie;
final String? userId;
final VoidCallback? onLogout;
const ProfileTab({super.key, required this.sessionCookie, this.userId, this.onLogout});
@override
State createState() => ProfileTabState();
}
class ProfileTabState extends State<ProfileTab> {
bool isLoading = true;
bool isSendingPost = false;
bool isFriend = false;
bool isRequestSent = false;
bool hasIncomingRequest = false;
bool isWallPrivate = false;
String name = '';
String avatarUrl = '';
final Map<String, String> infoRows = {};
int totalFriendsCount = 0;
int totalGroupsCount = 0;
final List<Map<String, String>> profileFriends = [];
final List<Map<String, String>> profileGroups = [];
final List<Map<String, dynamic>> wallPosts = [];
final wallCtrl = TextEditingController();
List<File> wallMedia = [];

@override
void initState() {
  super.initState();
  loadProfile();
}

@override
void dispose() {
  wallCtrl.dispose();
  super.dispose();
}

Future<String?> _safeGetBody(String url) async {
  try {
    final r = await ApiClient.get(url, widget.sessionCookie);
    return r.statusCode == 200 ? r.body : null;
  } catch (_) {
    return null;
  }
}

Future loadProfile() async {
  final cacheKey = 'profile_${widget.userId ?? 'me'}';
  if (infoRows.isEmpty && wallPosts.isEmpty) {
    final cached = await OfflineCache.read(cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final data = jsonDecode(cached);
        if (data is Map && mounted) {
          final restoredInfo = ((data['infoRows'] as Map?) ?? {})
              .map((k, v) => MapEntry(k.toString(), v.toString()));
          final restoredFriends = ((data['profileFriends'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => Map<String, String>.from(
                    e.map((k, v) => MapEntry(k.toString(), v.toString())),
                  ))
              .toList();
          final restoredGroups = ((data['profileGroups'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => Map<String, String>.from(
                    e.map((k, v) => MapEntry(k.toString(), v.toString())),
                  ))
              .toList();
          final restoredPosts = ((data['wallPosts'] as List?) ?? [])
              .whereType<Map>()
              .map((raw) {
            final p = Map<String, dynamic>.from(raw);
            p['images'] = ((p['images'] as List?) ?? []).map((e) => e.toString()).toList();
            p['videos'] = ((p['videos'] as List?) ?? []).map((e) => e.toString()).toList();
            return p;
          }).toList();

          setState(() {
            name = data['name']?.toString() ?? name;
            avatarUrl = data['avatarUrl']?.toString() ?? '';
            totalFriendsCount = int.tryParse(data['totalFriendsCount']?.toString() ?? '0') ?? 0;
            totalGroupsCount = int.tryParse(data['totalGroupsCount']?.toString() ?? '0') ?? 0;
            isFriend = data['isFriend'] == true;
            isRequestSent = data['isRequestSent'] == true;
            hasIncomingRequest = data['hasIncomingRequest'] == true;
            isWallPrivate = data['isWallPrivate'] == true;
            infoRows
              ..clear()
              ..addAll(restoredInfo);
            profileFriends
              ..clear()
              ..addAll(restoredFriends);
            profileGroups
              ..clear()
              ..addAll(restoredGroups);
            wallPosts
              ..clear()
              ..addAll(restoredPosts);
            isLoading = false;
          });
        }
      } catch (_) {}
    }
  }

  if (infoRows.isEmpty && wallPosts.isEmpty && mounted) {
    setState(() => isLoading = true);
  }

  try {
    final url = widget.userId == null
        ? '$baseUrl/pages/profile/index.php'
        : '$baseUrl/pages/profile/index.php?user_id=${widget.userId}';
    final friendsUrl = widget.userId == null
        ? '$baseUrl/pages/profile/friends.php'
        : '$baseUrl/pages/profile/friends.php?user_id=${widget.userId}';
    final groupsUrl = widget.userId == null
        ? '$baseUrl/pages/groups/groups.php'
        : '$baseUrl/pages/groups/groups.php?user_id=${widget.userId}';

    final bodies = await Future.wait([
      _safeGetBody(url),
      _safeGetBody(friendsUrl),
      _safeGetBody(groupsUrl),
      if (widget.userId != null)
        _safeGetBody('$baseUrl/pages/profile/friends.php')
      else
        Future<String?>.value(null),
    ]);

    final profileBody = bodies[0];
    final friendsBody = bodies[1];
    final groupsBody = bodies[2];
    final myFriendsBody = bodies[3];

    if (friendsBody != null) {
      final fDoc = html_parser.parse(friendsBody);
      totalFriendsCount = fDoc
          .querySelectorAll('.friend-item')
          .where((item) =>
              item.querySelector(
                'form[action*="process_friend_request"], button[name="accept_friend"]',
              ) ==
              null)
          .length;
    }
    if (groupsBody != null) {
      final gDoc = html_parser.parse(groupsBody);
      totalGroupsCount = gDoc
          .querySelectorAll('.groups-list:not(#public-groups-list) .group-card')
          .length;
    }

    bool incomingFromFriendsPage = false;
    if (widget.userId != null && myFriendsBody != null) {
      final myDoc = html_parser.parse(myFriendsBody);
      for (final item in myDoc.querySelectorAll('.friend-item')) {
        final isReq = item.querySelector(
              'form[action*="process_friend_request"], button[name="accept_friend"]',
            ) !=
            null;
        if (!isReq) continue;
        final uidInput =
            item.querySelector('input[name="user_id"]')?.attributes['value'] ?? '';
        final href =
            item.querySelector('a[href*="user_id="]')?.attributes['href'] ?? '';
        final uid = uidInput.isNotEmpty
            ? uidInput
            : (href.contains('user_id=')
                ? href.split('user_id=').last.split('&').first
                : '');
        if (uid == widget.userId) {
          incomingFromFriendsPage = true;
          break;
        }
      }
    }

    if (profileBody != null) {
      infoRows.clear();
      profileFriends.clear();
      profileGroups.clear();
      wallPosts.clear();
      isFriend = false;
      isRequestSent = false;
      hasIncomingRequest = false;
      isWallPrivate = false;

      final resBody = profileBody;
      final doc = html_parser.parse(resBody);
      final imgEl = doc.querySelector('.avatar-block img');
      if (imgEl != null) avatarUrl = fixUrl(imgEl.attributes['src']);
      if (resBody.contains('Вы друзья')) isFriend = true;
      if (!isFriend) {
        final hasAcceptForm = doc.querySelector(
              'form[action*="process_friend_request"], button[name="accept_friend"]',
            ) !=
            null;
        if (hasAcceptForm || incomingFromFriendsPage) {
          hasIncomingRequest = true;
        } else if (resBody.contains('Запрос на дружбу отправлен') ||
            resBody.contains('Заявка отправлена')) {
          isRequestSent = true;
        }
      }
      if (resBody.contains('Стена доступна только друзьям')) isWallPrivate = true;
      final labels = doc.querySelectorAll('.info-label');
      final values = doc.querySelectorAll('.info-value');
      for (int i = 0; i < labels.length && i < values.length; i++) {
        final label = labels[i].text.trim();
        final val = values[i].text.trim();
        if (label.isNotEmpty && val.isNotEmpty && label != 'Действия:') {
          infoRows[label] = val;
          if (label.contains('Имя пользователя')) name = val;
        }
      }

      for (final a in doc.querySelectorAll('.profile-friends-block a[href*="user_id="]')) {
        final href = a.attributes['href'] ?? '';
        final id = href.split('user_id=').last.split('&').first;
        final img = a.querySelector('img');
        final fName = img?.attributes['alt']?.trim() ?? '';
        final fImg = fixUrl(img?.attributes['src']);
        if (id.isNotEmpty && fName.isNotEmpty && !profileFriends.any((e) => e['id'] == id)) {
          profileFriends.add({'id': id, 'name': fName, 'avatar': fImg});
        }
      }
      for (final a in doc.querySelectorAll('.profile-groups-block a[href*="group.php?id="]')) {
        final href = a.attributes['href'] ?? '';
        final id = href.split('id=').last.split('&').first;
        final img = a.querySelector('img');
        final gName = img?.attributes['alt']?.trim() ?? '';
        final gImg = fixUrl(img?.attributes['src']);
        if (id.isNotEmpty && gName.isNotEmpty && !profileGroups.any((e) => e['id'] == id)) {
          profileGroups.add({'id': id, 'name': gName, 'avatar': gImg});
        }
      }

      for (final postEl in doc.querySelectorAll('.wall-post')) {
        final authorLink = postEl.querySelector('.post-header a[href*="user_id="]');
        final authorHref = authorLink?.attributes['href'] ?? '';
        final authorId = authorHref.contains('user_id=')
            ? authorHref.split('user_id=').last.split('&').first
            : '';
        final authorAvatar = fixUrl(postEl.querySelector('.post-avatar')?.attributes['src']);
        final author = postEl.querySelector('.post-author')?.text.trim() ?? '';
        final date = postEl.querySelector('.post-date')?.text.trim() ?? '';
        final content = postEl.querySelector('.post-content')?.text.trim() ?? '';
        final delHref = postEl.querySelector('.delete-post')?.attributes['href'] ?? '';
        final postId = delHref.contains('post_id=') ? delHref.split('post_id=').last : '';
        final imgs = postEl
            .querySelectorAll('.wall-post-media img')
            .map((img) => fixUrl(img.attributes['src']))
            .where((u) => u.isNotEmpty)
            .toList();
        final vids = postEl
            .querySelectorAll('.wall-post-media video source, .wall-post-media video')
            .map((v) => fixUrl(v.attributes['src']))
            .where((u) => u.isNotEmpty)
            .toList();
        wallPosts.add({
          'id': postId,
          'author': author,
          'authorId': authorId,
          'authorAvatar': authorAvatar,
          'date': date,
          'content': content,
          'images': imgs,
          'videos': vids,
        });
      }

      await OfflineCache.write(
        cacheKey,
        jsonEncode({
          'name': name,
          'avatarUrl': avatarUrl,
          'totalFriendsCount': totalFriendsCount,
          'totalGroupsCount': totalGroupsCount,
          'isFriend': isFriend,
          'isRequestSent': isRequestSent,
          'hasIncomingRequest': hasIncomingRequest,
          'isWallPrivate': isWallPrivate,
          'infoRows': infoRows,
          'profileFriends': profileFriends,
          'profileGroups': profileGroups,
          'wallPosts': wallPosts.take(25).toList(),
        }),
      );
    }
  } catch (e) {
    debugPrint('$e');
  }
  if (mounted) setState(() => isLoading = false);
}

Future<void> respondFriendRequest(bool accept) async {
    if (widget.userId == null) return;
    try {
      await ApiClient.post(
        '$baseUrl/pages/profile/process_friend_request.php',
        widget.sessionCookie,
        body: {
          'user_id': widget.userId!,
          'redirect_url': '/pages/profile/index.php?user_id=${widget.userId!}',
          if (accept) 'accept_friend': '1' else 'reject_friend': '1',
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(accept
                ? AppLocale.tr('Заявка в друзья принята', 'Friend request accepted')
                : AppLocale.tr('Заявка в друзья отклонена', 'Friend request declined')),
          ),
        );
      }
      loadProfile();
    } catch (e) {
      debugPrint('$e');
    }
  }

Future addFriendAction() async {
    if (widget.userId == null) return;
    try {
      await ApiClient.post(
        '$baseUrl/pages/profile/add_friend.php',
        widget.sessionCookie,
        body: {
          'friend_id': widget.userId!,
          'add_friend': '1',
          'redirect_url': '/pages/profile/index.php?user_id=${widget.userId!}',
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Запрос в друзья отправлен', 'Friend request sent'))),
        );
      }
      loadProfile();
    } catch (e) {
      debugPrint('$e');
    }
  }

  Future removeFriendFromProfile() async {
    if (widget.userId == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удаление из друзей', 'Remove friend')),
        content: Text(AppLocale.tr('Удалить $name из друзей?', 'Remove $name from friends?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocale.tr('Удалить', 'Remove'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiClient.post(
        '$baseUrl/pages/profile/remove_friend.php',
        widget.sessionCookie,
        body: {'friend_id': widget.userId!, 'remove_friend': '1'},
      );
      loadProfile();
    } catch (e) {
      debugPrint('$e');
    }
  }

  Future openOrCreateChat() async {
    if (widget.userId == null) return;
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/messages/list_json.php',
        widget.sessionCookie,
        expectJson: true,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final list = (data['conversations'] as List?) ?? [];
        for (final c in list) {
          final isPrivate = c['type']?.toString() == 'private';
          final otherId = (c['other_user_id'] ?? c['user_id'])?.toString();
          final title = (c['display_name'] ?? c['other_username'] ?? '').toString();
          if (otherId == widget.userId || (isPrivate && title == name)) {
            final convId = int.tryParse(c['id']?.toString() ?? '0') ?? 0;
            if (convId > 0 && mounted) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => ChatScreen(
                    initialAvatarUrl: avatarUrl,
                    isGroupChat: false,
                    sessionCookie: widget.sessionCookie,
                    conversationId: convId,
                    title: name,
                  ),
                ),
              );
              return;
            }
          }
        }
      }

      final createRes = await ApiClient.post(
        '$baseUrl/pages/messages/new.php',
        widget.sessionCookie,
        body: {'friend_id': widget.userId!, 'start_private': '1'},
      );
      int convId = 0;
      final loc = createRes.headers['location'] ?? '';
      final locMatch = RegExp(r'id=(\d+)').firstMatch(loc);
      if (locMatch != null) {
        convId = int.tryParse(locMatch.group(1)!) ?? 0;
      } else {
        final bodyMatch = RegExp(r'window\.conversationId\s*=\s*(\d+)').firstMatch(createRes.body);
        if (bodyMatch != null) convId = int.tryParse(bodyMatch.group(1)!) ?? 0;
      }

      if (convId > 0 && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => ChatScreen(
              initialAvatarUrl: avatarUrl,
              isGroupChat: false,
              sessionCookie: widget.sessionCookie,
              conversationId: convId,
              title: name,
            ),
          ),
        );
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Не удалось открыть диалог', 'Failed to open chat'))),
        );
      }
    } catch (e) {
      debugPrint('$e');
    }
  }

void _addWallMediaPaths(Iterable<String> paths) {
    const allowedExt = {
      'jpg', 'jpeg', 'png', 'gif', 'webp',
      'mp4', 'mov', 'm4v', 'webm', '3gp', 'mkv',
    };
    final added = <File>[];
    var skipped = 0;
    for (final p in paths) {
      final ext = p.split('.').last.toLowerCase();
      if (allowedExt.contains(ext)) {
        added.add(File(p));
      } else {
        skipped++;
      }
    }
    if (skipped > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocale.tr(
            'На стену можно прикрепить только фото, видео, GIF или WebP',
            'Only photos, videos, GIFs or WebP can be attached',
          )),
        ),
      );
    }
    if (added.isNotEmpty && mounted) {
      setState(() => wallMedia.addAll(added));
    }
  }

  Future<void> _showWallAttachmentMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                AppLocale.tr('Прикрепить к записи', 'Attach to post'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(AppLocale.tr('Фото или GIF из галереи', 'Photo or GIF from gallery')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked = await ImagePicker().pickMultiImage();
                _addWallMediaPaths(picked.map((x) => x.path));
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: Text(AppLocale.tr('Видео из галереи', 'Video from gallery')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickVideo(source: ImageSource.gallery);
                if (picked != null) _addWallMediaPaths([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(AppLocale.tr('Снять фото', 'Take photo')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickImage(source: ImageSource.camera);
                if (picked != null) _addWallMediaPaths([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(AppLocale.tr('Снять видео', 'Record video')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickVideo(source: ImageSource.camera);
                if (picked != null) _addWallMediaPaths([picked.path]);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future sendWallPost() async {
    final text = wallCtrl.text.trim();
    if (text.isEmpty && wallMedia.isEmpty) return;
    setState(() => isSendingPost = true);
    try {
      await ApiClient.multipartPost(
        '$baseUrl/pages/profile/wall_post.php',
        widget.sessionCookie,
        fields: {'content': text},
        files: wallMedia.map((f) => MapEntry('media_files[]', f.path)).toList(),
      );
      wallCtrl.clear();
      if (mounted) setState(() => wallMedia.clear());
      await loadProfile();
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isSendingPost = false);
  }

Future deleteWallPost(String postId) async {
if (postId.isEmpty) return;
await ApiClient.get('$baseUrl/pages/profile/wall_delete.php?post_id=$postId', widget.sessionCookie);
loadProfile();
}
@override
Widget build(BuildContext context) {
return AnimatedBuilder(
animation: Listenable.merge([
  AppLocale.langNotifier,
  AppLocale.brailleNotifier,
  AppEmojiConfig.setNotifier,
]),
builder: (context, _) {
if (isLoading) return const Center(child: CircularProgressIndicator());
return RefreshIndicator(
onRefresh: loadProfile,
child: ListView(
padding: const EdgeInsets.all(16),
children: [
Center(
child: GestureDetector(
  onTap: () => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (ctx) => ImageViewerScreen(
        imageUrl: userAvatarUrl(avatarUrl),
        sessionCookie: widget.sessionCookie,
      ),
    ),
  ),
  child: UserAvatar(
    rawUrl: avatarUrl,
    sessionCookie: widget.sessionCookie,
    radius: 54,
  ),
),
),
const SizedBox(height: 12),
Center(
child: EmojiText(
name.isNotEmpty ? name : AppLocale.tr('Профиль', 'Profile'),
style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
),
),
if (widget.userId == null) ...[
const SizedBox(height: 12),
Center(
child: ElevatedButton.icon(
icon: const Icon(Icons.edit),
label: Text(AppLocale.tr('Редактировать профиль', 'Edit profile')),
onPressed: () async {
final updated = await Navigator.push(
context,
MaterialPageRoute(
builder: (ctx) => EditProfileScreen(sessionCookie: widget.sessionCookie),
),
);
if (updated == 'deleted') {
  widget.onLogout?.call();
  return;
}
if (updated == true) loadProfile();
},
),
),
],
const SizedBox(height: 10),
Wrap(
alignment: WrapAlignment.center,
spacing: 8,
runSpacing: 8,
children: [
OutlinedButton.icon(
icon: const Icon(Icons.photo_library),
label: Text(AppLocale.tr('Галерея', 'Gallery')),
onPressed: () => Navigator.push(
context,
MaterialPageRoute(
builder: (ctx) => GalleryScreen(
sessionCookie: widget.sessionCookie,
userId: widget.userId,
),
),
),
),
if (widget.userId == null && widget.onLogout != null)
OutlinedButton.icon(
icon: const Icon(Icons.logout, color: Colors.red),
label: Text(AppLocale.tr('Выйти', 'Log out'), style: const TextStyle(color: Colors.red)),
onPressed: widget.onLogout,
),
if (widget.userId != null) ...[
OutlinedButton.icon(
icon: const Icon(Icons.music_note),
label: Text(AppLocale.tr('Аудиозаписи', 'Audio')),
onPressed: () => Navigator.push(
context,
MaterialPageRoute(
builder: (ctx) => Scaffold(
appBar: AppBar(title: EmojiText(AppLocale.tr('Аудио: $name', 'Audio: $name'), maxLines: 1, overflow: TextOverflow.ellipsis)),
body: AudioTab(
sessionCookie: widget.sessionCookie,
userId: widget.userId,
),
),
),
),
),
],
],
),
if (widget.userId != null) ...[
  const SizedBox(height: 12),
  if (hasIncomingRequest)
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppSettingsController.instance.cornerRadius),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.person_add_alt_1, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                AppLocale.tr('Хочет добавить вас в друзья', 'Sent you a friend request'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade600,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(AppLocale.tr('Принять', 'Accept')),
                  onPressed: () => respondFriendRequest(true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    backgroundColor: Colors.red.withValues(alpha: 0.08),
                    side: BorderSide(color: Colors.red.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.close, size: 18),
                  label: Text(AppLocale.tr('Отклонить', 'Decline')),
                  onPressed: () => respondFriendRequest(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.message, size: 18),
              label: Text(AppLocale.tr('Написать', 'Message')),
              onPressed: openOrCreateChat,
            ),
          ),
        ],
      ),
    )
  else
    Row(
      children: [
        Expanded(
          child: isFriend
              ? ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: const Icon(Icons.person_remove, size: 18),
                  label: Text(AppLocale.tr('Удалить из друзей', 'Remove friend')),
                  onPressed: removeFriendFromProfile,
                )
              : ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: Icon(isRequestSent ? Icons.hourglass_top : Icons.person_add, size: 18),
                  label: Text(isRequestSent
                      ? AppLocale.tr('Заявка отправлена', 'Request sent')
                      : AppLocale.tr('Добавить в друзья', 'Add friend')),
                  onPressed: isRequestSent ? null : addFriendAction,
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
            icon: const Icon(Icons.message, size: 18),
            label: Text(AppLocale.tr('Написать', 'Message')),
            onPressed: openOrCreateChat,
          ),
        ),
      ],
    ),
],
const SizedBox(height: 16),
Card(
shape: RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(AppSettingsController.instance.cornerRadius),
),
child: Padding(
padding: const EdgeInsets.all(14),
child: Column(
children: infoRows.entries.map((e) {
return Padding(
padding: const EdgeInsets.symmetric(vertical: 6),
child: Row(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
SizedBox(
width: 150,
child: Text(e.key, style: const TextStyle(color: Colors.grey)),
),
Expanded(
child: EmojiText(
  e.value,
  style: const TextStyle(fontWeight: FontWeight.w500),
  enableLinks: true,
),
),
],
),
);
}).toList(),
),
),
),
if (profileFriends.isNotEmpty) ...[
const SizedBox(height: 14),
Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    Text(AppLocale.tr(
      'Друзья (${totalFriendsCount > 0 ? totalFriendsCount : profileFriends.length})',
      'Friends (${totalFriendsCount > 0 ? totalFriendsCount : profileFriends.length})',
    ), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
    TextButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: EmojiText(AppLocale.tr('Друзья: $name', 'Friends: $name'), maxLines: 1, overflow: TextOverflow.ellipsis)),
            body: FriendsTab(sessionCookie: widget.sessionCookie, userId: widget.userId),
          ),
        ),
      ),
      child: Text(AppLocale.tr('Все друзья', 'All friends')),
    ),
  ],
),
const SizedBox(height: 8),
SizedBox(
height: 82,
child: ListView.builder(
scrollDirection: Axis.horizontal,
itemCount: profileFriends.length,
itemBuilder: (ctx, i) {
final f = profileFriends[i];
return GestureDetector(
onTap: () => Navigator.push(
context,
MaterialPageRoute(
builder: (c) => Scaffold(
appBar: AppBar(title: EmojiText(f['name']!, maxLines: 1, overflow: TextOverflow.ellipsis)),
body: ProfileTab(
sessionCookie: widget.sessionCookie,
userId: f['id'],
),
),
),
),
child: Container(
width: 72,
margin: const EdgeInsets.only(right: 8),
child: Column(
children: [
UserAvatar(
  rawUrl: f['avatar'],
  sessionCookie: widget.sessionCookie,
  radius: 24,
),
const SizedBox(height: 4),
EmojiText(
f['name']!,
maxLines: 1,
overflow: TextOverflow.ellipsis,
style: const TextStyle(fontSize: 11),
),
],
),
),
);
},
),
),
],
if (profileGroups.isNotEmpty) ...[
const SizedBox(height: 14),
Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    Text(AppLocale.tr(
      'Сообщества (${totalGroupsCount > 0 ? totalGroupsCount : profileGroups.length})',
      'Groups (${totalGroupsCount > 0 ? totalGroupsCount : profileGroups.length})',
    ), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
    TextButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: EmojiText(AppLocale.tr('Сообщества: $name', 'Groups: $name'), maxLines: 1, overflow: TextOverflow.ellipsis)),
            body: GroupsTab(sessionCookie: widget.sessionCookie, userId: widget.userId),
          ),
        ),
      ),
      child: Text(AppLocale.tr('Все сообщества', 'All groups')),
    ),
  ],
),
const SizedBox(height: 8),
SizedBox(
height: 82,
child: ListView.builder(
scrollDirection: Axis.horizontal,
itemCount: profileGroups.length,
itemBuilder: (ctx, i) {
final g = profileGroups[i];
return GestureDetector(
onTap: () => Navigator.push(
context,
MaterialPageRoute(
builder: (c) => GroupDetailScreen(
sessionCookie: widget.sessionCookie,
groupId: g['id']!,
initialTitle: g['name']!,
isAdmin: false,
),
),
),
child: Container(
width: 76,
margin: const EdgeInsets.only(right: 8),
child: Column(
children: [
UserAvatar(
  rawUrl: g['avatar'],
  sessionCookie: widget.sessionCookie,
  radius: 24,
  isGroup: true,
),
const SizedBox(height: 4),
EmojiText(
g['name']!,
maxLines: 1,
overflow: TextOverflow.ellipsis,
style: const TextStyle(fontSize: 11),
),
],
),
),
);
},
),
),
],
const SizedBox(height: 16),
Text(AppLocale.tr('Стена', 'Wall'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
const SizedBox(height: 8),
if (widget.userId == null) ...[
Card(
child: Padding(
padding: const EdgeInsets.all(10),
child: Column(
crossAxisAlignment: CrossAxisAlignment.stretch,
children: [
TextField(
controller: wallCtrl,
maxLines: 3,
minLines: 1,
decoration: InputDecoration(
hintText: AppLocale.tr('Напишите на стене', 'Write on the wall'),
isDense: true,
),
),
const SizedBox(height: 8),
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Row(
mainAxisSize: MainAxisSize.min,
children: [
OutlinedButton.icon(
icon: const Icon(Icons.perm_media, size: 18),
label: Text(wallMedia.isEmpty
    ? AppLocale.tr('Выбрать медиа', 'Add media')
    : AppLocale.tr('Медиа: ${wallMedia.length}', 'Media: ${wallMedia.length}')),
onPressed: _showWallAttachmentMenu,
),
if (wallMedia.isNotEmpty)
IconButton(
icon: const Icon(Icons.close, size: 18),
tooltip: AppLocale.tr('Очистить медиа', 'Clear media'),
onPressed: () => setState(() => wallMedia.clear()),
),
],
),
ElevatedButton(
onPressed: isSendingPost ? null : sendWallPost,
child: isSendingPost
? SizedBox(
width: 18,
height: 18,
child: CircularProgressIndicator(
strokeWidth: 2,
color: Theme.of(context).colorScheme.onPrimary,
),
)
: Text(AppLocale.tr('Опубликовать', 'Post')),
),
],
),
if (wallMedia.isNotEmpty) ...[
  const SizedBox(height: 8),
  MediaAttachmentPreviewStrip(
    files: wallMedia,
    onRemove: (i) => setState(() => wallMedia.removeAt(i)),
  ),
],
],
),
),
),
const SizedBox(height: 8),
],
if (isWallPrivate)
Padding(
padding: const EdgeInsets.symmetric(vertical: 20),
child: Center(
child: Text(
AppLocale.tr('Стена доступна только друзьям пользователя', 'Wall is visible to friends only'),
style: const TextStyle(color: Colors.grey),
),
),
)
else if (wallPosts.isEmpty)
Padding(
padding: const EdgeInsets.symmetric(vertical: 20),
child: Center(
child: Text(
AppLocale.tr('На стене пока нет записей', 'No wall posts yet'),
style: const TextStyle(color: Colors.grey),
),
),
)
else
for (final p in wallPosts)
Card(
margin: const EdgeInsets.only(bottom: 10),
child: Padding(
padding: const EdgeInsets.all(12),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
GestureDetector(
  onTap: () => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (ctx) => ImageViewerScreen(
        imageUrl: userAvatarUrl(p['authorAvatar']?.toString()),
        sessionCookie: widget.sessionCookie,
      ),
    ),
  ),
  child: UserAvatar(
    rawUrl: p['authorAvatar']?.toString(),
    sessionCookie: widget.sessionCookie,
    radius: 18,
  ),
),
const SizedBox(width: 10),
Expanded(
child: GestureDetector(
onTap: ((p['authorId'] ?? '') as String).isNotEmpty && p['authorId'] != widget.userId
? () => Navigator.push(
context,
MaterialPageRoute(
builder: (_) => Scaffold(
appBar: AppBar(
title: EmojiText(p['author'], maxLines: 1, overflow: TextOverflow.ellipsis),
),
body: ProfileTab(
sessionCookie: widget.sessionCookie,
userId: p['authorId'],
),
),
),
)
: null,
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
EmojiText(p['author'], style: const TextStyle(fontWeight: FontWeight.bold)),
Text(p['date'], style: const TextStyle(fontSize: 11, color: Colors.grey)),
],
),
),
),
if ((p['id'] as String).isNotEmpty)
IconButton(
icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
onPressed: () => deleteWallPost(p['id']),
),
],
),
if ((p['content'] as String).isNotEmpty) ...[
const SizedBox(height: 8),
EmojiText(p['content'], enableLinks: true),
],
for (int imgIdx = 0; imgIdx < (p['images'] as List).length; imgIdx++) ...[
const SizedBox(height: 8),
GestureDetector(
onTap: () {
final imgs = (p['images'] as List).map((e) => e.toString()).toList();
final vids = ((p['videos'] as List?) ?? []).map((e) => e.toString()).toList();
final allMedia = [
  for (final u in imgs) MediaGalleryItem(url: u),
  for (final v in vids) MediaGalleryItem(url: v, isVideo: true),
];
Navigator.push(
context,
MaterialPageRoute(
builder: (ctx) => MediaGalleryViewerScreen(
items: allMedia,
initialIndex: imgIdx,
sessionCookie: widget.sessionCookie,
),
),
);
},
child: ClipRRect(
borderRadius: BorderRadius.circular(AppSettingsController.instance.cornerRadius),
child: CachedNetImage(
url: (p['images'] as List)[imgIdx].toString(),
sessionCookie: widget.sessionCookie,
),
),
),
],
for (int vidIdx = 0; vidIdx < ((p['videos'] as List?) ?? []).length; vidIdx++) ...[
const SizedBox(height: 8),
PostVideoPlayer(
videoUrl: ((p['videos'] as List?) ?? [])[vidIdx].toString(),
sessionCookie: widget.sessionCookie,
onOpenFullScreen: () {
final imgs = (p['images'] as List).map((e) => e.toString()).toList();
final vids = ((p['videos'] as List?) ?? []).map((e) => e.toString()).toList();
final allMedia = [
  for (final u in imgs) MediaGalleryItem(url: u),
  for (final v in vids) MediaGalleryItem(url: v, isVideo: true),
];
Navigator.push(
context,
MaterialPageRoute(
builder: (ctx) => MediaGalleryViewerScreen(
items: allMedia,
initialIndex: imgs.length + vidIdx,
sessionCookie: widget.sessionCookie,
),
),
);
},
),
],
],
),
),
),
],
),
);
},
);
}
}