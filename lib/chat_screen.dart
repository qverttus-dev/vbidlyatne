import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'app_config.dart';
import 'feed_tab.dart';
import 'profile_tab.dart';
import 'settings_screen.dart';
import 'package:camera/camera.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class ChatScreen extends StatefulWidget {
  final String sessionCookie;
  final int conversationId;
  final String title;
  final String? initialAvatarUrl;
  final bool? isGroupChat;

  const ChatScreen({
    super.key,
    required this.sessionCookie,
    required this.conversationId,
    required this.title,
    this.initialAvatarUrl,
    this.isGroupChat,
  });

  @override
  State<ChatScreen> createState() => ChatScreenState();
}

class ChatScreenState extends State<ChatScreen> {
  final List<Map<String, dynamic>> messages = [];
  final List<Map<String, String>> participants = [];
  bool isLoading = true;
  bool isSending = false;
  bool hasLeftChat = false;
  bool _headerResolved = false;

  bool isRecordingVoice = false;
  int recordSeconds = 0;
  Timer? _recordTimer;
  final AudioRecorder _audioRecorder = AudioRecorder();

  String csrfToken = '';
  String currentUserId = '';
  String chatType = 'private';
  String? otherUserId;
  String otherAvatarUrl = '';

  final msgController = TextEditingController();
  final scrollController = ScrollController();
  final AudioPlayer voicePlayer = AudioPlayer();
  String? playingVoiceUrl;

  List<File> attachedFiles = [];
  Timer? pollTimer;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _typingStopTimer;
  Timer? _typingUiTimer;
  Timer? _draftSaveTimer;
  final Map<String, Map<String, dynamic>> _typingPeers = {};

  bool _showScrollDownBtn = false;
  bool _isSearching = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  final List<int> _searchMatches = [];
  int _currentMatchPos = 0;
  final Map<int, GlobalKey> _msgKeys = {};

  void _onChatScroll() {
    if (!scrollController.hasClients) return;
    final distFromBottom =
        scrollController.position.maxScrollExtent - scrollController.position.pixels;
    final shouldShow = distFromBottom > 180;
    if (shouldShow != _showScrollDownBtn && mounted) {
      setState(() => _showScrollDownBtn = shouldShow);
    }
  }

  void _scrollToBottomSmooth() {
    if (!scrollController.hasClients) return;
    scrollController.animateTo(
      scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _updateSearch(String q) {
    final clean = q.trim().toLowerCase();
    final found = <int>[];
    if (clean.isNotEmpty) {
      for (int i = messages.length - 1; i >= 0; i--) {
        final content = (messages[i]['content']?.toString() ?? '').toLowerCase();
        if (content.contains(clean)) {
          found.add(i);
        }
      }
    }
    setState(() {
      _searchQuery = q;
      _searchMatches
        ..clear()
        ..addAll(found);
      _currentMatchPos = 0;
    });
    if (found.isNotEmpty) {
      _scrollToMessageIndex(found[0]);
    }
  }

  void _stepSearch(int delta) {
    if (_searchMatches.isEmpty) return;
    final nextPos =
        (_currentMatchPos + delta + _searchMatches.length) % _searchMatches.length;
    setState(() => _currentMatchPos = nextPos);
    _scrollToMessageIndex(_searchMatches[nextPos]);
  }

  void _scrollToMessageIndex(int msgIndex) {
    if (!scrollController.hasClients || messages.isEmpty) return;
    final ctx = _msgKeys[msgIndex]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 220),
        alignment: 0.35,
      );
      return;
    }
    final fraction = msgIndex / (messages.length > 1 ? messages.length - 1 : 1);
    final approx = (scrollController.position.maxScrollExtent * fraction)
        .clamp(0.0, scrollController.position.maxScrollExtent);
    scrollController.jumpTo(approx);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final afterCtx = _msgKeys[msgIndex]?.currentContext;
      if (afterCtx != null) {
        Scrollable.ensureVisible(
          afterCtx,
          duration: const Duration(milliseconds: 200),
          alignment: 0.35,
        );
      }
    });
  }

  Widget _buildMessageText(String text, bool isMine, Color mineTextColor) {
    final baseStyle = TextStyle(color: isMine ? mineTextColor : null);
    final linkCol = isMine
        ? mineTextColor
        : AppSettingsController.instance.effectiveAccentColor(context);
    final q = _searchQuery.trim();
    if (!_isSearching || q.isEmpty) {
      return EmojiText(
        text,
        style: baseStyle,
        enableLinks: true,
        linkColor: linkCol,
      );
    }
    final lowerText = text.toLowerCase();
    final lowerQ = q.toLowerCase();
    if (!lowerText.contains(lowerQ)) {
      return EmojiText(
        text,
        style: baseStyle,
        enableLinks: true,
        linkColor: linkCol,
      );
    }
    final spans = <TextSpan>[];
    int start = 0;
    while (true) {
      final idx = lowerText.indexOf(lowerQ, start);
      if (idx < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start)));
        }
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + q.length),
          style: TextStyle(
            backgroundColor: Colors.amber.withValues(alpha: 0.55),
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
      start = idx + q.length;
    }
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }

  Future<void> _saveChatCache() async {
    try {
      final slice = messages.length > 120
          ? messages.sublist(messages.length - 120)
          : messages;
      await OfflineCache.write(
        'chat_${widget.conversationId}',
        jsonEncode({
          'chatType': chatType,
          'otherUserId': otherUserId,
          'otherAvatarUrl': otherAvatarUrl,
          'participants': participants,
          'messages': slice,
        }),
      );
    } catch (_) {}
  }

  @override
  void initState() {
    if (widget.isGroupChat == true) {
      chatType = 'group';
      _headerResolved = true;
    } else if (widget.initialAvatarUrl != null) {
      otherAvatarUrl = widget.initialAvatarUrl!;
      _headerResolved = true;
    }
    super.initState();
    scrollController.addListener(_onChatScroll);
    NotificationService.instance.activeChatConversationId = widget.conversationId;
    voicePlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playingVoiceUrl = null);
    });
    
    loadChatHtml();
    _loadDraft();
    ApiClient.get(
      '$baseUrl/pages/api/mark_read.php?conversation_id=${widget.conversationId}',
      widget.sessionCookie,
    );
    VbWebSocketService.instance.ensureConnected(widget.sessionCookie);
    VbWebSocketService.instance.joinConversation(widget.conversationId);
    _wsSub = VbWebSocketService.instance.events.listen(_onWsEvent);
    pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => pollNew());
  }

  Future<void> _loadDraft() async {
    final saved = await ChatDrafts.getDraft(widget.conversationId);
    if (saved.isNotEmpty && mounted && msgController.text.isEmpty) {
      msgController.text = saved;
      msgController.selection = TextSelection.fromPosition(
        TextPosition(offset: saved.length),
      );
      setState(() {});
    }
  }

  @override
  void dispose() {
    if (NotificationService.instance.activeChatConversationId == widget.conversationId) {
      NotificationService.instance.activeChatConversationId = null;
    }
    _wsSub?.cancel();
    _typingStopTimer?.cancel();
    _typingUiTimer?.cancel();
    VbWebSocketService.instance.sendTyping(widget.conversationId, 'stop');
    VbWebSocketService.instance.leaveConversation(widget.conversationId);
    pollTimer?.cancel();
    _recordTimer?.cancel();
    _audioRecorder.dispose();
    voicePlayer.dispose();
    _draftSaveTimer?.cancel();
    ChatDrafts.saveDraft(widget.conversationId, msgController.text);
    _searchCtrl.dispose();
    msgController.dispose();
    scrollController.removeListener(_onChatScroll);
    scrollController.dispose();
    super.dispose();
  }

  String _dateKeyFromDt(DateTime dt) {
    final l = dt.toLocal();
    final m = l.month.toString().padLeft(2, '0');
    final d = l.day.toString().padLeft(2, '0');
    return '${l.year}-$m-$d';
  }

  String _dateKeyFromRaw(dynamic raw) {
    final s = raw?.toString().trim() ?? '';
    if (s.isEmpty) return '';
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})(?:[ T](\d{2}:\d{2})(:\d{2})?(Z|[+-]\d\d:?\d\d)?)?$')
        .firstMatch(s);
    if (m != null) {
      if (m.group(2) != null) {
        final tz = m.group(4) ?? 'Z';
        final sec = m.group(3) ?? ':00';
        final parsed = DateTime.tryParse('${m.group(1)}T${m.group(2)}$sec$tz');
        if (parsed != null) return _dateKeyFromDt(parsed);
      }
      return m.group(1)!;
    }
    return '';
  }

  String _formatDateBadge(String key) {
    final dt = DateTime.tryParse(key);
    if (dt == null) return key;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return AppLocale.tr('Сегодня', 'Today');
    if (diff == 1) return AppLocale.tr('Вчера', 'Yesterday');
    const ruMonths = [
      'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
      'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
    ];
    const enMonths = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final months = AppLocale.lang == 'en' ? enMonths : ruMonths;
    final mName = months[(dt.month - 1).clamp(0, 11)];
    if (dt.year != now.year) {
      return '${dt.day} $mName ${dt.year}';
    }
    return '${dt.day} $mName';
  }

  void _onWsEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final convId = int.tryParse(event['conversation_id']?.toString() ?? '0') ?? 0;
    if (convId != widget.conversationId) return;

    if (event['type'] == 'new_message' && event['message'] is Map) {
      final msg = Map<String, dynamic>.from(event['message'] as Map);
      final id = int.tryParse(msg['id']?.toString() ?? '0') ?? 0;
      final uid = msg['user_id']?.toString() ?? '';
      _typingPeers.remove(uid);
      if (messages.any((m) => m['id'] == id)) {
        setState(() {});
        return;
      }
      final atts = _parseJsonAttachments(msg['attachments']);
      final isMine = currentUserId.isNotEmpty
          ? uid == currentUserId
          : (otherUserId != null && uid != otherUserId);
      final av = isMine
          ? ''
          : _resolveSenderAvatar(uid, fixUrl(msg['avatar']?.toString()));
      if (!isMine && chatType == 'private') {
        for (final m in messages) {
          if (m['isMine'] == true) m['isRead'] = true;
        }
      }
      final dateKey = _dateKeyFromRaw(msg['created_at'] ?? msg['date']);
      setState(() {
        messages.add({
          'id': id,
          'sender': isMine ? '' : (msg['username']?.toString() ?? ''),
          'content': msg['content']?.toString() ?? '',
          'attachments': atts,
          'time': '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
          'dateKey': dateKey.isNotEmpty ? dateKey : _dateKeyFromDt(DateTime.now()),
          'isMine': isMine,
          'isRead': msg['is_read'] == true || msg['is_read'] == 1,
          'senderId': isMine ? '' : uid,
          'senderAvatar': av,
        });
      });
      _saveChatCache();
      scrollToBottom();
      if (!isMine) {
        ApiClient.get(
          '$baseUrl/pages/api/mark_read.php?conversation_id=${widget.conversationId}',
          widget.sessionCookie,
        );
      }
    } else if (event['type'] == 'typing') {
      final uid = event['user_id']?.toString() ?? '';
      if (uid.isEmpty || uid == currentUserId) return;
      if (event['state'] == 'stop') {
        _typingPeers.remove(uid);
      } else {
        _typingPeers[uid] = {
          'name': event['username']?.toString() ?? AppLocale.tr('Кто-то', 'Someone'),
          'expires': DateTime.now().add(const Duration(seconds: 5)),
        };
        _typingUiTimer?.cancel();
        _typingUiTimer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted) {
            t.cancel();
            return;
          }
          final now = DateTime.now();
          _typingPeers.removeWhere((_, v) => (v['expires'] as DateTime).isBefore(now));
          if (_typingPeers.isEmpty) t.cancel();
          setState(() {});
        });
      }
      setState(() {});
    }
  }

  void _sendTypingStop() {
    _typingStopTimer?.cancel();
    _typingStopTimer = null;
    VbWebSocketService.instance.sendTyping(widget.conversationId, 'stop');
  }

  void _onInputChanged(String val) {
    if (val.trim().isEmpty) {
      _sendTypingStop();
    } else {
      VbWebSocketService.instance.sendTyping(widget.conversationId, 'start');
      _typingStopTimer?.cancel();
      _typingStopTimer = Timer(const Duration(seconds: 3), _sendTypingStop);
    }
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(
      const Duration(milliseconds: 250),
      () => ChatDrafts.saveDraft(widget.conversationId, val),
    );
    setState(() {});
  }

  String _typingText() {
    final now = DateTime.now();
    _typingPeers.removeWhere((_, v) => (v['expires'] as DateTime).isBefore(now));
    if (_typingPeers.isEmpty) return '';
    final names = _typingPeers.values.map((v) => v['name'].toString()).toList();
    if (names.length == 1) return AppLocale.tr('${names[0]} печатает', '${names[0]} is typing');
    if (names.length == 2) return AppLocale.tr('${names[0]} и ${names[1]} печатают', '${names[0]} and ${names[1]} are typing');
    return AppLocale.tr('${names[0]} и ещё ${names.length - 1} печатают', '${names[0]} and ${names.length - 1} more are typing');
  }

  List<Map<String, String>> _parseJsonAttachments(dynamic rawList) {
    final result = <Map<String, String>>[];
    if (rawList is! List) return result;
    for (final a in rawList) {
      final type = a['file_type']?.toString() ?? 'file';
      final url = fixUrl(a['file_path']?.toString());
      final name = a['file_name']?.toString() ?? url.split('/').last;
      if (url.isNotEmpty) {
        result.add({'type': type, 'url': url, 'name': name});
      }
    }
    return result;
  }

  String _resolveSenderAvatar(String senderId, String rawAvatar) {
    if (rawAvatar.isNotEmpty) return rawAvatar;
    if (senderId.isNotEmpty) {
      for (final p in participants) {
        if (p['id'] == senderId && (p['avatar'] ?? '').isNotEmpty) {
          return p['avatar']!;
        }
      }
    }
    return '';
  }

  String _formatRecordTime(int sec) {
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> loadChatHtml() async {
    if (messages.isEmpty) {
      final cached = await OfflineCache.read('chat_${widget.conversationId}');
      if (cached != null && cached.isNotEmpty) {
        try {
          final data = jsonDecode(cached);
          if (data is Map && mounted) {
            final restoredMsgs = ((data['messages'] as List?) ?? [])
                .whereType<Map>()
                .map((raw) {
              final m = Map<String, dynamic>.from(raw);
              m['attachments'] = ((m['attachments'] as List?) ?? [])
                  .whereType<Map>()
                  .map((a) => Map<String, String>.from(
                        a.map((k, v) => MapEntry(k.toString(), v.toString())),
                      ))
                  .toList();
              return m;
            }).toList();
            final restoredParts = ((data['participants'] as List?) ?? [])
                .whereType<Map>()
                .map((p) => Map<String, String>.from(
                      p.map((k, v) => MapEntry(k.toString(), v.toString())),
                    ))
                .toList();
            if (restoredMsgs.isNotEmpty || restoredParts.isNotEmpty) {
              setState(() {
                chatType = data['chatType']?.toString() ?? chatType;
                otherUserId = data['otherUserId']?.toString() ?? otherUserId;
                final av = data['otherAvatarUrl']?.toString() ?? '';
                if (av.isNotEmpty) otherAvatarUrl = av;
                participants
                  ..clear()
                  ..addAll(restoredParts);
                messages
                  ..clear()
                  ..addAll(restoredMsgs);
                _headerResolved = true;
                isLoading = false;
              });
              scrollToBottom();
            }
          }
        } catch (_) {}
      }
    }

    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/messages/conversation.php?id=${widget.conversationId}',
        widget.sessionCookie,
      );

      if (res.statusCode == 200) {
        messages.clear();
        participants.clear();
        VbWebSocketService.instance.updateCredentialsFromHtml(
          res.body,
          widget.sessionCookie,
        );
        VbWebSocketService.instance.ensureConnected(widget.sessionCookie);
        final csrfMatch =
            RegExp(r'window\.__csrfToken\s*=\s*"([^"]+)"').firstMatch(res.body);
        if (csrfMatch != null) csrfToken = csrfMatch.group(1) ?? '';

        final uidMatch =
            RegExp(r'window\.currentUserId\s*=\s*(\d+)').firstMatch(res.body);
        if (uidMatch != null) currentUserId = uidMatch.group(1) ?? '';

        final typeMatch =
            RegExp(r'window\.chatType\s*=\s*"([^"]+)"').firstMatch(res.body);
        if (typeMatch != null) chatType = typeMatch.group(1) ?? 'private';

        final doc = html_parser.parse(res.body);
        hasLeftChat = doc.querySelector('#rejoinChatBtnBig, #rejoinChatBtn') != null;

        otherUserId = null;
     if (chatType == 'private') {
       final profileLink =
           doc.querySelector('.chat-header a[href*="index.php?user_id="]');
       if (profileLink != null) {
         final href = profileLink.attributes['href'] ?? '';
         otherUserId = href.split('user_id=').last.split('&').first;
       }
       final loadedAv =
           fixUrl(doc.querySelector('.chat-header-avatar img')?.attributes['src']);
       if (loadedAv.isNotEmpty) {
         otherAvatarUrl = loadedAv;
       }
     } else {
       otherAvatarUrl = '';
     }
     _headerResolved = true;

        for (final p in doc.querySelectorAll('#participantsPanel .participant-item')) {
          final link = p.querySelector('a.participant-name');
          final href = link?.attributes['href'] ?? '';
          final uid = href.contains('user_id=')
              ? href.split('user_id=').last.split('&').first
              : '';
          final pName = link?.text.trim() ?? '';
          final badge = p.querySelector('.participant-badge')?.text.trim() ?? '';
          final av = fixUrl(p.querySelector('img.participant-avatar')?.attributes['src']);
          if (pName.isNotEmpty) {
            participants.add({
              'id': uid,
              'name': badge.isNotEmpty ? '$pName $badge' : pName,
              'avatar': av,
            });
          }
        }

        for (final el in doc.querySelectorAll('.message')) {
          final id = int.tryParse(el.attributes['data-message-id'] ?? '0') ?? 0;
          final rawAttrDate =
              el.attributes['data-created-at'] ?? el.attributes['data-date'] ?? '';
          final dateKey = _dateKeyFromRaw(rawAttrDate);
          final isMine = el.classes.contains('my-message');
          final isRead = el.querySelector('.msg-tick.read') != null;

          final senderName =
              el.querySelector('.message-sender-name')?.text.trim() ?? '';
          final senderHref =
              el.querySelector('a.message-sender-name')?.attributes['href'] ?? '';
          final senderId = senderHref.contains('user_id=')
              ? senderHref.split('user_id=').last.split('&').first
              : '';
          final senderAvatar = _resolveSenderAvatar(
            senderId,
            fixUrl(el.querySelector('img.message-sender-avatar')?.attributes['src']),
          );
          el.querySelector('.message-sender')?.remove();

          final atts = <Map<String, String>>[];
          for (final img in el.querySelectorAll('.attachment-img img, .message-attachments img')) {
            final u = fixUrl(img.attributes['src']);
            if (u.isNotEmpty) atts.add({'type': 'image', 'url': u, 'name': ''});
          }
          for (final vc in el.querySelectorAll('video.video-circle-msg')) {
            final u = fixUrl(vc.attributes['src'] ?? vc.querySelector('source')?.attributes['src']);
            if (u.isNotEmpty) atts.add({'type': 'video_circle', 'url': u, 'name': ''});
          }
          for (final vid in el.querySelectorAll('.message-attachments video:not(.video-circle-msg)')) {
            final u = fixUrl(vid.querySelector('source')?.attributes['src'] ?? vid.attributes['src']);
            if (u.isNotEmpty) atts.add({'type': 'video', 'url': u, 'name': ''});
          }
          for (final va in el.querySelectorAll('.voice-msg-bubble audio')) {
            final u = fixUrl(va.attributes['src'] ?? va.querySelector('source')?.attributes['src']);
            if (u.isNotEmpty) {
              atts.add({'type': 'voice', 'url': u, 'name': AppLocale.tr('Голосовое', 'Voice')});
            }
          }
          for (final aud in el.querySelectorAll('.message-attachments > audio')) {
            final u = fixUrl(aud.querySelector('source')?.attributes['src'] ?? aud.attributes['src']);
            if (u.isNotEmpty) {
              atts.add({'type': 'audio', 'url': u, 'name': AppLocale.tr('Аудио', 'Audio')});
            }
          }
          for (final fLink in el.querySelectorAll('a.attachment-file')) {
            final u = fixUrl(fLink.attributes['href']);
            final fName = fLink.text.trim();
            if (u.isNotEmpty) atts.add({'type': 'file', 'url': u, 'name': fName});
          }

          el.querySelectorAll('.message-attachments').forEach((n) => n.remove());

          final timeEl = el.querySelector('.message-time');
          final timeText = timeEl?.text.trim() ?? '';
          timeEl?.remove();

          final content = el.text.trim();

          if (content.isNotEmpty || atts.isNotEmpty) {
            messages.add({
              'id': id,
              'sender': isMine ? '' : senderName,
              'content': content,
              'attachments': atts,
              'time': timeText,
              'dateKey': dateKey,
              'isMine': isMine,
              'isRead': isRead,
              'senderId': isMine ? '' : senderId,
              'senderAvatar': isMine ? '' : senderAvatar,
            });
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    
    if (messages.isNotEmpty) {
      await _saveChatCache();
    }
    if (mounted) {
      _headerResolved = true;
      setState(() => isLoading = false);
      scrollToBottom();
    }
  }

  Future<void> pollNew() async {
    if (hasLeftChat || isLoading || VbWebSocketService.instance.isConnected) return;
    final lastId = messages.isEmpty ? 0 : messages.last['id'];
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/messages/check_messages.php?conversation_id=${widget.conversationId}&last_id=$lastId',
        widget.sessionCookie,
        expectJson: true,
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body);
        if (list is List && list.isNotEmpty) {
          bool added = false;
          for (final item in list) {
            final id = int.tryParse(item['id']?.toString() ?? '0') ?? 0;
            if (!messages.any((m) => m['id'] == id)) {
              final atts = _parseJsonAttachments(item['attachments']);
              final uid = item['user_id']?.toString() ?? '';
              final isMine = currentUserId.isNotEmpty
                  ? uid == currentUserId
                  : (otherUserId != null && uid != otherUserId);
              final av = isMine
                  ? ''
                  : _resolveSenderAvatar(uid, fixUrl(item['avatar']?.toString()));
              if (!isMine && chatType == 'private') {
                for (final m in messages) {
                  if (m['isMine'] == true) m['isRead'] = true;
                }
              }
              final dKey = _dateKeyFromRaw(item['created_at'] ?? item['date']);

              messages.add({
                'id': id,
                'sender': isMine ? '' : (item['username']?.toString() ?? ''),
                'content': item['content']?.toString() ?? '',
                'attachments': atts,
                'time': item['time']?.toString() ?? '',
                'dateKey': dKey.isNotEmpty ? dKey : _dateKeyFromDt(DateTime.now()),
                'isMine': isMine,
                'isRead': item['is_read'] == true || item['is_read'] == 1,
                'senderId': isMine ? '' : uid,
                'senderAvatar': av,
              });
              added = true;
            }
          }
          if (added && mounted) {
            setState(() {});
            _saveChatCache();
            scrollToBottom();
            ApiClient.get(
              '$baseUrl/pages/api/mark_read.php?conversation_id=${widget.conversationId}',
              widget.sessionCookie,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
  }

  void _addChatFiles(Iterable<String> paths) {
    final added = <File>[];
    for (final p in paths) {
      if (attachedFiles.length + added.length >= 5) break;
      if (p.isNotEmpty) added.add(File(p));
    }
    if (added.isNotEmpty && mounted) {
      setState(() => attachedFiles.addAll(added));
    }
  }

  Future<void> _showAttachmentMenu() async {
    if (attachedFiles.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.tr(
              'Максимум 5 вложений в одном сообщении',
              'Maximum 5 attachments per message',
            ),
          ),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                AppLocale.tr('Прикрепить в чат', 'Attach to chat'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(AppLocale.tr('Фото из галереи', 'Photo from gallery')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked = await ImagePicker().pickMultiImage();
                _addChatFiles(picked.map((x) => x.path));
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: Text(AppLocale.tr('Видео из галереи', 'Video from gallery')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickVideo(source: ImageSource.gallery);
                if (picked != null) _addChatFiles([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(AppLocale.tr('Снять фото', 'Take photo')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickImage(source: ImageSource.camera);
                if (picked != null) _addChatFiles([picked.path]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(AppLocale.tr('Снять видео', 'Record video')),
              onTap: () async {
                Navigator.pop(ctx);
                final picked =
                    await ImagePicker().pickVideo(source: ImageSource.camera);
                if (picked != null) _addChatFiles([picked.path]);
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
                  _addChatFiles(res.paths.whereType<String>());
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> sendMessage() async {
    final text = msgController.text.trim();
    if ((text.isEmpty && attachedFiles.isEmpty) || isSending) return;

    final filesToSend = List<File>.from(attachedFiles);
   _sendTypingStop();
    msgController.clear();
    _draftSaveTimer?.cancel();
    ChatDrafts.saveDraft(widget.conversationId, '');
    setState(() {
      attachedFiles.clear();
      isSending = true;
    });

    try {
      final res = await ApiClient.multipartPost(
        '$baseUrl/pages/messages/send_message.php',
        widget.sessionCookie,
        expectJson: true,
        fields: {
          'conversation_id': '${widget.conversationId}',
          if (text.isNotEmpty) 'content': text,
          '_csrf': csrfToken,
        },
        files: filesToSend.map((f) => MapEntry('attachments[]', f.path)).toList(),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == 'success' && data['message'] != null) {
          final msg = data['message'];
          final atts = _parseJsonAttachments(msg['attachments']);
          final dKey = _dateKeyFromRaw(msg['created_at'] ?? msg['date']);
          setState(() {
            messages.add({
              'id': int.tryParse(msg['id']?.toString() ?? '0') ?? 0,
              'sender': '',
              'content': msg['content']?.toString() ?? text,
              'attachments': atts,
              'time': msg['time']?.toString() ?? '',
              'dateKey': dKey.isNotEmpty ? dKey : _dateKeyFromDt(DateTime.now()),
              'isMine': true,
              'isRead': false,
              'senderId': '',
              'senderAvatar': '',
            });
          });
          _saveChatCache();
          scrollToBottom();
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message']?.toString() ?? AppLocale.tr('Ошибка отправки', 'Send error')),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isSending = false);
  }

  Future<void> _startVoiceRecording() async {
    if (isSending || isRecordingVoice) return;
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocale.tr('Нет доступа к микрофону', 'No microphone access'))),
          );
        }
        return;
      }

      if (playingVoiceUrl != null) {
        await voicePlayer.pause();
        playingVoiceUrl = null;
      }

      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: outPath,
      );

      _recordTimer?.cancel();
      if (!mounted) return;
      setState(() {
        isRecordingVoice = true;
        recordSeconds = 0;
      });

      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => recordSeconds++);
        if (recordSeconds >= 300) {
          _stopAndSendVoice();
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Не удалось начать запись: $e', 'Could not start recording: $e'))),
        );
      }
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    try {
      final path = await _audioRecorder.stop();
      if (path != null && path.isNotEmpty) {
        final f = File(path);
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        isRecordingVoice = false;
        recordSeconds = 0;
      });
    }
  }

  Future<void> _stopAndSendVoice() async {
    if (!isRecordingVoice) return;
    _recordTimer?.cancel();
    _recordTimer = null;

    File? voiceFile;
    try {
      final path = await _audioRecorder.stop();
      if (mounted) {
        setState(() {
          isRecordingVoice = false;
          recordSeconds = 0;
        });
      }
      if (path == null || path.isEmpty) return;
      voiceFile = File(path);
      if (!await voiceFile.exists()) return;

      if (mounted) setState(() => isSending = true);
      final res = await ApiClient.multipartPost(
        '$baseUrl/pages/messages/send_message.php',
        widget.sessionCookie,
        expectJson: true,
        fields: {
          'conversation_id': '${widget.conversationId}',
          'recording_type': 'voice',
          '_csrf': csrfToken,
        },
        files: [MapEntry('attachments[]', voiceFile.path)],
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == 'success' && data['message'] != null && mounted) {
          final msg = data['message'];
          final atts = _parseJsonAttachments(msg['attachments']);
          final dKey = _dateKeyFromRaw(msg['created_at'] ?? msg['date']);
          setState(() {
            messages.add({
              'id': int.tryParse(msg['id']?.toString() ?? '0') ?? 0,
              'sender': '',
              'content': msg['content']?.toString() ?? '',
              'attachments': atts,
              'time': msg['time']?.toString() ?? '',
              'dateKey': dKey.isNotEmpty ? dKey : _dateKeyFromDt(DateTime.now()),
              'isMine': true,
              'isRead': false,
              'senderId': '',
              'senderAvatar': '',
            });
          });
          scrollToBottom();
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['message']?.toString() ??
                    AppLocale.tr('Ошибка отправки голосового', 'Voice message send error'),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка записи: $e', 'Recording error: $e'))),
        );
      }
    } finally {
      try {
        if (voiceFile != null && await voiceFile.exists()) {
          await voiceFile.delete();
        }
      } catch (_) {}
      if (mounted) setState(() => isSending = false);
    }
  }

Future<void> _openVideoCirclePicker() async {
    if (isSending || isRecordingVoice) return;
    final lens = await showModalBottomSheet<CameraLensDirection>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_front),
              title: Text(AppLocale.tr('Фронтальная камера', 'Front camera')),
              onTap: () => Navigator.pop(ctx, CameraLensDirection.front),
            ),
            ListTile(
              leading: const Icon(Icons.camera_rear),
              title: Text(AppLocale.tr('Основная камера', 'Back camera')),
              onTap: () => Navigator.pop(ctx, CameraLensDirection.back),
            ),
          ],
        ),
      ),
    );
    if (lens == null || !mounted) return;

    final file = await showDialog<File?>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _VideoCircleRecorderDialog(preferredLens: lens),
    );
    if (file != null && mounted) {
      await _sendVideoCircleFile(file);
    }
  }

  Future<void> _sendVideoCircleFile(File videoFile) async {
    if (mounted) setState(() => isSending = true);
    try {
      final res = await ApiClient.multipartPost(
        '$baseUrl/pages/messages/send_message.php',
        widget.sessionCookie,
        expectJson: true,
        fields: {
          'conversation_id': '${widget.conversationId}',
          'recording_type': 'video_circle',
          '_csrf': csrfToken,
        },
        files: [MapEntry('attachments[]', videoFile.path)],
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == 'success' && data['message'] != null && mounted) {
          final msg = data['message'];
          final atts = _parseJsonAttachments(msg['attachments']);
          final dKey = _dateKeyFromRaw(msg['created_at'] ?? msg['date']);
          setState(() {
            messages.add({
              'id': int.tryParse(msg['id']?.toString() ?? '0') ?? 0,
              'sender': '',
              'content': msg['content']?.toString() ?? '',
              'attachments': atts,
              'time': msg['time']?.toString() ?? '',
              'dateKey': dKey.isNotEmpty ? dKey : _dateKeyFromDt(DateTime.now()),
              'isMine': true,
              'isRead': false,
              'senderId': '',
              'senderAvatar': '',
            });
          });
          scrollToBottom();
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['message']?.toString() ??
                    AppLocale.tr('Ошибка отправки кружка', 'Video note send error'),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocale.tr('Ошибка отправки кружка: $e', 'Video note error: $e')),
          ),
        );
      }
    } finally {
      try {
        if (await videoFile.exists()) await videoFile.delete();
      } catch (_) {}
      if (mounted) setState(() => isSending = false);
    }
  }

  Future<void> _toggleVoice(String url) async {
    try {
      if (playingVoiceUrl == url) {
        await voicePlayer.pause();
        if (mounted) setState(() => playingVoiceUrl = null);
      } else {
        await voicePlayer.stop();
        await voicePlayer.play(UrlSource(Uri.encodeFull(url)));
        if (mounted) setState(() => playingVoiceUrl = url);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Не удалось воспроизвести: $e', 'Playback error: $e'))),
        );
      }
    }
  }

  Future<void> _downloadAndOpenFile(String url, String rawName) async {
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocale.tr('Скачивание файла', 'Downloading file')),
            duration: const Duration(seconds: 1),
          ),
        );
      }
      final res = await ApiClient.get(url, widget.sessionCookie);
      if (res.statusCode == 200) {
        final urlName = url.split('/').last.split('?').first;
        final safeName = urlName.isNotEmpty
            ? urlName
            : (rawName.isNotEmpty
                ? rawName.replaceAll(RegExp(r'[^\w.\-]'), '_')
                : 'file_${DateTime.now().millisecondsSinceEpoch}');
        final saved = await ApiClient.saveDownloadedFile(safeName, res.bodyBytes);
        await OpenFilex.open(saved.path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка файла: $e', 'File error: $e'))),
        );
      }
    }
  }

  Future<void> _leaveGroupChat() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Покинуть чат', 'Leave chat')),
        content: Text(AppLocale.tr('Вы уверены, что хотите выйти из этого группового чата?', 'Are you sure you want to leave this group chat?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocale.tr('Отмена', 'Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocale.tr('Выйти', 'Leave'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final res = await ApiClient.post(
      '$baseUrl/pages/messages/leave_conversation.php',
      widget.sessionCookie,
      expectJson: true,
      body: {
        'conversation_id': '${widget.conversationId}',
        '_csrf': csrfToken,
      },
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data['status'] == 'success' && mounted) {
        Navigator.pop(context);
      }
    }
  }

  Future<void> _rejoinGroupChat() async {
    final res = await ApiClient.post(
      '$baseUrl/pages/messages/rejoin_conversation.php',
      widget.sessionCookie,
      expectJson: true,
      body: {'conversation_id': '${widget.conversationId}'},
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data['status'] == 'success') {
        setState(() => isLoading = true);
        await loadChatHtml();
      }
    }
  }

  void _openUserProfile(String uid, String userName) {
    if (uid.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: EmojiText(userName, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: ProfileTab(
            sessionCookie: widget.sessionCookie,
            userId: uid,
          ),
        ),
      ),
    );
  }

  void _openImageViewer(String url) {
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

  void _openChatMediaGallery(String targetUrl) {
    final items = <MediaGalleryItem>[];
    int initialIdx = -1;
    for (final m in messages) {
      final atts = (m['attachments'] as List?) ?? [];
      for (final a in atts) {
        final type = a['type']?.toString() ?? '';
        final u = a['url']?.toString() ?? '';
        if (u.isEmpty) continue;
        if (type == 'image' || type == 'video') {
          if (initialIdx == -1 && u == targetUrl) {
            initialIdx = items.length;
          }
          items.add(MediaGalleryItem(url: u, isVideo: type == 'video'));
        }
      }
    }
    if (items.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MediaGalleryViewerScreen(
          items: items,
          initialIndex: initialIdx < 0 ? 0 : initialIdx,
          sessionCookie: widget.sessionCookie,
        ),
      ),
    );
  }

  void _showParticipantsSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                AppLocale.tr('Участники (${participants.length})', 'Members (${participants.length})'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: participants.length,
                itemBuilder: (c, i) {
                  final p = participants[i];
                  final av = p['avatar'] ?? '';
                  return ListTile(
                    leading: GestureDetector(
                      onTap: () => _openImageViewer(userAvatarUrl(av)),
                      child: UserAvatar(
                        rawUrl: av,
                        sessionCookie: widget.sessionCookie,
                        radius: 20,
                      ),
                    ),
                    title: EmojiText(p['name'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: (p['id'] ?? '').isNotEmpty
                        ? () {
                            Navigator.pop(ctx);
                            _openUserProfile(p['id']!, p['name'] ?? '');
                          }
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

  void scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (scrollController.hasClients) {
        scrollController.jumpTo(scrollController.position.maxScrollExtent);
      }
    });
  }

  Widget _buildAttachment(Map<String, String> att, bool isMine, Color accent,
      Color mineTextColor, double radius) {
    final type = att['type'] ?? 'file';
    final url = att['url'] ?? '';
    final name = att['name'] ?? AppLocale.tr('Файл', 'File');

    if (type == 'image') {
      return GestureDetector(
        onTap: () => _openChatMediaGallery(url),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: CachedNetImage(
              url: url,
              sessionCookie: widget.sessionCookie,
            ),
          ),
        ),
      );
    }

    if (type == 'video_circle') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: _VideoCirclePlayer(
          videoUrl: url,
          sessionCookie: widget.sessionCookie,
        ),
      );
    }

    if (type == 'video') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: PostVideoPlayer(
          videoUrl: url,
          sessionCookie: widget.sessionCookie,
          onOpenFullScreen: () => _openChatMediaGallery(url),
        ),
      );
    }

    if (type == 'voice' || type == 'audio') {
      final isPlaying = playingVoiceUrl == url;
      return InkWell(
        onTap: () => _toggleVoice(url),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isMine ? mineTextColor.withValues(alpha: 0.14) : Colors.black12,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                color: isMine ? mineTextColor : accent,
                size: 28,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  type == 'voice' ? AppLocale.tr('Голосовое сообщение', 'Voice message') : name,
                  style: TextStyle(
                    color: isMine ? mineTextColor : null,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => _downloadAndOpenFile(url, name),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isMine ? mineTextColor.withValues(alpha: 0.14) : Colors.black12,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.insert_drive_file,
                size: 20, color: isMine ? mineTextColor : accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                name,
                style: TextStyle(
                  color: isMine ? mineTextColor : null,
                  decoration: TextDecoration.underline,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSendDraft =
        msgController.text.trim().isNotEmpty || attachedFiles.isNotEmpty;
    final typingText = _typingText();

    return AnimatedBuilder(
      animation: Listenable.merge([
        AppLocale.langNotifier,
        AppLocale.brailleNotifier,
        AppEmojiConfig.setNotifier,
      ]),
      builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  hintText: AppLocale.tr('Поиск по сообщениям', 'Search messages'),
                  border: InputBorder.none,
                ),
                onChanged: _updateSearch,
              )
            : GestureDetector(
                onTap: otherUserId != null
                    ? () => _openUserProfile(otherUserId!, widget.title)
                    : null,
                child: Row(
                  children: [
                    if (chatType == 'private') ...[
                      if (_headerResolved)
                        GestureDetector(
                          onTap: () => _openImageViewer(userAvatarUrl(otherAvatarUrl)),
                          child: UserAvatar(
                            rawUrl: otherAvatarUrl,
                            sessionCookie: widget.sessionCookie,
                            radius: 16,
                          ),
                        )
                      else
                        const SizedBox(width: 32, height: 32),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          EmojiText(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (typingText.isNotEmpty)
                            Text(
                              typingText,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.lightBlueAccent,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    if (otherUserId != null) const Icon(Icons.chevron_right, size: 20),
                  ],
                ),
              ),
        actions: _isSearching
            ? [
                if (_searchQuery.trim().isNotEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        _searchMatches.isEmpty
                            ? '0/0'
                            : '${_currentMatchPos + 1}/${_searchMatches.length}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_up),
                  tooltip: AppLocale.tr('Предыдущее', 'Previous'),
                  onPressed: _searchMatches.isEmpty ? null : () => _stepSearch(1),
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down),
                  tooltip: AppLocale.tr('Следующее', 'Next'),
                  onPressed: _searchMatches.isEmpty ? null : () => _stepSearch(-1),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: AppLocale.tr('Закрыть поиск', 'Close search'),
                  onPressed: () {
                    setState(() {
                      _isSearching = false;
                      _searchQuery = '';
                      _searchCtrl.clear();
                      _searchMatches.clear();
                    });
                  },
                ),
              ]
            : [
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: AppLocale.tr('Поиск в чате', 'Search in chat'),
                  onPressed: () => setState(() => _isSearching = true),
                ),
                if (chatType == 'group' && participants.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.group),
                    tooltip: AppLocale.tr('Участники', 'Participants'),
                    onPressed: _showParticipantsSheet,
                  ),
                if (chatType == 'group' && !hasLeftChat)
                  IconButton(
                    icon: const Icon(Icons.exit_to_app),
                    tooltip: AppLocale.tr('Покинуть чат', 'Leave chat'),
                    onPressed: _leaveGroupChat,
                  ),
              ],
      ),
      body: AnimatedBuilder(
        animation: AppSettingsController.instance,
        builder: (context, _) {
          final settings = AppSettingsController.instance;
          final accent = settings.effectiveAccentColor(context);
          final radius = settings.cornerRadius;
          final mineTextColor =
              ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
                  ? Colors.white
                  : Colors.black87;
          final hasCustomWallpaper = settings.chatBgMode == 'image' &&
              settings.chatBgImagePath.isNotEmpty &&
              File(settings.chatBgImagePath).existsSync();

          return Container(
            decoration: BoxDecoration(
              color: settings.chatBgMode == 'color'
                  ? Color(settings.chatBgColorValue)
                  : null,
              image: hasCustomWallpaper
                  ? DecorationImage(
                      image: FileImage(File(settings.chatBgImagePath)),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            child: Container(
              color: hasCustomWallpaper
                  ? Colors.black.withValues(alpha: settings.chatBgDim)
                  : Colors.transparent,
              child: Column(
                children: [
                  Expanded(
                    child: isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : Stack(
                            children: [
                              ListView.builder(
                                controller: scrollController,
                            padding: const EdgeInsets.all(12),
                            itemCount: messages.length,
                            itemBuilder: (context, index) {
                              final m = messages[index];
                              final dateKey = m['dateKey']?.toString() ?? '';
                              final prevKey = index > 0
                                  ? (messages[index - 1]['dateKey']?.toString() ?? '')
                                  : '';
                              final showDateBadge =
                                  dateKey.isNotEmpty && dateKey != prevKey;

                              final isMine = m['isMine'] == true;
                              final isRead = m['isRead'] == true;
                              final atts = (m['attachments'] as List?) ?? [];
                              final senderName = m['sender']?.toString() ?? '';
                              final senderId = m['senderId']?.toString() ?? '';
                              final senderAvatar = m['senderAvatar']?.toString() ?? '';

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (showDateBadge)
                                    Center(
                                      child: Container(
                                        margin: const EdgeInsets.symmetric(vertical: 8),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.45),
                                          borderRadius: BorderRadius.circular(radius),
                                        ),
                                        child: Text(
                                          _formatDateBadge(dateKey),
                                          style: const TextStyle(
                                              fontSize: 12, color: Colors.white),
                                        ),
                                      ),
                                    ),
                                  Align(
                                    alignment: isMine
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    child: GestureDetector(
                                      onLongPress: () {
                                        final txt = (m['content'] as String).trim();
                                        if (txt.isEmpty) return;
                                        Clipboard.setData(ClipboardData(text: txt));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(AppLocale.tr('Текст скопирован', 'Text copied')),
                                            duration: const Duration(seconds: 2),
                                          ),
                                        );
                                      },
                                      child: Container(
                                      key: _searchMatches.contains(index)
                                          ? _msgKeys.putIfAbsent(index, () => GlobalKey())
                                          : null,
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      constraints: BoxConstraints(
                                        maxWidth:
                                            MediaQuery.of(context).size.width * 0.78,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isMine
                                            ? accent
                                            : Theme.of(context).cardColor,
                                        borderRadius: BorderRadius.circular(radius),
                                        border: (_isSearching &&
                                                _searchMatches.isNotEmpty &&
                                                _searchMatches[_currentMatchPos] == index)
                                            ? Border.all(color: Colors.amberAccent, width: 2)
                                            : null,
                                      ),
                                      child: Column(
                                        crossAxisAlignment: isMine
                                            ? CrossAxisAlignment.end
                                            : CrossAxisAlignment.start,
                                        children: [
                                          if (!isMine && senderName.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 4),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  GestureDetector(
                                                    onTap: () => _openImageViewer(
                                                        userAvatarUrl(senderAvatar)),
                                                    child: UserAvatar(
                                                      rawUrl: senderAvatar,
                                                      sessionCookie:
                                                          widget.sessionCookie,
                                                      radius: 10,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: GestureDetector(
                                                      onTap: senderId.isNotEmpty
                                                          ? () => _openUserProfile(
                                                              senderId, senderName)
                                                          : null,
                                                      child: EmojiText(
                                                        senderName,
                                                        maxLines: 1,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.bold,
                                                          color: accent,
                                                        ),
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          for (final att in atts)
                                            _buildAttachment(
                                              Map<String, String>.from(att),
                                              isMine,
                                              accent,
                                              mineTextColor,
                                              radius,
                                            ),
                                          if ((m['content'] as String).isNotEmpty)
                                            _buildMessageText(
                                              m['content'].toString(),
                                              isMine,
                                              mineTextColor,
                                            ),
                                          const SizedBox(height: 2),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                m['time'],
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: isMine
                                                      ? mineTextColor.withValues(
                                                          alpha: 0.72)
                                                      : Colors.grey,
                                                ),
                                              ),
                                              if (isMine) ...[
                                                const SizedBox(width: 4),
                                                Text(
                                                  isRead ? '✓✓' : '✓',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: isRead
                                                        ? Colors.lightBlueAccent
                                                        : mineTextColor.withValues(
                                                            alpha: 0.72),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  ),
                                ],
                              );
                            },
                          ),
                            if (_showScrollDownBtn)
                              Positioned(
                                right: 14,
                                bottom: 12,
                                child: FloatingActionButton.small(
                                  heroTag: 'chat_scroll_down',
                                  onPressed: _scrollToBottomSmooth,
                                  child: const Icon(Icons.keyboard_arrow_down),
                                ),
                              ),
                          ],
                        ),
                  ),
                  if (hasLeftChat)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      color: Theme.of(context).cardColor,
                      child: Column(
                        children: [
                          Text(
                            AppLocale.tr('Вы покинули этот чат', 'You left this chat'),
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 6),
                          ElevatedButton(
                            onPressed: _rejoinGroupChat,
                            child: Text(AppLocale.tr('Вернуться в чат', 'Rejoin chat')),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(8),
                      color: Theme.of(context).cardColor,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (attachedFiles.isNotEmpty && !isRecordingVoice)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: MediaAttachmentPreviewStrip(
                                files: attachedFiles,
                                onRemove: (i) => setState(() => attachedFiles.removeAt(i)),
                                onClearAll: () => setState(() => attachedFiles.clear()),
                              ),
                            ),
                          if (isRecordingVoice)
                            Row(
                              children: [
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8),
                                  child: Icon(Icons.mic, color: Colors.red),
                                ),
                                Expanded(
                                  child: Text(
                                    AppLocale.tr(
                                      'Запись голосового: ${_formatRecordTime(recordSeconds)}',
                                      'Recording voice: ${_formatRecordTime(recordSeconds)}',
                                    ),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close,
                                      color: Colors.red),
                                  tooltip: AppLocale.tr('Отменить запись', 'Cancel recording'),
                                  onPressed: _cancelVoiceRecording,
                                ),
                                IconButton(
                                  icon: Icon(Icons.send, color: accent),
                                  tooltip: AppLocale.tr('Отправить голосовое', 'Send voice'),
                                  onPressed: _stopAndSendVoice,
                                ),
                              ],
                            )
                          else
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.attach_file),
                                  onPressed: attachedFiles.length < 5 ? _showAttachmentMenu : null,
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: msgController,
                                    maxLines: 4,
                                    minLines: 1,
                                    onChanged: _onInputChanged,
                                    decoration: InputDecoration(
                                      hintText: AppLocale.tr('Напишите сообщение', 'Write a message'),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (isSending)
                                  const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    ),
                                  )
                                else if (canSendDraft)
                                  IconButton(
                                    icon: const Icon(Icons.send),
                                    onPressed: sendMessage,
                                  )
                                else ...[
                                  IconButton(
                                    icon: const Icon(Icons.adjust),
                                    tooltip: AppLocale.tr('Видеокружок', 'Video note'),
                                    onPressed: _openVideoCirclePicker,
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.mic),
                                    tooltip: AppLocale.tr('Голосовое сообщение', 'Voice message'),
                                    onPressed: _startVoiceRecording,
                                  ),
                                ],
                              ],
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
    );
  }
}

class _VideoCirclePlayer extends StatefulWidget {
  final String videoUrl;
  final String sessionCookie;

  const _VideoCirclePlayer({
    required this.videoUrl,
    required this.sessionCookie,
  });

  @override
  State<_VideoCirclePlayer> createState() => _VideoCirclePlayerState();
}

class _VideoCirclePlayerState extends State<_VideoCirclePlayer> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.videoUrl),
      httpHeaders: {'Cookie': ApiClient.withTimezoneCookie(widget.sessionCookie)},
    )
      ..setLooping(true)
      ..initialize().then((_) {
        if (mounted) setState(() => _initialized = true);
      }).catchError((_) {
        if (mounted) setState(() => _hasError = true);
      });
    _controller.addListener(_onTick);
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        width: 180,
        height: 180,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black26,
        ),
        child: const Center(
          child: Icon(Icons.error_outline, color: Colors.white70, size: 32),
        ),
      );
    }

    if (!_initialized) {
      return Container(
        width: 180,
        height: 180,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black26,
        ),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    final size = _controller.value.size;
    final durMs = _controller.value.duration.inMilliseconds;
    final posMs = _controller.value.position.inMilliseconds;
    final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

    return GestureDetector(
      onTap: () {
        setState(() {
          _controller.value.isPlaying ? _controller.pause() : _controller.play();
        });
      },
      child: SizedBox(
        width: 180,
        height: 180,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipOval(
              child: SizedBox(
                width: 176,
                height: 176,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: size.width > 0 ? size.width : 176,
                    height: size.height > 0 ? size.height : 176,
                    child: VideoPlayer(_controller),
                  ),
                ),
              ),
            ),
            if (_controller.value.isPlaying)
              IgnorePointer(
                child: SizedBox(
                  width: 180,
                  height: 180,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 3,
                    color: Colors.white.withValues(alpha: 0.85),
                    backgroundColor: Colors.white12,
                  ),
                ),
              ),
            if (!_controller.value.isPlaying)
              const CircleAvatar(
                radius: 26,
                backgroundColor: Colors.black54,
                child: Icon(Icons.play_arrow, color: Colors.white, size: 32),
              ),
          ],
        ),
      ),
    );
  }
}

class _VideoCircleRecorderDialog extends StatefulWidget {
  final CameraLensDirection preferredLens;
  const _VideoCircleRecorderDialog({required this.preferredLens});

  @override
  State<_VideoCircleRecorderDialog> createState() =>
      _VideoCircleRecorderDialogState();
}

class _VideoCircleRecorderDialogState extends State<_VideoCircleRecorderDialog> {
  CameraController? _controller;
  Timer? _timer;
  int _seconds = 0;
  bool _isReady = false;
  bool _isStopping = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initAndStart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initAndStart() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _error = AppLocale.tr('Камера не найдена', 'Camera not found'));
        return;
      }
      final selected = cameras.firstWhere(
        (c) => c.lensDirection == widget.preferredLens,
        orElse: () => cameras.first,
      );

      final ctrl = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: true,
      );
      _controller = ctrl;
      await ctrl.initialize();
      await ctrl.startVideoRecording();

      if (!mounted) return;
      setState(() => _isReady = true);

      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
        if (_seconds >= 60) {
          _stopAndSend();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppLocale.tr('Нет доступа к камере: $e', 'No camera access: $e'));
    }
  }

  Future<void> _stopAndSend() async {
    if (_isStopping || _controller == null || !_controller!.value.isRecordingVideo) {
      return;
    }
    _timer?.cancel();
    setState(() => _isStopping = true);
    try {
      final xfile = await _controller!.stopVideoRecording();
      final tempDir = await getTemporaryDirectory();
      final mp4Path =
          '${tempDir.path}/circle_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final copied = await File(xfile.path).copy(mp4Path);
      try {
        await File(xfile.path).delete();
      } catch (_) {}
      if (mounted) Navigator.pop(context, copied);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isStopping = false;
          _error = AppLocale.tr('Ошибка сохранения: $e', 'Save error: $e');
        });
      }
    }
  }

  Future<void> _cancel() async {
    _timer?.cancel();
    try {
      if (_controller != null && _controller!.value.isRecordingVideo) {
        final xfile = await _controller!.stopVideoRecording();
        final f = File(xfile.path);
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
    if (mounted) Navigator.pop(context, null);
  }

  String _fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.88),
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent),
                    textAlign: TextAlign.center,
                  ),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, null),
                  child: Text(AppLocale.tr('Закрыть', 'Close')),
                ),
              ] else if (!_isReady || _controller == null) ...[
                const SizedBox(
                  width: 240,
                  height: 240,
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _cancel,
                  child: Text(AppLocale.tr('Отмена', 'Cancel'), style: const TextStyle(color: Colors.white70)),
                ),
              ] else ...[
                SizedBox(
                  width: 248,
                  height: 248,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 248,
                        height: 248,
                        child: CircularProgressIndicator(
                          value: (_seconds / 60).clamp(0.0, 1.0),
                          strokeWidth: 4,
                          color: Colors.redAccent,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                      ClipOval(
                        child: SizedBox(
                          width: 236,
                          height: 236,
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: 236,
                              height: 236 * _controller!.value.aspectRatio,
                              child: CameraPreview(_controller!),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _isStopping ? AppLocale.tr('Отправка', 'Sending') : '${_fmt(_seconds)} / 1:00',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.grey.shade800,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _isStopping ? null : _cancel,
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    const SizedBox(width: 24),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        minimumSize: const Size(64, 64),
                      ),
                      onPressed: _isStopping ? null : _stopAndSend,
                      icon: _isStopping
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.stop, color: Colors.white, size: 30),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}