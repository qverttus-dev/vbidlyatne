import 'dart:convert';
import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;
import 'app_config.dart';

class GlobalAudioService extends ChangeNotifier {
  static final GlobalAudioService instance = GlobalAudioService();
  final AudioPlayer player = AudioPlayer();

  List<Map<String, String>> playlist = [];
  int currentIndex = -1;
  bool isPlaying = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool repeatOne = false;

void toggleRepeat() {
  repeatOne = !repeatOne;
  notifyListeners();
}

  _VbAudioHandler? _handler;
  bool _initialized = false;

  GlobalAudioService() {
    player.onPositionChanged.listen((d) {
      position = d;
      notifyListeners();
    });
    player.onDurationChanged.listen((d) {
      duration = d;
      _syncHandlerMediaItem();
      _syncHandlerState();
      notifyListeners();
    });
    player.onPlayerStateChanged.listen((state) {
      isPlaying = state == PlayerState.playing;
      _syncHandlerState();
      notifyListeners();
    });
    player.onPlayerComplete.listen((_) async {
  if (repeatOne && currentUrl.isNotEmpty) {
    position = Duration.zero;
    await player.play(UrlSource(currentUrl));
    isPlaying = true;
    _syncHandlerState();
    notifyListeners();
  } else if (playlist.isNotEmpty) {
    await next();
  } else {
    isPlaying = false;
    position = Duration.zero;
    _syncHandlerState();
    notifyListeners();
  }
});
  }

  Future<void> init() async {
    if (_initialized && _handler != null) return;
    try {
      _handler = await AudioService.init(
        builder: () => _VbAudioHandler(this),
        config: AudioServiceConfig(
          androidNotificationChannelId: 'dev.qverttus.vbidlyatne.audio.v2',
          androidNotificationChannelName: AppLocale.tr('Аудиоплеер ВБыдлятне', 'VBidlyatne Audio Player'),
          androidNotificationIcon: 'drawable/ic_audio_note',
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: false,
        ),
      );
      _initialized = true;
    } catch (e) {
      _initialized = false;
      debugPrint('AudioService init error: $e');
    }
  }

  String get currentTitle =>
      (currentIndex >= 0 && currentIndex < playlist.length)
          ? (playlist[currentIndex]['title'] ?? '')
          : '';

  String get currentUrl =>
      (currentIndex >= 0 && currentIndex < playlist.length)
          ? (playlist[currentIndex]['url'] ?? '')
          : '';

  void _syncHandlerMediaItem() {
    if (_handler == null || currentIndex < 0) return;
    _handler!.mediaItem.add(
      MediaItem(
        id: currentUrl.isNotEmpty ? currentUrl : 'track_$currentIndex',
        album: AppLocale.tr('ВБыдлятне', 'VBidlyatne'),
        artist: AppLocale.tr('ВБыдлятне', 'VBidlyatne'),
        title: currentTitle.isNotEmpty
            ? currentTitle
            : AppLocale.tr('Аудиозапись', 'Audio track'),
        duration: duration > Duration.zero ? duration : null,
      ),
    );
  }

  void _syncHandlerState() {
    if (_handler == null) return;
    if (currentIndex < 0) {
      _handler!.playbackState.add(
        PlaybackState(
          controls: const [],
          processingState: AudioProcessingState.idle,
          playing: false,
        ),
      );
      return;
    }

    _handler!.playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: AudioProcessingState.ready,
        playing: isPlaying,
        speed: isPlaying ? 1.0 : 0.0,
        updatePosition: position,
      ),
    );
  }

  Future<void> playAt(int index, List<Map<String, String>> tracks) async {
    if (index < 0 || index >= tracks.length) return;
    if (_handler == null) await init();
    final targetUrl = tracks[index]['url'] ?? '';
    if (currentUrl == targetUrl && targetUrl.isNotEmpty) {
      playlist = tracks;
      currentIndex = index;
      if (isPlaying) {
        await pause();
      } else if (player.state == PlayerState.paused) {
        await resume();
      } else {
        await player.play(UrlSource(targetUrl));
        isPlaying = true;
        _syncHandlerMediaItem();
        _syncHandlerState();
        notifyListeners();
      }
      return;
    }

    playlist = tracks;
    await player.stop();
    currentIndex = index;
    position = Duration.zero;
    duration = Duration.zero;
    _syncHandlerMediaItem();
    await player.play(UrlSource(targetUrl));
    isPlaying = true;
    _syncHandlerState();
    notifyListeners();
  }

  Future<void> pause() async {
    await player.pause();
    isPlaying = false;
    _syncHandlerState();
    notifyListeners();
  }

  Future<void> resume() async {
    await player.resume();
    isPlaying = true;
    _syncHandlerState();
    notifyListeners();
  }

  Future<void> seek(Duration pos) async {
    final clamped = pos < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && pos > duration ? duration : pos);
    position = clamped;
    await player.seek(clamped);
    _syncHandlerState();
    notifyListeners();
  }

  Future<void> next() async {
    if (playlist.isEmpty) return;
    await playAt((currentIndex + 1) % playlist.length, playlist);
  }

  Future<void> previous() async {
    if (playlist.isEmpty) return;
    if (position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    final prevIdx = (currentIndex - 1 + playlist.length) % playlist.length;
    await playAt(prevIdx, playlist);
  }

  Future<void> stop() async {
    await player.stop();
    currentIndex = -1;
    isPlaying = false;
    position = Duration.zero;
    duration = Duration.zero;
    _syncHandlerState();
    notifyListeners();
  }
}

class _VbAudioHandler extends BaseAudioHandler with SeekHandler {
  final GlobalAudioService _service;
  _VbAudioHandler(this._service);

  @override
  Future<void> play() => _service.resume();

  @override
  Future<void> pause() => _service.pause();

  @override
  Future<void> stop() => _service.stop();

  @override
  Future<void> seek(Duration position) => _service.seek(position);

  @override
  Future<void> skipToNext() => _service.next();

  @override
  Future<void> skipToPrevious() => _service.previous();
}

class AudioTab extends StatefulWidget {
  final String sessionCookie;
  final String? userId;
  final String? playlistId;
  final String? playlistTitle;
  final List<Map<String, String>>? initialPlaylistTracks;

  const AudioTab({
    super.key,
    required this.sessionCookie,
    this.userId,
    this.playlistId,
    this.playlistTitle,
    this.initialPlaylistTracks,
  });

  @override
  State<AudioTab> createState() => AudioTabState();
}

class AudioTabState extends State<AudioTab> {
  final List<Map<String, String>> tracks = [];
  final List<Map<String, dynamic>> playlists = [];
  bool isLoading = true;
  bool isUploading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialPlaylistTracks != null) {
      tracks.addAll(widget.initialPlaylistTracks!);
      isLoading = false;
    } else {
      loadAudio();
    }
  }

  Future<void> loadAudio() async {
    final cacheKey = 'audio_${widget.userId ?? 'me'}';
    if (widget.playlistTitle == null && tracks.isEmpty && playlists.isEmpty) {
      final cached = await OfflineCache.read(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        try {
          final data = jsonDecode(cached);
          if (data is Map && mounted) {
            final tList = ((data['tracks'] as List?) ?? [])
                .whereType<Map>()
                .map((e) => Map<String, String>.from(
                      e.map((k, v) => MapEntry(k.toString(), v.toString())),
                    ))
                .toList();
            final pList = ((data['playlists'] as List?) ?? [])
                .whereType<Map>()
                .map((pl) {
                  final plTracks = ((pl['tracks'] as List?) ?? [])
                      .whereType<Map>()
                      .map((e) => Map<String, String>.from(
                            e.map((k, v) => MapEntry(k.toString(), v.toString())),
                          ))
                      .toList();
                  return <String, dynamic>{
                    'id': pl['id']?.toString() ?? '',
                    'name': pl['name']?.toString() ?? '',
                    'tracks': plTracks,
                  };
                })
                .toList();
            setState(() {
              tracks.addAll(tList);
              playlists.addAll(pList);
              isLoading = false;
            });
          }
        } catch (_) {}
      }
    }

    if (tracks.isEmpty && playlists.isEmpty && mounted) {
      setState(() => isLoading = true);
    }

    try {
      final url = widget.userId == null
          ? '$baseUrl/pages/profile/audio.php'
          : '$baseUrl/pages/profile/audio.php?user_id=${widget.userId}';
      final res = await ApiClient.get(url, widget.sessionCookie);

      if (res.statusCode == 200) {
        tracks.clear();
        playlists.clear();
        final doc = html_parser.parse(res.body);

        final optionIdsByName = <String, String>{};
        for (final opt in doc.querySelectorAll('select[name="playlist_id"] option')) {
          final pid = (opt.attributes['value'] ?? '').trim();
          final pname = opt.text.trim();
          if (pid.isNotEmpty && pname.isNotEmpty) {
            optionIdsByName[pname] = pid;
          }
        }

        if (widget.playlistTitle == null) {
          for (final item in doc.querySelectorAll('.audio-list .audio-item')) {
            final audioId = item.attributes['data-audio-id'] ?? '';
            final titleEl = item.querySelector('p');
            final srcEl = item.querySelector('source');
            final src = srcEl?.attributes['src'] ?? '';
            if (titleEl != null && src.isNotEmpty) {
              tracks.add({
                'id': audioId,
                'title': titleEl.text.trim(),
                'url': Uri.encodeFull(fixUrl(src)),
              });
            }
          }
        }

        for (final plEl in doc.querySelectorAll('.playlist-list .playlist-item')) {
          final h3 = plEl.querySelector('h3');
          final plName = h3 == null
              ? ''
              : h3.nodes
                  .whereType<html_dom.Text>()
                  .map((t) => t.text)
                  .join()
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .trim();

          final delHref =
              h3?.querySelector('a[href*="playlist_id="]')?.attributes['href'] ?? '';
          final pidMatch = RegExp(r'playlist_id=(\d+)').firstMatch(delHref);
          final plId = pidMatch?.group(1) ?? (optionIdsByName[plName] ?? '');

          final plTracks = <Map<String, String>>[];
          for (final li in plEl.querySelectorAll('ul li.audio-item')) {
            final audioId = li.attributes['data-audio-id'] ?? '';
            final titleEl = li.querySelector('p');
            final srcEl = li.querySelector('source');
            final src = srcEl?.attributes['src'] ?? '';
            if (titleEl != null && src.isNotEmpty) {
              plTracks.add({
                'id': audioId,
                'title': titleEl.text.trim(),
                'url': Uri.encodeFull(fixUrl(src)),
              });
            }
          }

          if (widget.playlistTitle != null) {
            final sameId = (widget.playlistId ?? '').isNotEmpty && plId == widget.playlistId;
            final sameName = plName == widget.playlistTitle;
            if (sameId || sameName) {
              tracks.addAll(plTracks);
            }
          } else if (plName.isNotEmpty) {
            playlists.add({
              'id': plId,
              'name': plName,
              'tracks': plTracks,
            });
          }
        }

        if (widget.playlistTitle == null) {
          await OfflineCache.write(
            cacheKey,
            jsonEncode({'tracks': tracks, 'playlists': playlists}),
          );
        }
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> uploadAudio() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'ogg', 'flac'],
    );
    if (result == null || result.files.single.path == null) return;

    setState(() => isUploading = true);
    try {
      await ApiClient.multipartPost(
        '$baseUrl/pages/profile/audio.php',
        widget.sessionCookie,
        fields: {},
        files: [MapEntry('audio', result.files.single.path!)],
      );
      await loadAudio();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Аудиозапись загружена', 'Audio uploaded'))),
        );
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => isUploading = false);
  }

  Future<void> createPlaylistDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Создать плейлист', 'Create playlist')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: AppLocale.tr('Название плейлиста', 'Playlist name'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(AppLocale.tr('Создать', 'Create')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;

    await ApiClient.post(
      '$baseUrl/pages/profile/audio.php',
      widget.sessionCookie,
      body: {'playlist_name': name, 'create_playlist': '1'},
    );
    await loadAudio();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Плейлист «$name» создан', 'Playlist "$name" created'))),
      );
    }
  }

  Future<void> addToPlaylistDialog(String audioId) async {
    final selectable = playlists
        .where((pl) => (pl['id']?.toString() ?? '').isNotEmpty)
        .toList();
    if (selectable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.tr('Сначала создайте хотя бы один плейлист', 'Create a playlist first'),
          ),
        ),
      );
      return;
    }

    final selectedId = await showModalBottomSheet<String>(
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
            for (final pl in selectable)
              ListTile(
                leading: const Icon(Icons.playlist_play),
                title: Text(pl['name']?.toString() ?? ''),
                onTap: () => Navigator.pop(ctx, pl['id']?.toString()),
              ),
          ],
        ),
      ),
    );
    if (selectedId == null || selectedId.isEmpty) return;

    await ApiClient.post(
      '$baseUrl/pages/profile/audio.php',
      widget.sessionCookie,
      body: {
        'audio_id': audioId,
        'playlist_id': selectedId,
        'add_to_playlist': '1',
      },
    );
    await loadAudio();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Трек добавлен в плейлист', 'Track added to playlist'))),
      );
    }
  }

  Future<void> copyTrackToMine(String audioId) async {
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

  Future<void> deleteAudio(String audioId) async {
    if (audioId.isEmpty) return;
    await ApiClient.get(
      '$baseUrl/pages/profile/delete_audio.php?audio_id=$audioId&from=all',
      widget.sessionCookie,
    );
    loadAudio();
  }

  Future<void> removeFromPlaylist(String audioId) async {
    final pid = widget.playlistId ?? '';
    if (audioId.isEmpty || pid.isEmpty) return;
    await ApiClient.get(
      '$baseUrl/pages/profile/delete_audio.php?audio_id=$audioId&from=playlist&playlist_id=$pid',
      widget.sessionCookie,
    );
    await loadAudio();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.tr('Трек убран из плейлиста', 'Track removed from playlist'))),
      );
    }
  }

  Future<void> deletePlaylist(String playlistId, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удалить плейлист?', 'Delete playlist?')),
        content: Text(AppLocale.tr(
          'Плейлист «$name» будет удалён. Сами треки останутся в аудиозаписях.',
          'Playlist "$name" will be deleted. Tracks will remain in your audio.',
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

    await ApiClient.get(
      '$baseUrl/pages/profile/delete_playlist.php?playlist_id=$playlistId',
      widget.sessionCookie,
    );
    loadAudio();
  }

  Future<void> downloadTrack(Map<String, String> track) async {
    try {
      final res = await ApiClient.get(track['url']!, widget.sessionCookie);
      if (res.statusCode == 200) {
        final safeName = '${track['title']}.mp3'.replaceAll(RegExp(r'[\/:*?"<>|]'), '');
        final file = await ApiClient.saveDownloadedFile(safeName, res.bodyBytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocale.tr('Трек сохранён: ${file.path}', 'Track saved: ${file.path}'))),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка скачивания: $e', 'Download error: $e'))),
        );
      }
    }
  }

  Widget _buildTracksList() {
    if (tracks.isEmpty) {
      return RefreshIndicator(
        onRefresh: loadAudio,
        child: ListView(
          children: [
            const SizedBox(height: 160),
            Center(child: Text(AppLocale.tr('Аудиозаписей пока нет', 'No audio tracks yet'))),
          ],
        ),
      );
    }
    return AnimatedBuilder(
      animation: GlobalAudioService.instance,
      builder: (context, _) {
        final audio = GlobalAudioService.instance;
        return RefreshIndicator(
          onRefresh: loadAudio,
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 72),
            itemCount: tracks.length,
            separatorBuilder: (ctx, idx) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final track = tracks[index];
              final active = audio.currentUrl == track['url'] ||
                  audio.currentTitle == track['title'];
              final id = track['id'] ?? '';
              return ListTile(
                leading: CircleAvatar(
                  child: Icon(active && audio.isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                title: Text(
                  track['title']!,
                  style: TextStyle(fontWeight: active ? FontWeight.bold : FontWeight.normal),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.userId == null &&
                        widget.playlistTitle == null &&
                        id.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.playlist_add),
                        tooltip: AppLocale.tr('В плейлист', 'Add to playlist'),
                        onPressed: () => addToPlaylistDialog(id),
                      ),
                    if (widget.userId != null && id.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.add),
                        tooltip: AppLocale.tr('Добавить себе', 'Add to my audio'),
                        onPressed: () => copyTrackToMine(id),
                      ),
                    IconButton(
                      icon: const Icon(Icons.download),
                      onPressed: () => downloadTrack(track),
                    ),
                    if (widget.userId == null &&
                        widget.playlistTitle != null &&
                        (widget.playlistId ?? '').isNotEmpty &&
                        id.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.playlist_remove, color: Colors.orange),
                        tooltip: AppLocale.tr('Убрать из плейлиста', 'Remove from playlist'),
                        onPressed: () => removeFromPlaylist(id),
                      ),
                    if (widget.userId == null && widget.playlistTitle == null && id.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        tooltip: AppLocale.tr('Удалить', 'Delete'),
                        onPressed: () => deleteAudio(id),
                      ),
                  ],
                ),
                onTap: () => audio.playAt(index, tracks),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildPlaylistsList() {
    return RefreshIndicator(
      onRefresh: loadAudio,
      child: playlists.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 160),
                Center(child: Text(AppLocale.tr('Плейлистов пока нет', 'No playlists yet'))),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 72),
              itemCount: playlists.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final pl = playlists[index];
                final plId = pl['id']?.toString() ?? '';
                final plName = pl['name']?.toString() ?? '';
                final plTracks =
                    List<Map<String, String>>.from(pl['tracks'] as List? ?? []);
                return ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.queue_music)),
                  title: EmojiText(plName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    AppLocale.tr('Треков: ${plTracks.length}', 'Tracks: ${plTracks.length}'),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.userId == null && plId.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          tooltip: AppLocale.tr('Удалить плейлист', 'Delete playlist'),
                          onPressed: () => deletePlaylist(plId, plName),
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: Text(plName)),
                          body: AudioTab(
                            sessionCookie: widget.sessionCookie,
                            userId: widget.userId,
                            playlistId: plId,
                            playlistTitle: plName,
                            initialPlaylistTracks: plTracks,
                          ),
                        ),
                      ),
                    );
                    if (mounted) loadAudio();
                  },
                );
              },
            ),
    );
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

        if (widget.playlistTitle != null) {
          return Scaffold(body: _buildTracksList());
        }

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            floatingActionButton: widget.userId == null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FloatingActionButton(
                        heroTag: 'create_pl',
                        onPressed: createPlaylistDialog,
                        tooltip: AppLocale.tr('Создать плейлист', 'Create playlist'),
                        child: const Icon(Icons.playlist_add),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton(
                        heroTag: 'upload_audio',
                        onPressed: isUploading ? null : uploadAudio,
                        tooltip: AppLocale.tr('Загрузить аудиозапись', 'Upload audio'),
                        child: isUploading
                            ? CircularProgressIndicator(
                                color: Theme.of(context).colorScheme.onPrimary,
                              )
                            : const Icon(Icons.upload_file),
                      ),
                    ],
                  )
                : null,
            body: Column(
              children: [
                TabBar(
                  tabs: [
                    Tab(text: AppLocale.tr('Треки (${tracks.length})', 'Tracks (${tracks.length})')),
                    Tab(text: AppLocale.tr('Плейлисты (${playlists.length})', 'Playlists (${playlists.length})')),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildTracksList(),
                      _buildPlaylistsList(),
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

Future<void> showFullAudioPlayer(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _FullAudioPlayerSheet(),
  );
}

class _FullAudioPlayerSheet extends StatefulWidget {
  const _FullAudioPlayerSheet();

  @override
  State<_FullAudioPlayerSheet> createState() => _FullAudioPlayerSheetState();
}

class _FullAudioPlayerSheetState extends State<_FullAudioPlayerSheet> {
  double? _dragMs;
  bool _showQueue = false;

  String _fmt(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: GlobalAudioService.instance,
      builder: (context, _) {
        final audio = GlobalAudioService.instance;
        if (audio.currentIndex < 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          });
          return const SizedBox.shrink();
        }

        final accent = Theme.of(context).colorScheme.primary;
        final maxMs = audio.duration.inMilliseconds > 0
            ? audio.duration.inMilliseconds.toDouble()
            : 1.0;
        final currentMs = (_dragMs ?? audio.position.inMilliseconds.toDouble())
            .clamp(0.0, maxMs);
        final displayPos = Duration(milliseconds: currentMs.round());

        return FractionallySizedBox(
          heightFactor: 0.92,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down, size: 28),
                      tooltip: AppLocale.tr('Свернуть', 'Collapse'),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        AppLocale.tr('Сейчас играет', 'Now playing'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: AppLocale.tr('Остановить', 'Stop'),
                      onPressed: () async {
                        await audio.stop();
                        if (context.mounted && Navigator.canPop(context)) {
                          Navigator.pop(context);
                        }
                      },
                    ),
                  ],
                ),
                if (_showQueue)
                  Expanded(
                    child: ListView.separated(
                      itemCount: audio.playlist.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final t = audio.playlist[i];
                        final active = i == audio.currentIndex;
                        return ListTile(
                          leading: Icon(
                            active && audio.isPlaying
                                ? Icons.equalizer
                                : Icons.music_note,
                            color: active ? accent : null,
                          ),
                          title: Text(
                            t['title'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: active ? FontWeight.bold : FontWeight.normal,
                              color: active ? accent : null,
                            ),
                          ),
                          onTap: () => audio.playAt(i, audio.playlist),
                        );
                      },
                    ),
                  )
                else ...[
                  const Spacer(),
                  Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          accent.withValues(alpha: 0.35),
                          accent.withValues(alpha: 0.12),
                        ],
                      ),
                    ),
                    child: Icon(Icons.music_note_rounded, size: 96, color: accent),
                  ),
                  const Spacer(),
                ],
                const SizedBox(height: 16),
                Text(
                  audio.currentTitle.isNotEmpty
                      ? audio.currentTitle
                      : AppLocale.tr('Аудиозапись', 'Audio track'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocale.tr(
                    'Трек ${audio.currentIndex + 1} из ${audio.playlist.length}',
                    'Track ${audio.currentIndex + 1} of ${audio.playlist.length}',
                  ),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                Slider(
                  value: currentMs,
                  min: 0.0,
                  max: maxMs,
                  onChanged: audio.duration.inMilliseconds > 0
                      ? (v) => setState(() => _dragMs = v)
                      : null,
                  onChangeEnd: audio.duration.inMilliseconds > 0
                      ? (v) {
                          setState(() => _dragMs = null);
                          audio.seek(Duration(milliseconds: v.round()));
                        }
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(displayPos), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      Text(_fmt(audio.duration), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: Icon(
                        audio.repeatOne ? Icons.repeat_one : Icons.repeat,
                        color: audio.repeatOne ? accent : Colors.grey,
                      ),
                      tooltip: AppLocale.tr('Повтор трека', 'Repeat track'),
                      onPressed: audio.toggleRepeat,
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_previous, size: 36),
                      onPressed: audio.previous,
                    ),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        minimumSize: const Size(64, 64),
                      ),
                      icon: Icon(
                        audio.isPlaying ? Icons.pause : Icons.play_arrow,
                        size: 36,
                      ),
                      onPressed: () => audio.playAt(audio.currentIndex, audio.playlist),
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_next, size: 36),
                      onPressed: audio.next,
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.queue_music,
                        color: _showQueue ? accent : Colors.grey,
                      ),
                      tooltip: AppLocale.tr('Список треков', 'Track queue'),
                      onPressed: () => setState(() => _showQueue = !_showQueue),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}