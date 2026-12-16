import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'app_config.dart';
import 'audio_tab.dart';
import 'feed_tab.dart';
import 'groups_module.dart';
import 'profile_tab.dart';

class SearchScreen extends StatefulWidget {
  final String sessionCookie;
  const SearchScreen({super.key, required this.sessionCookie});

  @override
  State<SearchScreen> createState() => SearchScreenState();
}

class SearchScreenState extends State<SearchScreen> {
  final searchCtrl = TextEditingController();
  final List<Map<String, String>> userResults = [];
  final List<Map<String, String>> audioResults = [];
  final List<Map<String, String>> groupResults = [];
  final List<Map<String, String>> userPlaylists = [];
  bool isLoading = false;
  bool hasSearched = false;

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  Future<void> doSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;

    setState(() {
      isLoading = true;
      hasSearched = true;
      userResults.clear();
      audioResults.clear();
      groupResults.clear();
      userPlaylists.clear();
    });

    try {
      final url =
          '$baseUrl/pages/profile/search.php?search=${Uri.encodeQueryComponent(q)}';
      final res = await ApiClient.get(url, widget.sessionCookie);
      if (res.statusCode == 200) {
        final doc = html_parser.parse(res.body);

        for (final a in doc.querySelectorAll('a[href*="index.php?user_id="]')) {
          final href = a.attributes['href'] ?? '';
          final id = href.split('user_id=').last.split('&').first;
          final title = a.text.trim();
          final img = a.parent?.querySelector('img') ?? a.querySelector('img');
          if (id.isNotEmpty &&
              title.isNotEmpty &&
              !userResults.any((r) => r['id'] == id)) {
            userResults.add({
              'id': id,
              'title': title,
              'avatar': fixUrl(img?.attributes['src']),
            });
          }
        }

        for (final opt in doc.querySelectorAll('select[name="playlist_id"] option')) {
          final pid = (opt.attributes['value'] ?? '').trim();
          final pname = opt.text.trim();
          if (pid.isNotEmpty && !userPlaylists.any((p) => p['id'] == pid)) {
            userPlaylists.add({'id': pid, 'name': pname});
          }
        }

        for (final item in doc.querySelectorAll('li.audio-result-item')) {
          final title = item.querySelector('.audio-info strong')?.text.trim() ??
              item.querySelector('.audio-info p')?.text.trim() ??
              '';
          final pList = item.querySelectorAll('.audio-info p');
          final author = pList.length > 1 ? pList[1].text.trim() : '';
          final src = item
                  .querySelector('audio source, audio')
                  ?.attributes['src'] ??
              '';
          final audioId =
              item.querySelector('input[name="audio_id"]')?.attributes['value'] ?? '';
          if (title.isNotEmpty && src.isNotEmpty) {
            audioResults.add({
              'id': audioId,
              'title': title,
              'author': author,
              'url': Uri.encodeFull(fixUrl(src)),
            });
          }
        }
      }

      final qLower = q.toLowerCase();
      int offset = 0;
      bool hasMore = true;
      int guard = 0;
      while (hasMore && guard < 5) {
        guard++;
        final gRes = await ApiClient.get(
          '$baseUrl/pages/groups/ajax_load_public_groups.php?offset=$offset&limit=20',
          widget.sessionCookie,
          expectJson: true,
        );
        if (gRes.statusCode != 200) break;
        final gData = jsonDecode(gRes.body);
        if (gData['success'] != true || gData['groups'] is! List) break;
        final list = gData['groups'] as List;
        for (final g in list) {
          final gName = g['name']?.toString() ?? '';
          final gDesc = g['description']?.toString() ?? '';
          final gid = g['id']?.toString() ?? '';
          if (gid.isNotEmpty &&
              (gName.toLowerCase().contains(qLower) ||
                  gDesc.toLowerCase().contains(qLower)) &&
              !groupResults.any((e) => e['id'] == gid)) {
            groupResults.add({
              'id': gid,
              'title': gName,
              'desc': gDesc,
              'count': g['member_count']?.toString() ?? '0',
              'avatar': fixUrl(g['avatar_url']?.toString() ?? g['avatar']?.toString()),
            });
          }
        }
        offset += list.length;
        hasMore = gData['has_more'] == true && list.isNotEmpty;
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> _copyAudio(String audioId) async {
    if (audioId.isEmpty) return;
    await ApiClient.post(
      '$baseUrl/pages/profile/search.php',
      widget.sessionCookie,
      body: {'action': 'copy_audio', 'audio_id': audioId},
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Добавлено в ваши аудиозаписи', 'Added to your audio'))),
      );
    }
  }

  Future<void> _addToPlaylist(String audioId) async {
    if (audioId.isEmpty || userPlaylists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('У вас пока нет плейлистов', 'You have no playlists yet'))),
      );
      return;
    }

    final pid = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                AppLocale.tr('Добавить в плейлист', 'Add to playlist'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            for (final pl in userPlaylists)
              ListTile(
                leading: const Icon(Icons.playlist_play),
                title: EmojiText(pl['name'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(ctx, pl['id']),
              ),
          ],
        ),
      ),
    );
    if (pid == null || pid.isEmpty) return;

    await ApiClient.post(
      '$baseUrl/pages/profile/search.php',
      widget.sessionCookie,
      body: {
        'action': 'add_to_playlist',
        'audio_id': audioId,
        'playlist_id': pid,
      },
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Трек добавлен в плейлист', 'Track added to playlist'))),
      );
    }
  }

  void _openAvatar(String url) {
    if (url.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImageViewerScreen(
          imageUrl: url,
          sessionCookie: widget.sessionCookie,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AppLocale.langNotifier, AppLocale.brailleNotifier, AppEmojiConfig.setNotifier]),
      builder: (context, _) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: TextField(
              controller: searchCtrl,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: doSearch,
              decoration: InputDecoration(
                hintText: AppLocale.tr('Поиск людей, музыки, групп', 'Search people, music, groups'),
                border: InputBorder.none,
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.search),
                onPressed: () => doSearch(searchCtrl.text),
              ),
            ],
            bottom: TabBar(
              tabs: [
                Tab(text: AppLocale.tr('Люди (${userResults.length})', 'People (${userResults.length})')),
                Tab(text: AppLocale.tr('Музыка (${audioResults.length})', 'Music (${audioResults.length})')),
                Tab(text: AppLocale.tr('Группы (${groupResults.length})', 'Groups (${groupResults.length})')),
              ],
            ),
          ),
          body: isLoading
              ? const Center(child: CircularProgressIndicator())
              : !hasSearched
                  ? Center(
                      child: Text(
                        AppLocale.tr('Введите запрос для поиска', 'Enter a search query'),
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : TabBarView(
                      children: [
                        userResults.isEmpty
                            ? Center(child: Text(AppLocale.tr('Пользователи не найдены', 'No users found')))
                            : ListView.separated(
                                itemCount: userResults.length,
                                separatorBuilder: (_, _) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final u = userResults[i];
                                  final av = u['avatar'] ?? '';
                                  return ListTile(
                                    leading: GestureDetector(
                                      onTap: () => _openAvatar(userAvatarUrl(av)),
                                      child: UserAvatar(
                                        rawUrl: av,
                                        sessionCookie: widget.sessionCookie,
                                        radius: 20,
                                      ),
                                    ),
                                    title: EmojiText(
                                      u['title'] ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text('ID: ${u['id']}'),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => Scaffold(
                                          appBar: AppBar(
                                            title: EmojiText(
                                              u['title'] ?? '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          body: ProfileTab(
                                            sessionCookie: widget.sessionCookie,
                                            userId: u['id'],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                        audioResults.isEmpty
                            ? Center(child: Text(AppLocale.tr('Аудиозаписи не найдены', 'No audio found')))
                            : AnimatedBuilder(
                                animation: GlobalAudioService.instance,
                                builder: (context, _) {
                                  final audio = GlobalAudioService.instance;
                                  return ListView.separated(
                                    itemCount: audioResults.length,
                                    separatorBuilder: (_, _) => const Divider(height: 1),
                                    itemBuilder: (_, i) {
                                      final t = audioResults[i];
                                      final active = audio.currentTitle == t['title'];
                                      final id = t['id'] ?? '';
                                      return ListTile(
                                        leading: CircleAvatar(
                                          child: Icon(active && audio.isPlaying
                                              ? Icons.pause
                                              : Icons.play_arrow),
                                        ),
                                        title: EmojiText(
                                          t['title'] ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontWeight: active
                                                  ? FontWeight.bold
                                                  : FontWeight.normal),
                                        ),
                                        subtitle: EmojiText(
                                          t['author'] ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (id.isNotEmpty)
                                              IconButton(
                                                icon: const Icon(Icons.add),
                                                tooltip: AppLocale.tr('В мои аудиозаписи', 'Add to my audio'),
                                                onPressed: () => _copyAudio(id),
                                              ),
                                            if (id.isNotEmpty)
                                              IconButton(
                                                icon: const Icon(Icons.playlist_add),
                                                tooltip: AppLocale.tr('В плейлист', 'Add to playlist'),
                                                onPressed: () => _addToPlaylist(id),
                                              ),
                                          ],
                                        ),
                                        onTap: () => audio.playAt(i, audioResults),
                                      );
                                    },
                                  );
                                },
                              ),
                        groupResults.isEmpty
                            ? Center(child: Text(AppLocale.tr('Сообщества не найдены', 'No groups found')))
                            : ListView.separated(
                                itemCount: groupResults.length,
                                separatorBuilder: (_, _) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final g = groupResults[i];
                                  final av = g['avatar'] ?? '';
                                  return ListTile(
                                    leading: GestureDetector(
                                      onTap: av.isNotEmpty ? () => _openAvatar(av) : null,
                                      child: UserAvatar(
                                        rawUrl: av,
                                        sessionCookie: widget.sessionCookie,
                                        radius: 20,
                                        isGroup: true,
                                      ),
                                    ),
                                    title: EmojiText(
                                      g['title'] ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(AppLocale.tr('Участников: ${g['count']}', 'Members: ${g['count']}')),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => GroupDetailScreen(
                                          sessionCookie: widget.sessionCookie,
                                          groupId: g['id']!,
                                          initialTitle: g['title'] ?? AppLocale.tr('Сообщество', 'Group'),
                                          isAdmin: false,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
        ),
      ),
    );
  }
}