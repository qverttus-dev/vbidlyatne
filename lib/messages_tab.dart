import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'app_config.dart';
import 'chat_screen.dart';
import 'feed_tab.dart';
import 'settings_screen.dart';

class MessagesTab extends StatefulWidget {
  final String sessionCookie;
  final VoidCallback onReadUpdated;

  const MessagesTab({super.key, required this.sessionCookie, required this.onReadUpdated});

  @override
  State<MessagesTab> createState() => MessagesTabState();
}

class MessagesTabState extends State<MessagesTab> {
  List<dynamic> conversations = [];
  bool isLoading = true;
  Map<int, String> drafts = {};
  List<int> pinnedIds = [];
  Set<int> mutedIds = {};

  @override
  void initState() {
    super.initState();
    _loadPrefsFlags();
    loadConversations();
  }

  Future<void> _loadPrefsFlags() async {
    final p = await NotificationService.instance.getPinnedConversationIds();
    final m = await NotificationService.instance.getMutedConversationIds();
    if (mounted) {
      setState(() {
        pinnedIds = p;
        mutedIds = m;
      });
    }
  }

  Future<void> loadConversations() async {
    await _loadPrefsFlags();
    if (conversations.isEmpty) {
      final cached = await OfflineCache.read('messages_conversations');
      final loadedDrafts = await ChatDrafts.getAllDrafts();
      if (cached != null && cached.isNotEmpty) {
        try {
          final list = jsonDecode(cached);
          if (list is List && mounted) {
            setState(() {
              conversations = list;
              drafts = loadedDrafts;
              isLoading = false;
            });
          }
        } catch (_) {}
      }
    }

    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/messages/list_json.php',
        widget.sessionCookie,
        expectJson: true,
      );
      final loadedDrafts = await ChatDrafts.getAllDrafts();
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (mounted && data['ok'] == true && data['conversations'] is List) {
          await OfflineCache.write(
            'messages_conversations',
            jsonEncode(data['conversations']),
          );
          setState(() {
            conversations = data['conversations'];
            drafts = loadedDrafts;
            isLoading = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  String getChatTitle(dynamic conv) {
    for (final key in ['display_name', 'other_username', 'username', 'title', 'name']) {
      final val = conv[key]?.toString().trim() ?? '';
      if (val.isNotEmpty && val != 'null') return val;
    }
    return AppLocale.tr('Диалог #${conv['id']}', 'Chat #${conv['id']}');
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

  Future<void> _showConversationActions(int convId, String title) async {
    if (convId <= 0) return;
    final isPinned = pinnedIds.contains(convId);
    final isMuted = mutedIds.contains(convId);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: EmojiText(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(isPinned ? Icons.push_pin : Icons.push_pin_outlined),
              title: Text(
                isPinned
                    ? AppLocale.tr('Открепить чат', 'Unpin chat')
                    : AppLocale.tr('Закрепить чат', 'Pin chat'),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                await NotificationService.instance.togglePinConversation(convId);
                await _loadPrefsFlags();
              },
            ),
            ListTile(
              leading: Icon(
                isMuted
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
              ),
              title: Text(
                isMuted
                    ? AppLocale.tr('Включить уведомления', 'Unmute notifications')
                    : AppLocale.tr('Заглушить уведомления', 'Mute notifications'),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                await NotificationService.instance.toggleMuteConversation(convId);
                await _loadPrefsFlags();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AppLocale.langNotifier, AppLocale.brailleNotifier, AppEmojiConfig.setNotifier]),
      builder: (context, _) {
        final orderedConvs = <dynamic>[];
        if (conversations.isNotEmpty) {
          for (final pid in pinnedIds) {
            for (final c in conversations) {
              final cid = int.tryParse(c['id']?.toString() ?? '0') ?? 0;
              if (cid == pid) orderedConvs.add(c);
            }
          }
          for (final c in conversations) {
            final cid = int.tryParse(c['id']?.toString() ?? '0') ?? 0;
            if (!pinnedIds.contains(cid)) orderedConvs.add(c);
          }
        }

        Widget body;
        if (isLoading) {
          body = const Center(child: CircularProgressIndicator());
        } else if (orderedConvs.isEmpty) {
          body = Center(child: Text(AppLocale.tr('У вас пока нет диалогов', 'No chats yet')));
        } else {
          body = RefreshIndicator(
            onRefresh: loadConversations,
            child: ListView.separated(
              itemCount: orderedConvs.length,
              separatorBuilder: (ctx, idx) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final conv = orderedConvs[index];
                final title = getChatTitle(conv);
                final isGroup = conv['type']?.toString() == 'group';
                final av = fixUrl(conv['display_avatar']?.toString() ?? conv['other_avatar']?.toString());
                final unread = int.tryParse(conv['unread_count']?.toString() ?? '0') ?? 0;
                final convId = int.tryParse(conv['id']?.toString() ?? '0') ?? 0;
                final draftText = (drafts[convId] ?? '').trim();
                final isPinned = pinnedIds.contains(convId);
                final isMuted = mutedIds.contains(convId);

                return ListTile(
                  leading: GestureDetector(
                    onTap: (!isGroup || av.isNotEmpty)
                        ? () => _openAvatar(isGroup ? av : userAvatarUrl(av))
                        : null,
                    child: UserAvatar(
                      rawUrl: av,
                      sessionCookie: widget.sessionCookie,
                      radius: 20,
                      isGroup: isGroup,
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: EmojiText(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (isMuted) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.notifications_off, size: 15, color: Colors.grey),
                      ],
                    ],
                  ),
                  subtitle: draftText.isNotEmpty
                      ? Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: AppLocale.tr('Черновик: ', 'Draft: '),
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              TextSpan(text: draftText),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : EmojiText(
                          (conv['last_message']?.toString() ?? '').isNotEmpty
                              ? conv['last_message'].toString()
                              : AppLocale.tr('Нет сообщений', 'No messages'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isPinned) ...[
                        const Icon(Icons.push_pin, size: 13, color: Colors.grey),
                        const SizedBox(width: 4),
                      ],
                      Text(conv['last_message_time']?.toString() ?? '',
                          style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                  if (unread > 0) ...[
                    const SizedBox(height: 4),
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: isMuted ? Colors.grey : Colors.red,
                      child: Text('$unread',
                          style: const TextStyle(fontSize: 10, color: Colors.white)),
                    ),
                  ],
                ],
              ),
              onLongPress: convId > 0 ? () => _showConversationActions(convId, title) : null,
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => ChatScreen(
                   sessionCookie: widget.sessionCookie,
                   conversationId: convId,
                   title: title,
                   initialAvatarUrl: av,
                   isGroupChat: isGroup,
                 ),
                  ),
                );
                loadConversations();
                widget.onReadUpdated();
              },
            );
          },
        ),
      );
    }

    return Scaffold(
          body: body,
          floatingActionButton: FloatingActionButton(
            tooltip: AppLocale.tr('Новый чат', 'New chat'),
            child: const Icon(Icons.edit),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NewChatScreen(sessionCookie: widget.sessionCookie),
                ),
              );
              loadConversations();
              widget.onReadUpdated();
            },
          ),
        );
      },
    );
  }
}

class NewChatScreen extends StatefulWidget {
  final String sessionCookie;
  const NewChatScreen({super.key, required this.sessionCookie});

  @override
  State<NewChatScreen> createState() => NewChatScreenState();
}

class NewChatScreenState extends State<NewChatScreen> {
  final List<Map<String, String>> friends = [];
  final List<Map<String, String>> searchResults = [];
  final Set<String> selectedIds = {};

  final searchCtrl = TextEditingController();
  final groupNameCtrl = TextEditingController();

  bool isLoadingFriends = true;
  bool isSearching = false;
  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadFriendsFromNewPage();
  }

  @override
  void dispose() {
    searchCtrl.dispose();
    groupNameCtrl.dispose();
    super.dispose();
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

  Future<void> _loadFriendsFromNewPage() async {
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/messages/new.php',
        widget.sessionCookie,
      );
      if (res.statusCode == 200) {
        final doc = html_parser.parse(res.body);
        for (final item in doc.querySelectorAll('#group-tab .user-item')) {
          final id = item.querySelector('input[name="users[]"]')?.attributes['value'] ?? '';
          final name = item.querySelector('span')?.text.trim() ?? '';
          final av = fixUrl(item.querySelector('img')?.attributes['src']);
          if (id.isNotEmpty && name.isNotEmpty) {
            friends.add({'id': id, 'name': name, 'avatar': av});
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoadingFriends = false);
  }

  Future<void> _searchUsers() async {
    final q = searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      isSearching = true;
      searchResults.clear();
    });
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/profile/search.php?search=${Uri.encodeQueryComponent(q)}',
        widget.sessionCookie,
      );
      if (res.statusCode == 200) {
        final doc = html_parser.parse(res.body);
        for (final a in doc.querySelectorAll('a[href*="index.php?user_id="]')) {
          final href = a.attributes['href'] ?? '';
          final uid = href.split('user_id=').last.split('&').first;
          final spanText = a.querySelector('span')?.text.trim() ?? '';
          final name = spanText.isNotEmpty ? spanText : a.text.trim();
          final img = a.querySelector('img') ?? a.parent?.querySelector('img');
          final av = fixUrl(img?.attributes['src']);
          if (uid.isNotEmpty &&
              name.isNotEmpty &&
              !searchResults.any((u) => u['id'] == uid)) {
            searchResults.add({'id': uid, 'name': name, 'avatar': av});
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isSearching = false);
  }

  int _extractConvId(dynamic res) {
    final loc = res.headers['location'] ?? '';
    final locMatch = RegExp(r'id=(\d+)').firstMatch(loc);
    if (locMatch != null) return int.tryParse(locMatch.group(1)!) ?? 0;

    final bodyMatch = RegExp(r'window\.conversationId\s*=\s*(\d+)').firstMatch(res.body);
    if (bodyMatch != null) return int.tryParse(bodyMatch.group(1)!) ?? 0;
    return 0;
  }

  Future<void> _startPrivateChat(String userId, String title, [String avatarUrl = '']) async {
    setState(() => isSubmitting = true);
    try {
      final res = await ApiClient.post(
        '$baseUrl/pages/messages/new.php',
        widget.sessionCookie,
        body: {'friend_id': userId, 'start_private': '1'},
      );
      final convId = _extractConvId(res);
      if (convId > 0 && mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              initialAvatarUrl: avatarUrl,
            isGroupChat: false,
              sessionCookie: widget.sessionCookie,
              conversationId: convId,
              title: title,
            ),
          ),
        );
        return;
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) {
      setState(() => isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Не удалось создать диалог', 'Failed to create chat'))),
      );
    }
  }

  Future<void> _createGroupChat() async {
    final name = groupNameCtrl.text.trim();
    if (name.isEmpty || selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocale.tr(
            'Введите название и выберите участников',
            'Enter a name and select participants',
          )),
        ),
      );
      return;
    }
    setState(() => isSubmitting = true);
    try {
      final bodyParts = <String>[
        'group_name=${Uri.encodeQueryComponent(name)}',
        'create_group=1',
        for (final uid in selectedIds) 'users[]=${Uri.encodeQueryComponent(uid)}',
      ];
      final res = await ApiClient.post(
        '$baseUrl/pages/messages/new.php',
        widget.sessionCookie,
        extraHeaders: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: bodyParts.join('&'),
      );
      final convId = _extractConvId(res);
      if (convId > 0 && mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              isGroupChat: true,
              sessionCookie: widget.sessionCookie,
              conversationId: convId,
              title: name,
            ),
          ),
        );
        return;
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) {
      setState(() => isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocale.tr('Не удалось создать групповой чат', 'Failed to create group chat')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final privateUsers = searchCtrl.text.trim().isNotEmpty ? searchResults : friends;

    return AnimatedBuilder(
      animation: Listenable.merge([AppLocale.langNotifier, AppLocale.brailleNotifier, AppEmojiConfig.setNotifier]),
      builder: (context, _) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(AppLocale.tr('Новый чат', 'New chat')),
            bottom: TabBar(
              tabs: [
                Tab(text: AppLocale.tr('Личный чат', 'Direct chat')),
                Tab(text: AppLocale.tr('Групповой чат', 'Group chat')),
              ],
            ),
          ),
          body: isSubmitting
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: searchCtrl,
                                  onChanged: (_) => setState(() {}),
                                  onSubmitted: (_) => _searchUsers(),
                                  decoration: InputDecoration(
                                    hintText: AppLocale.tr('Поиск пользователя', 'Search user'),
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: _searchUsers,
                                child: Text(AppLocale.tr('Найти', 'Find')),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: isLoadingFriends || isSearching
                              ? const Center(child: CircularProgressIndicator())
                              : privateUsers.isEmpty
                                  ? Center(
                                      child: Text(AppLocale.tr('Пользователи не найдены', 'No users found')),
                                    )
                                  : ListView.builder(
                                      itemCount: privateUsers.length,
                                      itemBuilder: (_, i) {
                                        final u = privateUsers[i];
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
                                            u['name'] ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: const Icon(Icons.chat_bubble_outline),
                                          onTap: () => _startPrivateChat(u['id']!, u['name']!, av),
                                        );
                                      },
                                    ),
                        ),
                      ],
                    ),
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: TextField(
                            controller: groupNameCtrl,
                            decoration: InputDecoration(
                              labelText: AppLocale.tr('Название группового чата', 'Group chat name'),
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        Expanded(
                          child: isLoadingFriends
                              ? const Center(child: CircularProgressIndicator())
                              : friends.isEmpty
                                  ? Center(
                                      child: Text(AppLocale.tr('Нет друзей для добавления', 'No friends to add')),
                                    )
                                  : ListView.builder(
                                      itemCount: friends.length,
                                      itemBuilder: (_, i) {
                                        final f = friends[i];
                                        final id = f['id']!;
                                        final av = f['avatar'] ?? '';
                                        final checked = selectedIds.contains(id);
                                        return CheckboxListTile(
                                          secondary: GestureDetector(
                                            onTap: () => _openAvatar(userAvatarUrl(av)),
                                            child: UserAvatar(
                                              rawUrl: av,
                                              sessionCookie: widget.sessionCookie,
                                              radius: 20,
                                            ),
                                          ),
                                          value: checked,
                                          title: EmojiText(
                                            f['name']!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          onChanged: (v) {
                                            setState(() {
                                              if (v == true) {
                                                selectedIds.add(id);
                                              } else {
                                                selectedIds.remove(id);
                                              }
                                            });
                                          },
                                        );
                                      },
                                    ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _createGroupChat,
                              child: Text(AppLocale.tr(
                                'Создать чат (${selectedIds.length})',
                                'Create chat (${selectedIds.length})',
                              )),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}