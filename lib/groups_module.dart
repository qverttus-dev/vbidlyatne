import 'dart:convert';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;
import 'app_config.dart';
import 'audio_tab.dart';
import 'feed_tab.dart';
import 'profile_tab.dart';
import 'settings_screen.dart';
class GroupsTab extends StatefulWidget {
  final String sessionCookie;
  final String? userId;
  const GroupsTab({super.key, required this.sessionCookie, this.userId});

  @override
  State<GroupsTab> createState() => GroupsTabState();
}

class GroupsTabState extends State<GroupsTab> {
  final List<Map<String, String>> groups = [];
  final List<Map<String, String>> publicGroups = [];
  bool isLoading = true;
  bool isLoadingPublic = false;
  bool hasMorePublic = true;
  int publicOffset = 0;

  @override
  void initState() {
    super.initState();
    loadGroups();
    if (widget.userId == null) {
      loadPublicGroups(reset: true);
    }
  }

  Future<void> loadGroups() async {
    final cacheKey = 'groups_list_${widget.userId ?? 'me'}';
    if (groups.isEmpty) {
      final cached = await OfflineCache.read(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        try {
          final list = jsonDecode(cached);
          if (list is List && mounted) {
            setState(() {
              groups.addAll(
                list.whereType<Map>().map(
                      (e) => Map<String, String>.from(
                        e.map((k, v) => MapEntry(k.toString(), v.toString())),
                      ),
                    ),
              );
              isLoading = false;
            });
          }
        } catch (_) {}
      }
    }

    if (groups.isEmpty && mounted) setState(() => isLoading = true);

    try {
      final url = widget.userId == null
          ? '$baseUrl/pages/groups/groups.php'
          : '$baseUrl/pages/groups/groups.php?user_id=${widget.userId}';
      final res = await ApiClient.get(url, widget.sessionCookie);
      if (res.statusCode == 200) {
        groups.clear();
        final doc = html_parser.parse(res.body);
        for (final card in doc.querySelectorAll('.groups-list:not(#public-groups-list) .group-card')) {
          final titleEl = card.querySelector('h3 a');
          final descEl = card.querySelector('p');
          final roleEl = card.querySelector('small');
          final imgEl = card.querySelector('img');
          final href = titleEl?.attributes['href'] ?? '';
          final id = href.contains('id=') ? href.split('id=').last.split('&').first : '';

          if (titleEl != null && id.isNotEmpty) {
            groups.add({
              'id': id,
              'name': titleEl.text.trim(),
              'desc': descEl?.text.trim() ?? '',
              'role': roleEl?.text.trim() ?? '',
              'avatar': fixUrl(imgEl?.attributes['src']),
            });
          }
        }
        await OfflineCache.write(cacheKey, jsonEncode(groups));
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> loadPublicGroups({bool reset = false}) async {
    if (isLoadingPublic) return;
    if (reset && publicGroups.isEmpty) {
      final cached = await OfflineCache.read('groups_public');
      if (cached != null && cached.isNotEmpty) {
        try {
          final list = jsonDecode(cached);
          if (list is List && mounted) {
            setState(() {
              publicGroups.addAll(
                list.whereType<Map>().map(
                      (e) => Map<String, String>.from(
                        e.map((k, v) => MapEntry(k.toString(), v.toString())),
                      ),
                    ),
              );
            });
          }
        } catch (_) {}
      }
    }
    if (reset) {
      publicOffset = 0;
      hasMorePublic = true;
    }
    if (!hasMorePublic) return;

    if (mounted) setState(() => isLoadingPublic = true);
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/groups/ajax_load_public_groups.php?offset=$publicOffset&limit=20',
        widget.sessionCookie,
        expectJson: true,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (reset) publicGroups.clear();
        if (data['success'] == true && data['groups'] is List) {
          final list = data['groups'] as List;
          for (final g in list) {
            final id = g['id']?.toString() ?? '';
            if (id.isNotEmpty && !publicGroups.any((e) => e['id'] == id)) {
              publicGroups.add({
                'id': id,
                'name': g['name']?.toString() ?? '',
                'desc': g['description']?.toString() ?? '',
                'count': g['member_count']?.toString() ?? '0',
                'avatar': fixUrl(g['avatar_url']?.toString() ?? g['avatar']?.toString()),
              });
            }
          }
          publicOffset += list.length;
          hasMorePublic = data['has_more'] == true;
          await OfflineCache.write(
            'groups_public',
            jsonEncode(publicGroups.take(40).toList()),
          );
        } else {
          hasMorePublic = false;
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoadingPublic = false);
  }

  Future<void> showCreateGroupDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    File? avatarFile;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(AppLocale.tr('Создать сообщество', 'Create group')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(labelText: AppLocale.tr('Название группы', 'Group name')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: AppLocale.tr('Описание', 'Description')),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.image),
                  label: Text(
                    avatarFile != null
                        ? AppLocale.tr('Аватар выбран', 'Avatar selected')
                        : AppLocale.tr('Выбрать аватар', 'Choose avatar'),
                  ),
                  onPressed: () async {
                    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
                    if (picked != null) setDlgState(() => avatarFile = File(picked.path));
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppLocale.tr('Отмена', 'Cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await ApiClient.multipartPost(
                  '$baseUrl/pages/groups/groups.php',
                  widget.sessionCookie,
                  fields: {
                    'name': nameCtrl.text.trim(),
                    'description': descCtrl.text.trim(),
                    'create_group': '1',
                  },
                  files: [
                    if (avatarFile != null) MapEntry('avatar', avatarFile!.path),
                  ],
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: Text(AppLocale.tr('Создать', 'Create')),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    descCtrl.dispose();
    if (created == true) loadGroups();
  }

  Widget _buildMyGroupsList() {
    if (isLoading) return const Center(child: CircularProgressIndicator());
    if (groups.isEmpty) {
      return RefreshIndicator(
        onRefresh: loadGroups,
        child: ListView(
          children: [
            const SizedBox(height: 160),
            Center(child: Text(AppLocale.tr('Сообщества не найдены', 'No groups found'))),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: loadGroups,
      child: ListView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final g = groups[index];
          final av = g['avatar'] ?? '';
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: GestureDetector(
                onTap: av.isNotEmpty
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ImageViewerScreen(
                              imageUrl: av,
                              sessionCookie: widget.sessionCookie,
                            ),
                          ),
                        )
                    : null,
                child: UserAvatar(
                  rawUrl: av,
                  sessionCookie: widget.sessionCookie,
                  radius: 20,
                  isGroup: true,
                ),
              ),
              title: EmojiText(
                g['name'] ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: EmojiText(
                '${g['desc']}\n${g['role']}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => GroupDetailScreen(
                      sessionCookie: widget.sessionCookie,
                      groupId: g['id']!,
                      initialTitle: g['name'] ?? AppLocale.tr('Сообщество', 'Group'),
                      isAdmin: (g['role'] ?? '').contains('admin') ||
                          (g['role'] ?? '').contains('creator'),
                    ),
                  ),
                );
                loadGroups();
                if (widget.userId == null) loadPublicGroups(reset: true);
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildPublicGroupsList() {
    if (isLoadingPublic && publicGroups.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (publicGroups.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => loadPublicGroups(reset: true),
        child: ListView(
          children: [
            const SizedBox(height: 160),
            Center(child: Text(AppLocale.tr('Нет доступных публичных групп', 'No public groups available'))),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => loadPublicGroups(reset: true),
      child: ListView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: publicGroups.length + (hasMorePublic ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == publicGroups.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: isLoadingPublic
                    ? const CircularProgressIndicator()
                    : OutlinedButton(
                        onPressed: () => loadPublicGroups(),
                        child: Text(AppLocale.tr('Загрузить ещё', 'Load more')),
                      ),
              ),
            );
          }
          final g = publicGroups[index];
          final av = g['avatar'] ?? '';
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: GestureDetector(
                onTap: av.isNotEmpty
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ImageViewerScreen(
                              imageUrl: av,
                              sessionCookie: widget.sessionCookie,
                            ),
                          ),
                        )
                    : null,
                child: UserAvatar(
                  rawUrl: av,
                  sessionCookie: widget.sessionCookie,
                  radius: 20,
                  isGroup: true,
                ),
              ),
              title: EmojiText(
                g['name'] ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: EmojiText(
                AppLocale.tr('${g['desc']}\nУчастников: ${g['count']}', '${g['desc']}\nMembers: ${g['count']}'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => GroupDetailScreen(
                      sessionCookie: widget.sessionCookie,
                      groupId: g['id']!,
                      initialTitle: g['name'] ?? AppLocale.tr('Сообщество', 'Group'),
                      isAdmin: false,
                    ),
                  ),
                );
                loadGroups();
                loadPublicGroups(reset: true);
              },
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppSettingsController.instance,
        AppLocale.langNotifier,
        AppLocale.brailleNotifier,
        AppEmojiConfig.setNotifier,
      ]),
      builder: (context, _) {
        if (widget.userId != null) {
          return Scaffold(body: _buildMyGroupsList());
        }

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            floatingActionButton: FloatingActionButton(
              onPressed: showCreateGroupDialog,
              tooltip: AppLocale.tr('Создать группу', 'Create group'),
              child: const Icon(Icons.add),
            ),
            body: Column(
              children: [
                TabBar(
                  tabs: [
                    Tab(text: AppLocale.tr('Мои группы', 'My groups')),
                    Tab(text: AppLocale.tr('Публичные', 'Public')),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildMyGroupsList(),
                      _buildPublicGroupsList(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class GroupDetailScreen extends StatefulWidget {
  final String sessionCookie;
  final String groupId;
  final String initialTitle;
  final bool isAdmin;

  const GroupDetailScreen({
    super.key,
    required this.sessionCookie,
    required this.groupId,
    required this.initialTitle,
    required this.isAdmin,
  });

  @override
  State<GroupDetailScreen> createState() => GroupDetailScreenState();
}

class GroupDetailScreenState extends State<GroupDetailScreen> {
  bool isLoading = true;
  bool isMember = false;
  bool canLeave = false;
  bool detectedAdmin = false;
  bool canCreatePost = false;
  bool canPostAsGroup = false;
  bool postAsGroupSelected = false;
  bool isLoadingMore = false;
  bool hasMorePosts = true;
  int currentPage = 1;

  String csrfToken = '';
  String title = '';
  String description = '';
  String avatarUrl = '';
  String membersCount = '';
  final List<Map<String, String>> members = [];
  final List<Map<String, dynamic>> posts = [];
  final postCtrl = TextEditingController();
  final scrollCtrl = ScrollController();
  final Map<String, TextEditingController> commentCtrls = {};
  final Map<String, Map<String, String>> replyingTo = {};
  List<File> attachedMedia = [];

void _addGroupFiles(Iterable<String> paths) {
    const allowedExt = {
      'jpg', 'jpeg', 'png', 'gif', 'webp',
      'mp4', 'mov', 'm4v', 'webm', '3gp', 'mkv',
      'mp3', 'wav', 'ogg', 'm4a', 'flac',
      'pdf', 'doc', 'docx', 'txt',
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
            'Часть файлов не поддерживается сайтом (фото, видео, аудио, PDF/DOC/TXT)',
            'Some files are not supported (photo, video, audio, PDF/DOC/TXT)',
          )),
        ),
      );
    }
    if (added.isNotEmpty && mounted) {
      setState(() => attachedMedia.addAll(added));
    }
  }

  Future<void> _showGroupAttachmentMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                AppLocale.tr('Прикрепить в группу', 'Attach to group'),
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
                _addGroupFiles(picked.map((x) => x.path));
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: Text(AppLocale.tr('Видео из галереи', 'Video from gallery')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickVideo(source: ImageSource.gallery);
                if (picked != null) _addGroupFiles([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(AppLocale.tr('Снять фото', 'Take photo')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickImage(source: ImageSource.camera);
                if (picked != null) _addGroupFiles([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(AppLocale.tr('Снять видео', 'Record video')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickVideo(source: ImageSource.camera);
                if (picked != null) _addGroupFiles([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: Text(AppLocale.tr('Документ / Файл', 'Document / File')),
              onTap: () async {
                Navigator.pop(ctx);
                final res = await FilePicker.platform.pickFiles(
                  allowMultiple: true,
                  type: FileType.any,
                );
                if (res != null) {
                  _addGroupFiles(res.paths.whereType<String>());
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    title = widget.initialTitle;
    detectedAdmin = widget.isAdmin;
    scrollCtrl.addListener(() {
      if (scrollCtrl.position.pixels >= scrollCtrl.position.maxScrollExtent - 300) {
        loadMoreGroupPosts();
      }
    });
    loadGroup();
  }

  @override
  void dispose() {
    scrollCtrl.dispose();
    postCtrl.dispose();
    for (final c in commentCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> parsePostElement(html_dom.Element postEl) {
    final postId = postEl.attributes['data-post-id'] ??
        postEl.querySelector('input[name="post_id"]')?.attributes['value'] ??
        postEl.querySelector('[data-post-id]')?.attributes['data-post-id'] ??
        '';

    final authorEl = postEl.querySelector('.post-header strong');
    final author = authorEl?.text.trim() ?? '';
    final authorLink = postEl.querySelector('.post-header a[href*="user_id="]');
    final authorHref = authorLink?.attributes['href'] ?? '';
    final authorId = authorHref.contains('user_id=')
        ? authorHref.split('user_id=').last.split('&').first
        : '';
    final authorAvatar = fixUrl(postEl.querySelector('.post-header img')?.attributes['src']);
    final time = postEl.querySelector('.post-header small')?.text.trim() ?? '';

    final textEl = postEl.querySelector('.post-text');
    final text = textEl?.text.trim() ?? '';
    final rawText = textEl?.attributes['data-raw-content'] ?? text;

    final canEdit = postEl.querySelector('.post-edit-btn') != null;
    final canDelete = postEl.querySelector('.post-delete-btn') != null;

    final imgs = postEl
        .querySelectorAll('.post-media-grid img')
        .map((i) => fixUrl(i.attributes['src']))
        .where((u) => u.isNotEmpty)
        .toList();

    final vids = postEl
        .querySelectorAll('.post-media-grid video source, .post-media-grid video')
        .map((v) => fixUrl(v.attributes['src']))
        .where((u) => u.isNotEmpty)
        .toList();

    final audios = postEl
        .querySelectorAll('.post-media-grid audio source, .post-media-grid audio')
        .map((a) => fixUrl(a.attributes['src']))
        .where((u) => u.isNotEmpty)
        .map((u) {
          final raw = Uri.decodeFull(u.split('/').last.split('?').first);
          final m = RegExp(r'^[0-9a-f]{10,16}_(.+)$').firstMatch(raw);
          return {
            'title': m != null ? m.group(1)! : raw,
            'url': Uri.encodeFull(u),
          };
        })
        .toList();

    final docs = <Map<String, String>>[];
    for (final item in postEl.querySelectorAll('.post-media-grid .media-item[data-type="document"]')) {
      final href = fixUrl(item.querySelector('a')?.attributes['href']);
      final docName = item.querySelector('.document-name')?.text.trim() ?? '';
      if (href.isNotEmpty) {
        docs.add({
          'name': docName.isNotEmpty
              ? docName
              : Uri.decodeFull(href.split('/').last.split('?').first),
          'url': Uri.encodeFull(href),
        });
      }
    }

    final likeBtn = postEl.querySelector('[onclick*="like"], [data-reaction="like"], .like-btn');
    final dislikeBtn =
        postEl.querySelector('[onclick*="dislike"], [data-reaction="dislike"], .dislike-btn');
    final likes =
        int.tryParse(likeBtn?.text.replaceAll(RegExp(r'[^0-9]'), '') ?? '0') ?? 0;
    final dislikes =
        int.tryParse(dislikeBtn?.text.replaceAll(RegExp(r'[^0-9]'), '') ?? '0') ?? 0;
    String? userReaction;
    if (likeBtn?.classes.contains('active-like') == true) userReaction = 'like';
    if (dislikeBtn?.classes.contains('active-dislike') == true) userReaction = 'dislike';

    final List<Map<String, dynamic>> postComments = [];
    for (final cEl in postEl.querySelectorAll('.comment, .comment-item')) {
      final cId = cEl.attributes['data-comment-id'] ?? '';
      final isReply = cEl.classes.contains('comment-reply');
      final canDeleteComment = cEl.querySelector('.comment-delete-btn') != null;
      final cAuthorLink = cEl.querySelector('a[href*="user_id="]');
      final cHref = cAuthorLink?.attributes['href'] ?? '';
      final cUid = cHref.contains('user_id=')
          ? cHref.split('user_id=').last.split('&').first
          : '';
      final attrAuthor = cEl.attributes['data-author']?.trim() ?? '';
      final cName = attrAuthor.isNotEmpty
          ? attrAuthor
          : ((cEl.querySelector('.comment-author, strong, b')?.text.trim() ?? '').isNotEmpty
              ? cEl.querySelector('.comment-author, strong, b')!.text.trim()
              : (cAuthorLink?.text.trim() ?? AppLocale.tr('Пользователь', 'User')));
      final cDate =
          cEl.querySelector('.comment-date, .comment-time, small, time')?.text.trim() ?? '';
      final cAvatar = fixUrl(cEl.querySelector('img')?.attributes['src']);
      final replyTo = cEl.querySelector('.comment-reply-to')?.text.trim() ?? '';
      final cText =
          cEl.querySelector('.comment-text, .comment-content')?.text.trim() ?? '';
      if (cText.isNotEmpty) {
        postComments.add({
          'id': cId,
          'userId': cUid,
          'name': cName,
          'date': cDate,
          'avatar': cAvatar,
          'text': cText,
          'replyTo': replyTo,
          'isReply': isReply,
          'canDelete': canDeleteComment,
        });
      }
    }

    if (postId.isNotEmpty && !commentCtrls.containsKey(postId)) {
      commentCtrls[postId] = TextEditingController();
    }
    return {
      'id': postId,
      'author': author,
      'authorId': authorId,
      'authorAvatar': authorAvatar,
      'time': time,
      'text': text,
      'rawText': rawText,
      'canEdit': canEdit,
      'canDelete': canDelete,
      'images': imgs,
      'videos': vids,
      'audios': audios,
      'docs': docs,
      'likes': likes,
      'dislikes': dislikes,
      'userReaction': userReaction,
      'comments': postComments,
    };
  }

  Future<void> loadGroup() async {
    final cacheKey = 'group_detail_${widget.groupId}';
    if (posts.isEmpty && members.isEmpty) {
      final cached = await OfflineCache.read(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        try {
          final data = jsonDecode(cached);
          if (data is Map && mounted) {
            final restoredMembers = ((data['members'] as List?) ?? [])
                .whereType<Map>()
                .map((m) => Map<String, String>.from(
                      m.map((k, v) => MapEntry(k.toString(), v.toString())),
                    ))
                .toList();
            final restoredPosts = ((data['posts'] as List?) ?? [])
                .whereType<Map>()
                .map((raw) {
              final p = Map<String, dynamic>.from(raw);
              final pid = p['id']?.toString() ?? '';
              if (pid.isNotEmpty && !commentCtrls.containsKey(pid)) {
                commentCtrls[pid] = TextEditingController();
              }
              p['images'] = ((p['images'] as List?) ?? []).map((e) => e.toString()).toList();
              p['videos'] = ((p['videos'] as List?) ?? []).map((e) => e.toString()).toList();
              p['audios'] = ((p['audios'] as List?) ?? [])
                  .whereType<Map>()
                  .map((a) => Map<String, String>.from(
                        a.map((k, v) => MapEntry(k.toString(), v.toString())),
                      ))
                  .toList();
              p['docs'] = ((p['docs'] as List?) ?? [])
                  .whereType<Map>()
                  .map((d) => Map<String, String>.from(
                        d.map((k, v) => MapEntry(k.toString(), v.toString())),
                      ))
                  .toList();
              p['comments'] = ((p['comments'] as List?) ?? [])
                  .whereType<Map>()
                  .map((c) => Map<String, dynamic>.from(c))
                  .toList();
              return p;
            }).toList();

            setState(() {
              title = data['title']?.toString() ?? title;
              description = data['description']?.toString() ?? '';
              avatarUrl = data['avatarUrl']?.toString() ?? '';
              membersCount = data['membersCount']?.toString() ?? '';
              isMember = data['isMember'] == true;
              canLeave = data['canLeave'] == true;
              detectedAdmin = data['detectedAdmin'] == true;
              members.addAll(restoredMembers);
              posts.addAll(restoredPosts);
              isLoading = false;
            });
          }
        } catch (_) {}
      }
    }

    if (posts.isEmpty && members.isEmpty && mounted) {
      setState(() => isLoading = true);
    }

    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/groups/group.php?id=${widget.groupId}',
        widget.sessionCookie,
      );
      if (res.statusCode == 200) {
        currentPage = 1;
        hasMorePosts = true;
        posts.clear();
        members.clear();
        final csrfMatch =
            RegExp(r'window\.__csrfToken\s*=\s*"([^"]+)"').firstMatch(res.body);
        if (csrfMatch != null) csrfToken = csrfMatch.group(1) ?? '';

        final doc = html_parser.parse(res.body);
        title = doc.querySelector('.group-info h1')?.text.trim() ?? title;
        description = doc.querySelector('.group-info p')?.text.trim() ?? '';
        membersCount = doc.querySelector('.member-count')?.text.trim() ?? '';
        avatarUrl = fixUrl(doc.querySelector('#group-avatar')?.attributes['src']);

        detectedAdmin = widget.isAdmin || res.body.contains('manage_group.php');
        canLeave = res.body.contains('leave_group.php');
        isMember = canLeave || detectedAdmin;
        canCreatePost = doc.querySelector('#post-form') != null;
        canPostAsGroup = doc.querySelector('input[name="post_as_group"]') != null;
        hasMorePosts = doc.querySelector('#load-more-btn, .load-more-btn') != null;

        for (final card in doc.querySelectorAll('.group-members .member-card')) {
          final link = card.querySelector('a[href*="user_id="]');
          final href = link?.attributes['href'] ?? '';
          final uid = href.split('user_id=').last.split('&').first;
          final uName = link?.text.trim() ?? '';
          final uAvatar = fixUrl(card.querySelector('img')?.attributes['src']);
          final role = card.querySelector('small')?.text.trim() ?? 'member';
          if (uid.isNotEmpty && uName.isNotEmpty && !members.any((m) => m['id'] == uid)) {
            members.add({'id': uid, 'name': uName, 'avatar': uAvatar, 'role': role});
          }
        }

        for (final postEl in doc.querySelectorAll('#posts-container .post')) {
          posts.add(parsePostElement(postEl));
        }

        await OfflineCache.write(
          cacheKey,
          jsonEncode({
            'title': title,
            'description': description,
            'avatarUrl': avatarUrl,
            'membersCount': membersCount,
            'isMember': isMember,
            'canLeave': canLeave,
            'detectedAdmin': detectedAdmin,
            'members': members,
            'posts': posts.take(25).toList(),
          }),
        );
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> loadMoreGroupPosts() async {
    if (isLoadingMore || !hasMorePosts || isLoading) return;
    setState(() => isLoadingMore = true);
    final nextPage = currentPage + 1;
    try {
      final url =
          '$baseUrl/pages/groups/load_group_posts.php?group_id=${widget.groupId}&page=$nextPage';
      final res = await ApiClient.get(url, widget.sessionCookie);
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        final doc = html_parser.parse(res.body);
        final newEls = doc.querySelectorAll('.post');
        if (newEls.isEmpty) {
          hasMorePosts = false;
        } else {
          for (final el in newEls) {
            final parsed = parsePostElement(el);
            if (parsed['id'].toString().isEmpty ||
                !posts.any((p) => p['id'] == parsed['id'])) {
              posts.add(parsed);
            }
          }
          currentPage = nextPage;
        }
      } else {
        hasMorePosts = false;
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoadingMore = false);
  }

  Future<void> toggleMembership() async {
    if (isMember) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppLocale.tr('Выход из группы', 'Leave group')),
          content: Text(AppLocale.tr('Покинуть сообщество «$title»?', 'Leave group "$title"?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppLocale.tr('Отмена', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(AppLocale.tr('Покинуть', 'Leave'), style: const TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );
      if (confirm != true) return;
      await ApiClient.get(
        '$baseUrl/pages/groups/leave_group.php?id=${widget.groupId}',
        widget.sessionCookie,
      );
      if (mounted) Navigator.pop(context);
    } else {
      await ApiClient.get(
        '$baseUrl/pages/groups/join_group.php?id=${widget.groupId}',
        widget.sessionCookie,
      );
      loadGroup();
    }
  }

  Future<void> createPost() async {
    if (postCtrl.text.trim().isEmpty && attachedMedia.isEmpty) return;
    await ApiClient.multipartPost(
      '$baseUrl/pages/groups/group.php?id=${widget.groupId}',
      widget.sessionCookie,
      fields: {
        'content': postCtrl.text.trim(),
        'create_post': '1',
        if (canPostAsGroup && postAsGroupSelected) 'post_as_group': '1',
      },
      files: attachedMedia.map((f) => MapEntry('media_files[]', f.path)).toList(),
    );
    postCtrl.clear();
    attachedMedia.clear();
    loadGroup();
  }

  Future<void> editPost(Map<String, dynamic> post) async {
    final ctrl = TextEditingController(text: post['rawText'] ?? '');
    final newText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Редактировать пост', 'Edit post')),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(AppLocale.tr('Сохранить', 'Save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newText == null || newText.isEmpty) return;

    final res = await ApiClient.post(
      '$baseUrl/pages/groups/edit_post.php',
      widget.sessionCookie,
      expectJson: true,
      body: {
        'post_id': '${post['id']}',
        'content': newText,
        '_csrf': csrfToken,
      },
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data['status'] == 'success' && mounted) {
        setState(() {
          post['rawText'] = data['content']?.toString() ?? newText;
          post['text'] = '${post['rawText']} ${AppLocale.tr('(изменено)', '(edited)')}';
        });
      }
    }
  }

  Future<void> deletePost(String postId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удалить пост', 'Delete post')),
        content: Text(AppLocale.tr(
          'Удалить этот пост? Действие необратимо.',
          'Delete this post? This cannot be undone.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocale.tr('Удалить', 'Delete'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final res = await ApiClient.post(
      '$baseUrl/pages/groups/delete_post.php',
      widget.sessionCookie,
      expectJson: true,
      body: {'post_id': postId, '_csrf': csrfToken},
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data['status'] == 'success' && mounted) {
        setState(() => posts.removeWhere((p) => p['id'] == postId));
      }
    }
  }

  Future<void> sendGroupComment(String postId) async {
    final ctrl = commentCtrls[postId];
    if (ctrl == null || ctrl.text.trim().isEmpty) return;
    final text = ctrl.text.trim();
    final parentId = replyingTo[postId]?['id'] ?? '';
    ctrl.clear();
    setState(() => replyingTo.remove(postId));

    await ApiClient.post(
      '$baseUrl/pages/groups/add_comment.php',
      widget.sessionCookie,
      body: {
        'post_id': postId,
        'content': text,
        if (parentId.isNotEmpty) 'parent_id': parentId,
      },
    );
    loadGroup();
  }

  Future<void> deleteGroupComment(String commentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удалить комментарий', 'Delete comment')),
        content: Text(AppLocale.tr(
          'Удалить комментарий и все ответы на него?',
          'Delete this comment and all replies?',
        )),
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
      final res = await ApiClient.post(
        '$baseUrl/pages/groups/delete_comment.php',
        widget.sessionCookie,
        expectJson: true,
        body: {'comment_id': commentId, '_csrf': csrfToken},
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['status'] == 'success') {
          loadGroup();
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                (data is Map ? data['message']?.toString() : null) ??
                    AppLocale.tr('Не удалось удалить комментарий', 'Failed to delete comment'),
              ),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка сервера (${res.statusCode})', 'Server error (${res.statusCode})'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка удаления: $e', 'Delete error: $e'))),
        );
      }
    }
  }

  Future<void> reactToPost(Map<String, dynamic> post, String type) async {
    final postId = post['id']?.toString() ?? '';
    if (postId.isEmpty) return;
    try {
      await ApiClient.post(
        '$baseUrl/pages/groups/group.php?id=${widget.groupId}',
        widget.sessionCookie,
        extraHeaders: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: 'toggle_reaction=1&post_id=$postId&reaction_type=$type',
      );
      final countsRes = await ApiClient.get(
        '$baseUrl/pages/groups/group.php?id=${widget.groupId}&get_counts=1&post_id=$postId',
        widget.sessionCookie,
        expectJson: true,
      );
      if (countsRes.statusCode == 200 && mounted) {
        final c = jsonDecode(countsRes.body);
        setState(() {
          post['likes'] = int.tryParse(c['likes']?.toString() ?? '0') ?? 0;
          post['dislikes'] = int.tryParse(c['dislikes']?.toString() ?? '0') ?? 0;
          post['userReaction'] = c['user_reaction']?.toString();
        });
      }
    } catch (e) {
      debugPrint('$e');
    }
  }

  void showMembersSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                AppLocale.tr('Участники (${members.length})', 'Members (${members.length})'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            if (members.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(AppLocale.tr('Список участников пуст', 'Members list is empty')),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: members.length,
                  itemBuilder: (c, i) {
                    final m = members[i];
                    return ListTile(
                      leading: GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ImageViewerScreen(
                              imageUrl: userAvatarUrl(m['avatar']),
                              sessionCookie: widget.sessionCookie,
                            ),
                          ),
                        ),
                        child: UserAvatar(
                          rawUrl: m['avatar'],
                          sessionCookie: widget.sessionCookie,
                          radius: 20,
                        ),
                      ),
                      title: Text(m['name']!),
                      subtitle: Text(m['role']!),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(title: Text(m['name']!)),
                              body: ProfileTab(
                                sessionCookie: widget.sessionCookie,
                                userId: m['id'],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppSettingsController.instance,
        AppLocale.langNotifier,
        AppLocale.brailleNotifier,
        AppEmojiConfig.setNotifier,
      ]),
      builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: EmojiText(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.people_outline),
            tooltip: AppLocale.tr('Участники', 'Members'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GroupMembersScreen(
                  sessionCookie: widget.sessionCookie,
                  groupId: widget.groupId,
                  groupTitle: title,
                ),
              ),
            ),
          ),
          if (detectedAdmin)
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: AppLocale.tr('Управление группой', 'Manage group'),
              onPressed: () async {
                final res = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => ManageGroupScreen(
                      sessionCookie: widget.sessionCookie,
                      groupId: widget.groupId,
                    ),
                  ),
                );
                if (res == 'deleted' && context.mounted) {
                  Navigator.pop(context, true);
                } else if (res == true) {
                  loadGroup();
                }
              },
            ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: loadGroup,
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(12),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              GestureDetector(
                                onTap: avatarUrl.isNotEmpty
                                    ? () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => ImageViewerScreen(
                                              imageUrl: avatarUrl,
                                              sessionCookie: widget.sessionCookie,
                                            ),
                                          ),
                                        )
                                    : null,
                                child: UserAvatar(
                                  rawUrl: avatarUrl,
                                  sessionCookie: widget.sessionCookie,
                                  radius: 32,
                                  isGroup: true,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(title,
                                        style: const TextStyle(
                                            fontSize: 18, fontWeight: FontWeight.bold)),
                                    if (membersCount.isNotEmpty)
                                      GestureDetector(
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => GroupMembersScreen(
                                              sessionCookie: widget.sessionCookie,
                                              groupId: widget.groupId,
                                              groupTitle: title,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          membersCount,
                                          style: const TextStyle(color: Color(0xFF71AAEB)),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            EmojiText(description, enableLinks: true),
                          ],
                          if (!isMember || canLeave) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: toggleMembership,
                                child: Text(
                                  isMember
                                      ? AppLocale.tr('Покинуть группу', 'Leave group')
                                      : AppLocale.tr('Присоединиться', 'Join group'),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (canCreatePost) ...[
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            TextField(
                              controller: postCtrl,
                              maxLines: 2,
                              decoration: InputDecoration(
                                hintText: AppLocale.tr('Написать запись в группу', 'Write a post in group'),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            if (canPostAsGroup)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(AppLocale.tr('Опубликовать от имени группы', 'Post as group')),
                                value: postAsGroupSelected,
                                onChanged: (v) =>
                                    setState(() => postAsGroupSelected = v ?? false),
                              ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.perm_media, size: 18),
                                      label: Text(attachedMedia.isNotEmpty
                                          ? AppLocale.tr('Медиа: ${attachedMedia.length}', 'Media: ${attachedMedia.length}')
                                          : AppLocale.tr('Выбрать медиа', 'Attach media')),
                                      onPressed: _showGroupAttachmentMenu,
                                    ),
                                    if (attachedMedia.isNotEmpty)
                                      IconButton(
                                        icon: const Icon(Icons.close, size: 18),
                                        tooltip: AppLocale.tr('Очистить файлы', 'Clear files'),
                                        onPressed: () =>
                                            setState(() => attachedMedia.clear()),
                                      ),
                                  ],
                                ),
                                ElevatedButton(
                                  onPressed: createPost,
                                  child: Text(AppLocale.tr('Опубликовать', 'Post')),
                                ),
                              ],
                            ),
                            if (attachedMedia.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              MediaAttachmentPreviewStrip(
                                files: attachedMedia,
                                onRemove: (i) => setState(() => attachedMedia.removeAt(i)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  for (final p in posts)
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
                                  onTap: ((p['authorId'] as String).isNotEmpty ||
                                          (p['authorAvatar'] as String).isNotEmpty)
                                      ? () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => ImageViewerScreen(
                                                imageUrl: (p['authorId'] as String).isEmpty
                                                    ? p['authorAvatar']
                                                    : userAvatarUrl(p['authorAvatar']),
                                                sessionCookie: widget.sessionCookie,
                                              ),
                                            ),
                                          )
                                      : null,
                                  child: UserAvatar(
                                    rawUrl: p['authorAvatar'],
                                    sessionCookie: widget.sessionCookie,
                                    radius: 18,
                                    isGroup: (p['authorId'] as String).isEmpty,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      GestureDetector(
                                        onTap: (p['authorId'] as String).isNotEmpty
                                            ? () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) => Scaffold(
                                                      appBar: AppBar(title: EmojiText(p['author'], maxLines: 1, overflow: TextOverflow.ellipsis)),
                                                      body: ProfileTab(
                                                        sessionCookie: widget.sessionCookie,
                                                        userId: p['authorId'],
                                                      ),
                                                    ),
                                                  ),
                                                )
                                            : null,
                                        child: EmojiText(p['author'],
                                            style: const TextStyle(fontWeight: FontWeight.bold)),
                                      ),
                                      Text(p['time'],
                                          style: const TextStyle(
                                              fontSize: 11, color: Colors.grey)),
                                    ],
                                  ),
                                ),
                                if (p['canEdit'] == true)
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    onPressed: () => editPost(p),
                                  ),
                                if (p['canDelete'] == true)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        size: 20, color: Colors.red),
                                    onPressed: () => deletePost(p['id']),
                                  ),
                              ],
                            ),
                            if ((p['text'] as String).isNotEmpty) ...[
                              const SizedBox(height: 8),
                              EmojiText(p['text'], enableLinks: true),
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
                                      builder: (_) => MediaGalleryViewerScreen(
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
                                      builder: (_) => MediaGalleryViewerScreen(
                                        items: allMedia,
                                        initialIndex: imgs.length + vidIdx,
                                        sessionCookie: widget.sessionCookie,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                            if (((p['audios'] as List?) ?? []).isNotEmpty) ...[
                              const SizedBox(height: 8),
                              AnimatedBuilder(
                                animation: GlobalAudioService.instance,
                                builder: (context, _) {
                                  final audio = GlobalAudioService.instance;
                                  final postAudios = ((p['audios'] as List?) ?? [])
                                      .map((e) => Map<String, String>.from(e as Map))
                                      .toList();
                                  return Column(
                                    children: List.generate(postAudios.length, (i) {
                                      final t = postAudios[i];
                                      final active = audio.currentTitle == t['title'];
                                      return Card(
                                        color: Theme.of(context)
                                            .scaffoldBackgroundColor
                                            .withValues(alpha: 0.5),
                                        margin: const EdgeInsets.only(bottom: 6),
                                        child: ListTile(
                                          dense: true,
                                          leading: CircleAvatar(
                                            radius: 16,
                                            child: Icon(
                                              active && audio.isPlaying
                                                  ? Icons.pause
                                                  : Icons.play_arrow,
                                              size: 18,
                                            ),
                                          ),
                                          title: Text(
                                            t['title'] ?? AppLocale.tr('Аудио', 'Audio'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          onTap: () => audio.playAt(i, postAudios),
                                        ),
                                      );
                                    }),
                                  );
                                },
                              ),
                            ],
                            for (final d in ((p['docs'] as List?) ?? [])) ...[
                              const SizedBox(height: 8),
                              Card(
                                color: Theme.of(context)
                                    .scaffoldBackgroundColor
                                    .withValues(alpha: 0.5),
                                margin: EdgeInsets.zero,
                                child: ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.insert_drive_file),
                                  title: Text(
                                    d['name']?.toString() ?? AppLocale.tr('Документ', 'Document'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: const Icon(Icons.download),
                                  onTap: () => ApiClient.downloadAndOpen(
                                    context,
                                    d['url']?.toString() ?? '',
                                    widget.sessionCookie,
                                    fileName: d['name']?.toString(),
                                  ),
                                ),
                              ),
                            ],
                            if ((p['id'] as String).isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  ActionChip(
                                    avatar: AppSettingsController.instance.useThumbReactions
                                        ? Icon(
                                            p['userReaction'] == 'like'
                                                ? Icons.thumb_up
                                                : Icons.thumb_up_outlined,
                                            size: 17,
                                            color: p['userReaction'] == 'like'
                                                ? Colors.green
                                                : null,
                                          )
                                        : EmojiText('💩'),
                                    label: Text('${p['likes']}'),
                                    backgroundColor: p['userReaction'] == 'like'
                                        ? Colors.green.withValues(alpha: 0.25)
                                        : null,
                                    onPressed: () => reactToPost(p, 'like'),
                                  ),
                                  const SizedBox(width: 8),
                                  ActionChip(
                                    avatar: AppSettingsController.instance.useThumbReactions
                                        ? Icon(
                                            p['userReaction'] == 'dislike'
                                                ? Icons.thumb_down
                                                : Icons.thumb_down_outlined,
                                            size: 17,
                                            color: p['userReaction'] == 'dislike'
                                                ? Colors.red
                                                : null,
                                          )
                                        : EmojiText('🤮'),
                                    label: Text('${p['dislikes']}'),
                                    backgroundColor: p['userReaction'] == 'dislike'
                                        ? Colors.red.withValues(alpha: 0.25)
                                        : null,
                                    onPressed: () => reactToPost(p, 'dislike'),
                                  ),
                                ],
                              ),
                              const Divider(height: 18),
                              for (final c in (p['comments'] as List<Map<String, dynamic>>))
                                Padding(
                                  padding: EdgeInsets.only(
                                    bottom: 8,
                                    left: c['isReply'] == true ? 26 : 0,
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      GestureDetector(
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => ImageViewerScreen(
                                              imageUrl: userAvatarUrl(c['avatar']?.toString()),
                                              sessionCookie: widget.sessionCookie,
                                            ),
                                          ),
                                        ),
                                        child: UserAvatar(
                                          rawUrl: c['avatar']?.toString(),
                                          sessionCookie: widget.sessionCookie,
                                          radius: 14,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                GestureDetector(
                                                  onTap: (c['userId'] ?? '').isNotEmpty
                                                      ? () => Navigator.push(
                                                            context,
                                                            MaterialPageRoute(
                                                              builder: (_) => Scaffold(
                                                                appBar: AppBar(
                                                                    title: EmojiText(c['name'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis)),
                                                                body: ProfileTab(
                                                                  sessionCookie:
                                                                      widget.sessionCookie,
                                                                  userId: c['userId'],
                                                                ),
                                                              ),
                                                            ),
                                                          )
                                                      : null,
                                                  child: EmojiText(
                                                    c['name'] ?? '',
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 12),
                                                  ),
                                                ),
                                                if ((c['date'] ?? '').isNotEmpty)
                                                  Text(
                                                    c['date']!,
                                                    style: const TextStyle(
                                                        fontSize: 10, color: Colors.grey),
                                                  ),
                                              ],
                                            ),
                                            if ((c['replyTo'] ?? '').toString().isNotEmpty)
                                              EmojiText(
                                                c['replyTo'],
                                                style: const TextStyle(
                                                    fontSize: 11, color: Colors.grey),
                                              ),
                                            const SizedBox(height: 2),
                                            EmojiText(
                                              c['text'] ?? '',
                                              style: const TextStyle(fontSize: 13),
                                              enableLinks: true,
                                            ),
                                            Row(
                                              children: [
                                                if ((c['id'] ?? '').toString().isNotEmpty)
                                                  GestureDetector(
                                                    onTap: () {
                                                      final pid = p['id'] as String;
                                                      final ctrl = commentCtrls[pid];
                                                      final author = c['name']?.toString() ?? '';
                                                      setState(() {
                                                        replyingTo[pid] = {
                                                          'id': c['id'].toString(),
                                                          'author': author,
                                                        };
                                                      });
                                                      if (AppSettingsController.instance.autoMentionOnReply &&
                                                          ctrl != null &&
                                                          author.isNotEmpty &&
                                                          !ctrl.text.startsWith('$author, ')) {
                                                        ctrl.text = '$author, ${ctrl.text}';
                                                        ctrl.selection = TextSelection.fromPosition(
                                                          TextPosition(offset: ctrl.text.length),
                                                        );
                                                      }
                                                    },
                                                    child: Padding(
                                                      padding: const EdgeInsets.only(top: 4, right: 12),
                                                      child: Text(
                                                        AppLocale.tr('Ответить', 'Reply'),
                                                        style: const TextStyle(
                                                            fontSize: 11, color: Color(0xFF71AAEB)),
                                                      ),
                                                    ),
                                                  ),
                                                if (c['canDelete'] == true &&
                                                    (c['id'] ?? '').toString().isNotEmpty)
                                                  GestureDetector(
                                                    onTap: () => deleteGroupComment(c['id']),
                                                    child: Padding(
                                                      padding: const EdgeInsets.only(top: 4),
                                                      child: Text(
                                                        AppLocale.tr('Удалить', 'Delete'),
                                                        style: const TextStyle(
                                                            fontSize: 11, color: Colors.red),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (replyingTo[p['id']] != null)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(AppSettingsController.instance.cornerRadius),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      EmojiText(
                                        AppLocale.tr(
                                          'Ответ ${replyingTo[p['id']]!['author']}',
                                          'Reply to ${replyingTo[p['id']]!['author']}',
                                        ),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      GestureDetector(
                                        onTap: () => setState(() => replyingTo.remove(p['id'])),
                                        child: const Icon(Icons.close, size: 16),
                                      ),
                                    ],
                                  ),
                                ),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: commentCtrls[p['id']],
                                      decoration: InputDecoration(
                                        hintText: AppLocale.tr('Написать комментарий', 'Write a comment'),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.send),
                                    onPressed: () => sendGroupComment(p['id']),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (isLoadingMore)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
      ),
    );
  }
}

class ManageGroupScreen extends StatefulWidget {
  final String sessionCookie;
  final String groupId;
  const ManageGroupScreen({super.key, required this.sessionCookie, required this.groupId});

  @override
  State<ManageGroupScreen> createState() => ManageGroupScreenState();
}

class ManageGroupScreenState extends State<ManageGroupScreen> {
  bool isLoading = true;
  final nameCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  String originalName = '';
  String currentAvatar = '';
  String permissions = 'all';
  bool postsAsGroup = false;
  final List<Map<String, dynamic>> manageMembers = [];

  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    descCtrl.dispose();
    super.dispose();
  }

  Future<void> loadSettings() async {
    manageMembers.clear();
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/groups/manage_group.php?id=${widget.groupId}',
        widget.sessionCookie,
      );
      if (res.statusCode == 200) {
        final doc = html_parser.parse(res.body);
        originalName = doc.querySelector('#name')?.attributes['value']?.trim() ?? '';
        nameCtrl.text = originalName;
        descCtrl.text = doc.querySelector('#description')?.text.trim() ?? '';
        currentAvatar = fixUrl(doc.querySelector('.current-avatar img')?.attributes['src']);

        final adminOpt = doc.querySelector('#post_permissions option[value="admins_only"]');
        permissions =
            (adminOpt != null && adminOpt.attributes.containsKey('selected'))
                ? 'admins_only'
                : 'all';

        final chk = doc.querySelector('input[name="posts_as_group"]');
        postsAsGroup = chk != null && chk.attributes.containsKey('checked');

        for (final card in doc.querySelectorAll('.members-list .member-card')) {
          final link = card.querySelector('.member-name a');
          final href = link?.attributes['href'] ?? '';
          final uid = href.contains('user_id=')
              ? href.split('user_id=').last.split('&').first
              : '';
          final mName = link?.text.trim() ?? '';
          final mRole = card.querySelector('.member-role')?.text.trim() ?? '';
          final mAvatar = fixUrl(card.querySelector('img.member-avatar')?.attributes['src']);

          final actions = <Map<String, String>>[];
          for (final form in card.querySelectorAll('.member-actions form')) {
            final mid = form.querySelector('input[name="member_id"]')?.attributes['value'] ?? uid;
            final act = form.querySelector('input[name="action"]')?.attributes['value'] ?? '';
            final title = form.querySelector('button')?.attributes['title'] ?? act;
            if (mid.isNotEmpty && act.isNotEmpty) {
              actions.add({'memberId': mid, 'action': act, 'title': title});
            }
          }

          if (mName.isNotEmpty) {
            manageMembers.add({
              'id': uid,
              'name': mName,
              'role': mRole,
              'avatar': mAvatar,
              'actions': actions,
            });
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> updateAvatar() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() => isLoading = true);
    await ApiClient.multipartPost(
      '$baseUrl/pages/groups/manage_group.php?id=${widget.groupId}',
      widget.sessionCookie,
      fields: {'update_avatar': '1'},
      files: [MapEntry('new_avatar', picked.path)],
    );
    await loadSettings();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Аватар группы обновлён', 'Group avatar updated'))),
      );
    }
  }

  Future<void> manageMemberAction(String memberId, String action, String label) async {
    if (action == 'remove') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppLocale.tr('Удалить участника', 'Remove member')),
          content: Text(AppLocale.tr(
            'Вы уверены, что хотите удалить этого пользователя из группы?',
            'Are you sure you want to remove this user from the group?',
          )),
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
    }

    await ApiClient.post(
      '$baseUrl/pages/groups/manage_group.php?id=${widget.groupId}',
      widget.sessionCookie,
      body: {
        'manage_member': '1',
        'member_id': memberId,
        'action': action,
      },
    );
    await loadSettings();
  }

  Future<void> saveInfo() async {
    await ApiClient.post(
      '$baseUrl/pages/groups/manage_group.php?id=${widget.groupId}',
      widget.sessionCookie,
      body: {
        'update_group_info': '1',
        'name': nameCtrl.text.trim(),
        'description': descCtrl.text.trim(),
      },
    );
    await ApiClient.post(
      '$baseUrl/pages/groups/manage_group.php?id=${widget.groupId}',
      widget.sessionCookie,
      body: {
        'update_post_settings': '1',
        'post_permissions': permissions,
        if (postsAsGroup) 'posts_as_group': '1',
      },
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Настройки группы сохранены', 'Group settings saved'))),
      );
      Navigator.pop(context, true);
    }
  }

  Future<void> deleteGroupDialog() async {
    final confirmCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удалить группу навсегда?', 'Delete group forever?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppLocale.tr(
              'Чтобы удалить группу, введите её название:\n«$originalName»',
              'To delete the group, enter its name:\n"$originalName"',
            )),
            const SizedBox(height: 10),
            TextField(
              controller: confirmCtrl,
              decoration: InputDecoration(
                hintText: AppLocale.tr('Название группы', 'Group name'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () {
              if (confirmCtrl.text.trim() == originalName) {
                Navigator.pop(ctx, true);
              }
            },
            child: Text(AppLocale.tr('Удалить', 'Delete'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    final entered = confirmCtrl.text.trim();
    confirmCtrl.dispose();
    if (confirm != true) return;

    await ApiClient.post(
      '$baseUrl/pages/groups/manage_group.php?id=${widget.groupId}',
      widget.sessionCookie,
      body: {
        'delete_group': '1',
        'confirm_name': entered,
      },
    );
    if (mounted) Navigator.pop(context, 'deleted');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppSettingsController.instance,
        AppLocale.langNotifier,
        AppLocale.brailleNotifier,
        AppEmojiConfig.setNotifier,
      ]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(AppLocale.tr('Управление группой', 'Manage group'))),
        body: isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: currentAvatar.isNotEmpty
                            ? () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ImageViewerScreen(
                                      imageUrl: currentAvatar,
                                      sessionCookie: widget.sessionCookie,
                                    ),
                                  ),
                                )
                            : null,
                        child: UserAvatar(
                          rawUrl: currentAvatar,
                          sessionCookie: widget.sessionCookie,
                          radius: 30,
                          isGroup: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.photo_camera),
                        label: Text(AppLocale.tr('Обновить аватар', 'Update avatar')),
                        onPressed: updateAvatar,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: AppLocale.tr('Название группы', 'Group name'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: AppLocale.tr('Описание', 'Description'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: permissions,
                    decoration: InputDecoration(
                      labelText: AppLocale.tr('Кто может публиковать', 'Who can post'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(value: 'all', child: Text(AppLocale.tr('Все участники', 'All members'))),
                      DropdownMenuItem(
                          value: 'admins_only', child: Text(AppLocale.tr('Только админы и модераторы', 'Admins & moderators only'))),
                    ],
                    onChanged: (v) => setState(() => permissions = v ?? 'all'),
                  ),
                  CheckboxListTile(
                    title: Text(AppLocale.tr('Разрешить публикацию от имени группы', 'Allow posting as group')),
                    value: postsAsGroup,
                    onChanged: (v) => setState(() => postsAsGroup = v ?? false),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: saveInfo,
                    child: Text(AppLocale.tr('Сохранить настройки', 'Save settings')),
                  ),
                  const Divider(height: 32),
                  Text(AppLocale.tr('Участники (${manageMembers.length})', 'Members (${manageMembers.length})'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  for (final m in manageMembers)
                    Card(
                      child: ListTile(
                        leading: GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ImageViewerScreen(
                                imageUrl: userAvatarUrl(m['avatar']?.toString()),
                                sessionCookie: widget.sessionCookie,
                              ),
                            ),
                          ),
                          child: UserAvatar(
                            rawUrl: m['avatar']?.toString(),
                            sessionCookie: widget.sessionCookie,
                            radius: 20,
                          ),
                        ),
                        title: EmojiText(m['name'], maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(m['role']),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final act in (m['actions'] as List<Map<String, String>>))
                              IconButton(
                                tooltip: act['title'],
                                icon: Icon(
                                  act['action'] == 'remove'
                                      ? Icons.person_remove
                                      : Icons.shield_outlined,
                                  color: act['action'] == 'remove' ? Colors.red : Colors.blue,
                                ),
                                onPressed: () => manageMemberAction(
                                  act['memberId']!,
                                  act['action']!,
                                  act['title']!,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const Divider(height: 32),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                    ),
                    icon: const Icon(Icons.delete_forever),
                    label: Text(AppLocale.tr('Удалить группу навсегда', 'Delete group forever')),
                    onPressed: deleteGroupDialog,
                  ),
                ],
              ),
      ),
    );
  }
}

class GroupMembersScreen extends StatefulWidget {
  final String sessionCookie;
  final String groupId;
  final String groupTitle;

  const GroupMembersScreen({
    super.key,
    required this.sessionCookie,
    required this.groupId,
    required this.groupTitle,
  });

  @override
  State<GroupMembersScreen> createState() => GroupMembersScreenState();
}

class GroupMembersScreenState extends State<GroupMembersScreen> {
  final searchCtrl = TextEditingController();
  final List<Map<String, String>> members = [];
  String totalText = '';
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadMembers();
  }

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  Future<void> loadMembers({String query = ''}) async {
    setState(() => isLoading = true);
    members.clear();
    try {
      final q = query.trim();
      final url = q.isEmpty
          ? '$baseUrl/pages/groups/group_members.php?id=${widget.groupId}'
          : '$baseUrl/pages/groups/group_members.php?id=${widget.groupId}&search=${Uri.encodeQueryComponent(q)}';
      final res = await ApiClient.get(url, widget.sessionCookie);
      if (res.statusCode == 200) {
        final doc = html_parser.parse(res.body);
        totalText = doc.querySelector('.members-header p')?.text.trim() ?? '';
        for (final card in doc.querySelectorAll('.members-grid .member-card')) {
          final link = card.querySelector('.member-name a');
          final href = link?.attributes['href'] ?? '';
          final uid = href.contains('user_id=')
              ? href.split('user_id=').last.split('&').first
              : '';
          final mName = link?.text.trim() ?? '';
          final mAvatar = fixUrl(card.querySelector('img.member-avatar')?.attributes['src']);
          final mRole = (card.querySelector('.member-role')?.text ?? '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          if (mName.isNotEmpty) {
            members.add({
              'id': uid,
              'name': mName,
              'avatar': mAvatar,
              'role': mRole,
            });
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppSettingsController.instance,
        AppLocale.langNotifier,
        AppLocale.brailleNotifier,
        AppEmojiConfig.setNotifier,
      ]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: EmojiText(
            AppLocale.tr('Участники: ${widget.groupTitle}', 'Members: ${widget.groupTitle}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: searchCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (v) => loadMembers(query: v),
                      decoration: InputDecoration(
                        hintText: AppLocale.tr('Поиск по имени', 'Search by name'),
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => loadMembers(query: searchCtrl.text),
                    child: Text(AppLocale.tr('Найти', 'Find')),
                  ),
                ],
              ),
            ),
            if (totalText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(totalText, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ),
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : members.isEmpty
                      ? Center(child: Text(AppLocale.tr('Участники не найдены', 'No members found')))
                      : ListView.separated(
                          itemCount: members.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (ctx, i) {
                            final m = members[i];
                            final av = m['avatar'] ?? '';
                            return ListTile(
                              leading: GestureDetector(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ImageViewerScreen(
                                      imageUrl: userAvatarUrl(av),
                                      sessionCookie: widget.sessionCookie,
                                    ),
                                  ),
                                ),
                                child: UserAvatar(
                                  rawUrl: av,
                                  sessionCookie: widget.sessionCookie,
                                  radius: 20,
                                ),
                              ),
                              title: EmojiText(m['name'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(m['role'] ?? ''),
                              onTap: (m['id'] ?? '').isNotEmpty
                                  ? () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => Scaffold(
                                            appBar: AppBar(
                                              title: EmojiText(m['name'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                                            ),
                                            body: ProfileTab(
                                              sessionCookie: widget.sessionCookie,
                                              userId: m['id'],
                                            ),
                                          ),
                                        ),
                                      )
                                  : null,
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}