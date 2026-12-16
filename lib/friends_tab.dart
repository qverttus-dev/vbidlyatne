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

        if (widget.userId == null) {
          for (final reqItem in doc.querySelectorAll('.request-item, .friend-request')) {
            final nameEl = reqItem.querySelector('.friend-name, strong, a');
            final imgEl = reqItem.querySelector('img');
            final linkEl = reqItem.querySelector('a[href*="user_id="]');
            final href = linkEl?.attributes['href'] ?? '';
            final id = href.contains('user_id=')
                ? href.split('user_id=').last.split('&').first
                : '';
            final reqId =
                reqItem.querySelector('input[name="request_id"]')?.attributes['value'] ?? id;

            if (nameEl != null && id.isNotEmpty) {
              requests.add({
                'id': id,
                'reqId': reqId,
                'name': nameEl.text.trim(),
                'avatar': fixUrl(imgEl?.attributes['src']),
              });
            }
          }
        }

        for (final item in doc.querySelectorAll('.friend-item')) {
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
      await ApiClient.post(
        '$baseUrl/pages/profile/friends.php',
        widget.sessionCookie,
        body: {
          'request_id': reqId,
          'friend_id': userId,
          if (accept) 'accept_request': '1' else 'decline_request': '1',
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
                  ListTile(
                    leading: _avatarTile(r['avatar'] ?? ''),
                    title: EmojiText(
                      r['name'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.check_circle, color: Colors.green),
                          onPressed: () => handleRequest(r['id']!, r['reqId']!, true),
                        ),
                        IconButton(
                          icon: const Icon(Icons.cancel, color: Colors.red),
                          onPressed: () => handleRequest(r['id']!, r['reqId']!, false),
                        ),
                      ],
                    ),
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