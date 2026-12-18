import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'app_config.dart';
import 'feed_tab.dart';
import 'profile_tab.dart';

class FriendsTab extends StatefulWidget {
  final String sessionCookie;
  final String? userId;
  const FriendsTab({super.key, required this.sessionCookie, this.userId});

  @override
  State<FriendsTab> createState() => FriendsTabState();
}

class FriendsTabState extends State<FriendsTab> {
  final List<Map<String, String>> friends = [];
  final List<Map<String, String>> requests = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadFriends();
  }

  Future<void> loadFriends() async {
    final cacheKey = 'friends_${widget.userId ?? 'me'}';
    if (friends.isEmpty && requests.isEmpty) {
      final cached = await OfflineCache.read(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        try {
          final data = jsonDecode(cached);
          if (data is Map && mounted) {
            final fList = ((data['friends'] as List?) ?? [])
                .whereType<Map>()
                .map((e) => Map<String, String>.from(
                      e.map((k, v) => MapEntry(k.toString(), v.toString())),
                    ))
                .toList();
            final rList = ((data['requests'] as List?) ?? [])
                .whereType<Map>()
                .map((e) => Map<String, String>.from(
                      e.map((k, v) => MapEntry(k.toString(), v.toString())),
                    ))
                .toList();
            setState(() {
              friends.addAll(fList);
              requests.addAll(rList);
              isLoading = false;
            });
          }
        } catch (_) {}
      }
    }

    if (friends.isEmpty && requests.isEmpty && mounted) {
      setState(() => isLoading = true);
    }

    try {
      final url = widget.userId == null
          ? '$baseUrl/pages/profile/friends.php'
          : '$baseUrl/pages/profile/friends.php?user_id=${widget.userId}';
      final res = await ApiClient.get(url, widget.sessionCookie);

      if (res.statusCode == 200) {
        friends.clear();
        requests.clear();
        final doc = html_parser.parse(res.body);
        final seenReqIds = <String>{};

        void addReq(dynamic el) {
          final nameEl = el.querySelector('.friend-name, strong, a');
          final imgEl = el.querySelector('img');
          final linkEl = el.querySelector('a[href*="user_id="]');
          final href = linkEl?.attributes['href'] ?? '';
          final uidInput =
              el.querySelector('input[name="user_id"]')?.attributes['value'] ?? '';
          final id = uidInput.isNotEmpty
              ? uidInput
              : (href.contains('user_id=')
                  ? href.split('user_id=').last.split('&').first
                  : '');
          final reqId =
              el.querySelector('input[name="request_id"]')?.attributes['value'] ?? id;
          final name = nameEl?.text.trim() ?? '';
          if (name.isNotEmpty && id.isNotEmpty && seenReqIds.add(id)) {
            requests.add({
              'id': id,
              'reqId': reqId,
              'name': name,
              'avatar': fixUrl(imgEl?.attributes['src']),
            });
          }
        }

        if (widget.userId == null) {
          for (final reqItem in doc.querySelectorAll('.request-item, .friend-request')) {
            addReq(reqItem);
          }
        }

        for (final item in doc.querySelectorAll('.friend-item')) {
          final isIncomingReq = item.querySelector(
                'form[action*="process_friend_request"], button[name="accept_friend"], button[name="reject_friend"]',
              ) !=
              null;
          if (isIncomingReq) {
            if (widget.userId == null) addReq(item);
            continue;
          }

          final nameEl = item.querySelector('.friend-name');
          final imgEl = item.querySelector('img');
          final linkEl = item.querySelector('a');
          final href = linkEl?.attributes['href'] ?? '';
          final id = href.contains('user_id=')
              ? href.split('user_id=').last.split('&').first
              : '';

          if (nameEl != null) {
            friends.add({
              'id': id,
              'name': nameEl.text.trim(),
              'avatar': fixUrl(imgEl?.attributes['src']),
            });
          }
        }

        await OfflineCache.write(
          cacheKey,
          jsonEncode({'friends': friends, 'requests': requests}),
        );
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> handleRequest(String userId, String reqId, bool accept) async {
    try {
      final targetUid = userId.isNotEmpty ? userId : reqId;
      await ApiClient.post(
        '$baseUrl/pages/profile/process_friend_request.php',
        widget.sessionCookie,
        body: {
          'user_id': targetUid,
          'redirect_url': '/pages/profile/friends.php',
          if (accept) 'accept_friend': '1' else 'reject_friend': '1',
        },
      );
      loadFriends();
    } catch (e) {
      debugPrint('$e');
    }
  }

  Future<void> removeFriend(String friendId, String friendName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удаление из друзей', 'Remove friend')),
        content: Text(AppLocale.tr('Удалить $friendName из друзей?', 'Remove $friendName from friends?')),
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
        body: {'friend_id': friendId, 'remove_friend': '1'},
      );
      loadFriends();
    } catch (e) {
      debugPrint('$e');
    }
  }

  Widget _avatarTile(String av) {
    final full = userAvatarUrl(av);
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImageViewerScreen(
            imageUrl: full,
            sessionCookie: widget.sessionCookie,
          ),
        ),
      ),
      child: UserAvatar(
        rawUrl: av,
        sessionCookie: widget.sessionCookie,
        radius: 20,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AppLocale.langNotifier, AppLocale.brailleNotifier, AppEmojiConfig.setNotifier]),
      builder: (context, _) {
        if (isLoading) return const Center(child: CircularProgressIndicator());
        if (friends.isEmpty && requests.isEmpty) {
          return Center(
            child: Text(AppLocale.tr('Список друзей пуст', 'Friends list is empty')),
          );
        }

        return RefreshIndicator(
          onRefresh: loadFriends,
          child: ListView(
            children: [
              if (widget.userId == null && requests.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Text(
                    AppLocale.tr(
                      'Входящие заявки (${requests.length})',
                      'Incoming requests (${requests.length})',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.amber),
                  ),
                ),
                for (final r in requests)
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (ctx) => Scaffold(
                            appBar: AppBar(
                              title: Text(r['name'] ?? AppLocale.tr('Профиль', 'Profile')),
                            ),
                            body: ProfileTab(sessionCookie: widget.sessionCookie, userId: r['id']),
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _avatarTile(r['avatar'] ?? ''),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      EmojiText(
                                        r['name'] ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        AppLocale.tr('Хочет добавить вас в друзья', 'Wants to add you as a friend'),
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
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
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.check, size: 18),
                                    label: Text(AppLocale.tr('Принять', 'Accept')),
                                    onPressed: () => handleRequest(r['id']!, r['reqId']!, true),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      backgroundColor: Colors.red.withValues(alpha: 0.08),
                                      side: BorderSide(color: Colors.red.withValues(alpha: 0.45)),
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.close, size: 18),
                                    label: Text(AppLocale.tr('Отклонить', 'Decline')),
                                    onPressed: () => handleRequest(r['id']!, r['reqId']!, false),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Divider(thickness: 2),
              ],
              for (final f in friends)
                ListTile(
                  leading: _avatarTile(f['avatar'] ?? ''),
                  title: EmojiText(
                    f['name'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('ID: ${f['id']}'),
                  trailing: widget.userId == null
                      ? IconButton(
                          icon: const Icon(Icons.person_remove, color: Colors.red),
                          tooltip: AppLocale.tr('Удалить из друзей', 'Remove friend'),
                          onPressed: () => removeFriend(f['id'] ?? '', f['name'] ?? ''),
                        )
                      : null,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (ctx) => Scaffold(
                        appBar: AppBar(
                          title: Text(f['name'] ?? AppLocale.tr('Профиль', 'Profile')),
                        ),
                        body: ProfileTab(sessionCookie: widget.sessionCookie, userId: f['id']),
                      ),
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