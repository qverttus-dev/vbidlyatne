import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'app_config.dart';
import 'groups_module.dart';
import 'profile_tab.dart';
import 'settings_screen.dart';

class NewsfeedTab extends StatefulWidget {
  final String sessionCookie;
  const NewsfeedTab({super.key, required this.sessionCookie});

  @override
  State<NewsfeedTab> createState() => NewsfeedTabState();
}

class NewsfeedTabState extends State<NewsfeedTab> {
  final List<Post> posts = [];
  final ScrollController scrollController = ScrollController();
  final PageController pageController = PageController(viewportFraction: 0.96);
  int currentPage = 0;
  bool isInitialLoading = true;
  bool isFetchingMore = false;
  String? errorText;
  String csrfToken = '';
  String currentUserId = '';
  final ValueNotifier<bool> _showScrollToTop = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_onScroll);
    _loadFeedMeta();
    loadInitialPost();
  }

  @override
  void dispose() {
    _showScrollToTop.dispose();
    pageController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!scrollController.hasClients) return;
    final show = scrollController.position.pixels > 500;
    if (_showScrollToTop.value != show) {
      _showScrollToTop.value = show;
    }
    if (scrollController.position.pixels >=
        scrollController.position.maxScrollExtent - 600) {
      preloadBatch(4);
    }
  }

  void _scrollToTop() {
    if (!scrollController.hasClients) return;
    scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _loadFeedMeta() async {
    try {
      final res = await ApiClient.get(
        '$baseUrl/pages/profile/newsfeed.php',
        widget.sessionCookie,
      );
      if (res.statusCode == 200) {
        final csrfMatch =
            RegExp(r'window\.__csrfToken\s*=\s*"([^"]+)"').firstMatch(res.body);
        final uidMatch =
            RegExp(r'window\.currentUserId\s*=\s*(\d+)').firstMatch(res.body);
        if (mounted) {
          setState(() {
            if (csrfMatch != null) csrfToken = csrfMatch.group(1) ?? '';
            if (uidMatch != null) currentUserId = uidMatch.group(1) ?? '';
          });
        }
      }
    } catch (_) {}
  }

  final List<Map<String, dynamic>> _cachedRawPosts = [];
  bool _lastFetchWasServerEmpty = false;

  Future<Map<String, dynamic>?> _fetchRawPostJson(
      {required int postId, required String direction}) async {
    _lastFetchWasServerEmpty = false;
    final url = Uri.parse(
        '$baseUrl/pages/profile/newsfeed.php?action=get_post&post_id=$postId&direction=$direction');
    final response =
        await ApiClient.get(url.toString(), widget.sessionCookie, expectJson: true);
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data is Map) {
        if (data['error'] == null) {
          return Map<String, dynamic>.from(data);
        } else {
          _lastFetchWasServerEmpty = true;
        }
      }
    }
    return null;
  }

  Future<Post?> fetchPostFromApi({required int postId, required String direction}) async {
    final raw = await _fetchRawPostJson(postId: postId, direction: direction);
    return raw != null ? Post.fromJson(raw) : null;
  }

  Future<void> _saveFeedCache() async {
    if (_cachedRawPosts.isEmpty) return;
    final slice = _cachedRawPosts.take(25).toList();
    await OfflineCache.write('feed_posts', jsonEncode(slice));
  }

  Future<void> loadInitialPost() async {
    if (posts.isEmpty) {
      final cachedStr = await OfflineCache.read('feed_posts');
      if (cachedStr != null && cachedStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(cachedStr);
          if (decoded is List && decoded.isNotEmpty && mounted) {
            final loaded = decoded
                .whereType<Map>()
                .map((e) => Post.fromJson(Map<String, dynamic>.from(e)))
                .toList();
            if (loaded.isNotEmpty) {
              setState(() {
                posts.addAll(loaded);
                isInitialLoading = false;
              });
            }
          }
        } catch (_) {}
      }
    }

    if (posts.isEmpty) {
      setState(() {
        isInitialLoading = true;
        errorText = null;
        currentPage = 0;
      });
    }

    _loadFeedMeta();
    try {
      final rawFirst = await _fetchRawPostJson(postId: 0, direction: 'first');
      if (rawFirst != null) {
        final first = Post.fromJson(rawFirst);
        _cachedRawPosts
          ..clear()
          ..add(rawFirst);
        if (mounted) {
          setState(() {
            posts
              ..clear()
              ..add(first);
            currentPage = 0;
            errorText = null;
            isInitialLoading = false;
          });
        }
        await _saveFeedCache();
        await preloadBatch(5);
      } else if (_lastFetchWasServerEmpty) {
        _cachedRawPosts.clear();
        await OfflineCache.write('feed_posts', '[]');
        if (mounted) {
          setState(() {
            posts.clear();
            currentPage = 0;
            errorText = null;
            isInitialLoading = false;
          });
        }
      } else if (posts.isEmpty && mounted) {
        setState(() {
          errorText = AppLocale.tr('Не удалось загрузить ленту', 'Failed to load feed');
          isInitialLoading = false;
        });
      }
    } catch (e) {
      if (posts.isEmpty && mounted) {
        setState(() {
          errorText = AppLocale.tr('Ошибка сети: $e', 'Network error: $e');
          isInitialLoading = false;
        });
      }
    }
  }

  Future<void> preloadNextPost() async {
    if (isFetchingMore || posts.isEmpty) return;
    final lastPost = posts.last;
    if (!lastPost.hasNext) return;

    if (mounted) setState(() => isFetchingMore = true);
    try {
      final rawNext = await _fetchRawPostJson(postId: lastPost.id, direction: 'next');
      if (rawNext != null) {
        final nextPost = Post.fromJson(rawNext);
        if (!posts.any((p) => p.id == nextPost.id)) {
          _cachedRawPosts.add(rawNext);
          if (mounted) {
            setState(() => posts.add(nextPost));
          }
          if (_cachedRawPosts.length <= 25) {
            _saveFeedCache();
          }
        }
      }
    } catch (e) {
      debugPrint('$e');
    } finally {
      if (mounted) setState(() => isFetchingMore = false);
    }
  }

  Future<void> preloadBatch(int count) async {
    for (int i = 0; i < count; i++) {
      if (!mounted) return;
      if (posts.isNotEmpty && !posts.last.hasNext) break;
      await preloadNextPost();
    }
  }

  Future<void> refreshSinglePost(int index) async {
    if (index < 0 || index >= posts.length) return;
    final targetId = posts[index].id;
    Post? updated = await fetchPostFromApi(postId: targetId + 1, direction: 'next');
    if (updated == null || updated.id != targetId) {
      updated = await fetchPostFromApi(postId: targetId - 1, direction: 'prev');
    }
    if ((updated == null || updated.id != targetId) && index == 0) {
      updated = await fetchPostFromApi(postId: 0, direction: 'first');
    }
    if (updated != null && updated.id == targetId && mounted) {
      setState(() => posts[index] = updated!);
    }
  }

  Future<void> openPostById(int postId, {bool expandComments = false}) async {
    if (postId <= 0 || !mounted) return;
    Post? target = await fetchPostFromApi(postId: postId + 1, direction: 'next');
    if (target == null || target.id != postId) {
      target = await fetchPostFromApi(postId: postId - 1, direction: 'prev');
    }
    target ??= posts.cast<Post?>().firstWhere(
          (p) => p?.id == postId,
          orElse: () => null,
        );
    if (!mounted) return;
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.tr(
              'Не удалось открыть запись #$postId',
              'Could not open post #$postId',
            ),
          ),
        ),
      );
      return;
    }

    Post currentPost = target;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => Scaffold(
            appBar: AppBar(
              title: Text(AppLocale.tr('Запись #$postId', 'Post #$postId')),
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(10),
              child: PostCardWidget(
                key: ValueKey('notif_post_${currentPost.id}_${currentPost.comments.length}'),
                post: currentPost,
                sessionCookie: widget.sessionCookie,
                csrfToken: csrfToken,
                currentUserId: currentUserId,
                onEnsureCsrf: () async {
                  await _loadFeedMeta();
                  return csrfToken;
                },
                onOpenProfile: openUserProfile,
                onOpenGroup: openGroup,
                initialCommentsExpanded: expandComments,
                onCommentChanged: () async {
                  var updated = await fetchPostFromApi(postId: postId + 1, direction: 'next');
                  if (updated == null || updated.id != postId) {
                    updated = await fetchPostFromApi(postId: postId - 1, direction: 'prev');
                  }
                  if (updated != null && updated.id == postId) {
                    final idx = posts.indexWhere((p) => p.id == postId);
                    if (idx >= 0 && mounted) {
                      setState(() => posts[idx] = updated!);
                    }
                    if (ctx.mounted) {
                      setModalState(() => currentPost = updated!);
                    }
                  }
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  void openUserProfile(String? userId, String userName) {
    if (userId == null || userId.isEmpty || userId == 'null') return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: Text(userName)),
          body: ProfileTab(sessionCookie: widget.sessionCookie, userId: userId),
        ),
      ),
    );
  }

  void openGroup(String? groupId, String? groupName) {
    if (groupId == null || groupId.isEmpty || groupId == 'null') return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => GroupDetailScreen(
          sessionCookie: widget.sessionCookie,
          groupId: groupId,
          initialTitle: (groupName != null && groupName.isNotEmpty)
              ? groupName
              : AppLocale.tr('Сообщество', 'Group'),
          isAdmin: false,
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
        AppEmojiConfig.setNotifier,
      ]),
      builder: (context, _) {
        if (isInitialLoading) return const Center(child: CircularProgressIndicator());
        if (errorText != null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(errorText!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: loadInitialPost,
                  child: Text(AppLocale.tr('Повторить', 'Retry')),
                ),
              ],
            ),
          );
        }

        if (posts.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  AppLocale.tr('Лента пока пуста', 'Feed is empty'),
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: loadInitialPost,
                  child: Text(AppLocale.tr('Обновить ленту', 'Refresh feed')),
                ),
              ],
            ),
          );
        }
        final isHorizontal =
            AppSettingsController.instance.feedLayout == 'horizontal';

        if (isHorizontal) {
          final safeIdx = currentPage.clamp(0, posts.length - 1);
          final currentPost = posts[safeIdx];
          final pos = currentPost.currentPosition > 0
              ? currentPost.currentPosition
              : safeIdx + 1;
          final total = currentPost.totalPosts > 0
              ? currentPost.totalPosts
              : posts.length;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: safeIdx > 0
                          ? () => pageController.previousPage(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              )
                          : null,
                    ),
                    Text(
                      AppLocale.tr('Пост $pos из $total', 'Post $pos of $total'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.withValues(alpha: 0.9),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, size: 18),
                      tooltip: AppLocale.tr('Обновить', 'Refresh'),
                      onPressed: loadInitialPost,
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: (safeIdx < posts.length - 1 || currentPost.hasNext)
                          ? () async {
                              if (safeIdx >= posts.length - 2) {
                                preloadBatch(4);
                              }
                              if (safeIdx < posts.length - 1) {
                                pageController.nextPage(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOut,
                                );
                              }
                            }
                          : null,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: pageController,
                  itemCount: posts.length,
                  onPageChanged: (index) {
                    setState(() => currentPage = index);
                    if (index >= posts.length - 3) {
                      preloadBatch(4);
                    }
                  },
                  itemBuilder: (context, index) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
                      child: PostCardWidget(
                        key: ValueKey(posts[index].id),
                        post: posts[index],
                        sessionCookie: widget.sessionCookie,
                        csrfToken: csrfToken,
                        currentUserId: currentUserId,
                        onEnsureCsrf: () async {
                          await _loadFeedMeta();
                          return csrfToken;
                        },
                        onOpenProfile: openUserProfile,
                        onOpenGroup: openGroup,
                        onCommentChanged: () => refreshSinglePost(index),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        }

        final hasMore = posts.last.hasNext;
        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: loadInitialPost,
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
                itemCount: posts.length + (hasMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == posts.length) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PostCardWidget(
                      key: ValueKey(posts[index].id),
                      post: posts[index],
                      sessionCookie: widget.sessionCookie,
                      csrfToken: csrfToken,
                      currentUserId: currentUserId,
                      onEnsureCsrf: () async {
                        await _loadFeedMeta();
                        return csrfToken;
                      },
                      onOpenProfile: openUserProfile,
                      onOpenGroup: openGroup,
                      onCommentChanged: () => refreshSinglePost(index),
                    ),
                  );
                },
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _showScrollToTop,
              builder: (context, visible, _) {
                if (!visible) return const SizedBox.shrink();
                return Positioned(
                  right: 16,
                  bottom: 16,
                  child: FloatingActionButton(
                    heroTag: 'feed_scroll_top',
                    tooltip: AppLocale.tr('Наверх', 'Scroll to top'),
                    onPressed: _scrollToTop,
                    child: const Icon(Icons.arrow_upward),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class PostCardWidget extends StatefulWidget {
  final Post post;
  final String sessionCookie;
  final String csrfToken;
  final String currentUserId;
  final Future<String> Function() onEnsureCsrf;
  final void Function(String? userId, String userName) onOpenProfile;
  final void Function(String? groupId, String? groupName) onOpenGroup;
  final VoidCallback onCommentChanged;
  final bool initialCommentsExpanded;

  const PostCardWidget({
    super.key,
    required this.post,
    required this.sessionCookie,
    required this.csrfToken,
    required this.currentUserId,
    required this.onEnsureCsrf,
    required this.onOpenProfile,
    required this.onOpenGroup,
    required this.onCommentChanged,
    this.initialCommentsExpanded = false,
  });

  @override
  State<PostCardWidget> createState() => PostCardWidgetState();
}

class PostCardWidgetState extends State<PostCardWidget> {
  final commentController = TextEditingController();
  bool sendingComment = false;
  bool commentsExpanded = false;
  String? replyToCommentId;
  String? replyToAuthor;

  @override
  void initState() {
    super.initState();
    commentsExpanded = widget.initialCommentsExpanded;
  }

  @override
  void dispose() {
    commentController.dispose();
    super.dispose();
  }

  Future<void> toggleReaction(String reactionType) async {
    final post = widget.post;
    try {
      await ApiClient.post(
        '$baseUrl/pages/profile/newsfeed.php',
        widget.sessionCookie,
        extraHeaders: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: 'toggle_reaction=1&post_id=${post.id}&reaction_type=$reactionType',
      );

      final countsRes = await ApiClient.get(
        '$baseUrl/pages/profile/newsfeed.php?get_counts=1&post_id=${post.id}',
        widget.sessionCookie,
        expectJson: true,
      );

      if (countsRes.statusCode == 200 && mounted) {
        final counts = jsonDecode(countsRes.body);
        setState(() {
          post.likes = int.tryParse(counts['likes']?.toString() ?? '0') ?? 0;
          post.dislikes = int.tryParse(counts['dislikes']?.toString() ?? '0') ?? 0;
          post.userReaction = counts['user_reaction']?.toString();
        });
      }
    } catch (e) {
      debugPrint('$e');
    }
  }

  Future<void> sendComment() async {
    final text = commentController.text.trim();
    if (text.isEmpty) return;

    final parentId = replyToCommentId;
    final parentAuthor = replyToAuthor;
    setState(() => sendingComment = true);
    try {
      final res = await ApiClient.post(
        '$baseUrl/pages/groups/add_comment.php',
        widget.sessionCookie,
        body: {
          'post_id': '${widget.post.id}',
          'content': text,
          if (parentId != null && parentId.isNotEmpty) 'parent_id': parentId,
        },
      );

      if (res.statusCode == 200 || res.statusCode == 302) {
        CommentItem? parsed;
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['comment'] is Map) {
            parsed = CommentItem.fromJson(
              Map<String, dynamic>.from(decoded['comment'] as Map),
            );
          }
        } catch (_) {}

        final htmlId = RegExp(r'data-comment-id="(\d+)"').firstMatch(res.body)?.group(1);
        parsed ??= CommentItem(
          id: htmlId,
          parentId: parentId,
          userId: widget.currentUserId.isNotEmpty ? widget.currentUserId : null,
          username: AppLocale.tr('Вы', 'You'),
          avatar: '',
          content: text,
          createdAt: AppLocale.tr('Только что', 'Just now'),
          replyToName: parentAuthor,
          depth: (parentId != null && parentId.isNotEmpty) ? 1 : 0,
          canDelete: htmlId != null,
        );

        commentController.clear();
        if (mounted) {
          setState(() {
            widget.post.comments.add(parsed!);
            commentsExpanded = true;
            replyToCommentId = null;
            replyToAuthor = null;
          });
        }
        widget.onCommentChanged();
      }
    } catch (e) {
      debugPrint('$e');
    }
    if (mounted) setState(() => sendingComment = false);
  }

  Future<void> deleteComment(String commentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocale.tr('Удалить комментарий', 'Delete comment')),
        content: Text(AppLocale.tr(
          'Удалить комментарий и все ответы на него?',
          'Delete this comment and all its replies?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocale.tr('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              AppLocale.tr('Удалить', 'Delete'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      var token = widget.csrfToken;
      if (token.isEmpty) {
        token = await widget.onEnsureCsrf();
      }

      var res = await ApiClient.post(
        '$baseUrl/pages/groups/delete_comment.php',
        widget.sessionCookie,
        expectJson: true,
        body: {
          'comment_id': commentId,
          '_csrf': token,
        },
      );
      if (res.statusCode == 403 ||
          res.body.toLowerCase().contains('csrf')) {
        token = await widget.onEnsureCsrf();
        res = await ApiClient.post(
          '$baseUrl/pages/groups/delete_comment.php',
          widget.sessionCookie,
          expectJson: true,
          body: {
            'comment_id': commentId,
            '_csrf': token,
          },
        );
      }

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['status'] == 'success') {
          if (mounted) {
            setState(() {
              widget.post.comments.removeWhere(
                (c) => c.id == commentId || c.parentId == commentId,
              );
            });
          }
          widget.onCommentChanged();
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
        var errMsg = 'HTTP ${res.statusCode}';
        try {
          final d = jsonDecode(res.body);
          if (d is Map && d['message'] != null) {
            errMsg = '${d['message']} (HTTP ${res.statusCode})';
          }
        } catch (_) {}
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.tr('Не удалось удалить: $errMsg', 'Delete failed: $errMsg'),
            ),
          ),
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

  void openImageViewer(String imgUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => ImageViewerScreen(
          imageUrl: imgUrl,
          sessionCookie: widget.sessionCookie,
        ),
      ),
    );
  }

  void openPostMedia(int initialIndex) {
    final post = widget.post;
    final items = <MediaGalleryItem>[
      for (final img in post.images) MediaGalleryItem(url: img),
      for (final vid in post.videos) MediaGalleryItem(url: vid, isVideo: true),
    ];
    if (items.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MediaGalleryViewerScreen(
          items: items,
          initialIndex: initialIndex,
          sessionCookie: widget.sessionCookie,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final r = AppSettingsController.instance.cornerRadius;
    final accent = AppSettingsController.instance.effectiveAccentColor(context);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: post.authorAvatar.isNotEmpty
                      ? () => openImageViewer(post.authorAvatar)
                      : null,
                  child: UserAvatar(
                    rawUrl: post.authorAvatar,
                    sessionCookie: widget.sessionCookie,
                    radius: 20,
                    isGroup: post.postAsGroup,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: post.postAsGroup
                            ? (post.groupId != null
                                ? () => widget.onOpenGroup(
                                    post.groupId, post.groupName ?? post.authorName)
                                : null)
                            : () => widget.onOpenProfile(post.authorId, post.authorName),
                        child: EmojiText(
                          post.authorName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (!post.postAsGroup &&
                          post.groupName != null &&
                          post.groupName!.isNotEmpty)
                        GestureDetector(
                          onTap: post.groupId != null
                              ? () => widget.onOpenGroup(post.groupId, post.groupName)
                              : null,
                          child: EmojiText(
                            AppLocale.tr('Группа: ${post.groupName}', 'Group: ${post.groupName}'),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: post.groupId != null ? accent : null,
                                  fontWeight:
                                      post.groupId != null ? FontWeight.w600 : null,
                                ),
                          ),
                        ),
                      Text(post.createdAt, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            if (post.content.isNotEmpty) ...[
              const SizedBox(height: 12),
              EmojiText(
                post.content,
                style: const TextStyle(fontSize: 15),
                enableLinks: true,
              ),
            ],
            for (int i = 0; i < post.images.length; i++) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => openPostMedia(i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(r),
                  child: CachedNetImage(
                    url: post.images[i],
                    sessionCookie: widget.sessionCookie,
                    errorBuilder: (ctx, err, st) => Text(
                      AppLocale.tr('Не удалось загрузить фото', 'Failed to load photo'),
                    ),
                  ),
                ),
              ),
            ],
            for (int i = 0; i < post.videos.length; i++) ...[
              const SizedBox(height: 12),
              PostVideoPlayer(
                videoUrl: post.videos[i],
                sessionCookie: widget.sessionCookie,
                onOpenFullScreen: () => openPostMedia(post.images.length + i),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ActionChip(
                  avatar: AppSettingsController.instance.useThumbReactions
                      ? Icon(
                          post.userReaction == 'like'
                              ? Icons.thumb_up
                              : Icons.thumb_up_outlined,
                          size: 17,
                          color: post.userReaction == 'like' ? Colors.green : null,
                        )
                      : EmojiText('💩', style: const TextStyle(fontSize: 16)),
                  label: Text('${post.likes}'),
                  backgroundColor: post.userReaction == 'like'
                      ? Colors.green.withValues(alpha: 0.25)
                      : null,
                  onPressed: () => toggleReaction('like'),
                ),
                ActionChip(
                  avatar: AppSettingsController.instance.useThumbReactions
                      ? Icon(
                          post.userReaction == 'dislike'
                              ? Icons.thumb_down
                              : Icons.thumb_down_outlined,
                          size: 17,
                          color: post.userReaction == 'dislike' ? Colors.red : null,
                        )
                      : EmojiText('🤮', style: const TextStyle(fontSize: 16)),
                  label: Text('${post.dislikes}'),
                  backgroundColor: post.userReaction == 'dislike'
                      ? Colors.red.withValues(alpha: 0.25)
                      : null,
                  onPressed: () => toggleReaction('dislike'),
                ),
                ActionChip(
                  avatar: Icon(
                    commentsExpanded ? Icons.expand_less : Icons.comment_outlined,
                    size: 18,
                  ),
                  label: Text(AppLocale.tr(
                    'Комментарии (${post.comments.length})',
                    'Comments (${post.comments.length})',
                  )),
                  onPressed: () =>
                      setState(() => commentsExpanded = !commentsExpanded),
                ),
              ],
            ),
            if (commentsExpanded) ...[
              const Divider(height: 24),
              if (post.comments.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    AppLocale.tr('Пока нет комментариев', 'No comments yet'),
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
              for (final c in post.comments)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: 10,
                    left: (c.depth > 0 ||
                            (c.parentId != null &&
                                c.parentId!.isNotEmpty &&
                                c.parentId != 'null'))
                        ? 24
                        : 0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => widget.onOpenProfile(c.userId, c.username),
                        child: UserAvatar(
                          rawUrl: c.avatar,
                          sessionCookie: widget.sessionCookie,
                          radius: 16,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .scaffoldBackgroundColor
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(r),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        widget.onOpenProfile(c.userId, c.username),
                                    child: EmojiText(
                                      c.username,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                                  ),
                                  if (c.createdAt.isNotEmpty)
                                    Text(
                                      c.createdAt,
                                      style: const TextStyle(
                                          fontSize: 10, color: Colors.grey),
                                    ),
                                ],
                              ),
                              if (c.replyToName != null && c.replyToName!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: EmojiText(
                                    AppLocale.tr('↪ ответ ${c.replyToName}', '↪ reply to ${c.replyToName}'),
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey),
                                  ),
                                ),
                              const SizedBox(height: 2),
                              EmojiText(c.content, enableLinks: true),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        replyToCommentId = c.id;
                                        replyToAuthor = c.username;
                                      });
                                      if (AppSettingsController.instance.autoMentionOnReply &&
                                          c.username.isNotEmpty &&
                                          !commentController.text
                                              .startsWith('${c.username}, ')) {
                                        commentController.text =
                                            '${c.username}, ${commentController.text}';
                                        commentController.selection =
                                            TextSelection.fromPosition(
                                          TextPosition(
                                              offset: commentController.text.length),
                                        );
                                      }
                                    },
                                    child: Text(
                                      AppLocale.tr('Ответить', 'Reply'),
                                      style: TextStyle(fontSize: 11, color: accent),
                                    ),
                                  ),
                                  if ((c.id != null && c.id!.isNotEmpty) &&
                                      (c.canDelete ||
                                          (widget.currentUserId.isNotEmpty &&
                                              c.userId == widget.currentUserId))) ...[
                                    const SizedBox(width: 14),
                                    GestureDetector(
                                      onTap: () => deleteComment(c.id!),
                                      child: Text(
                                        AppLocale.tr('Удалить', 'Delete'),
                                        style: const TextStyle(
                                            fontSize: 11, color: Colors.redAccent),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              if (replyToAuthor != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(r),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      EmojiText(
                        AppLocale.tr('Ответ $replyToAuthor', 'Reply to $replyToAuthor'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      GestureDetector(
                        onTap: () => setState(() {
                          replyToCommentId = null;
                          replyToAuthor = null;
                        }),
                        child: const Icon(Icons.close, size: 16),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: commentController,
                      decoration: InputDecoration(
                        hintText: AppLocale.tr('Написать комментарий', 'Write a comment'),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: sendingComment
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                    onPressed: sendingComment ? null : sendComment,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class MediaGalleryItem {
  final String url;
  final bool isVideo;
  const MediaGalleryItem({required this.url, this.isVideo = false});
}

class MediaGalleryViewerScreen extends StatefulWidget {
  final List<MediaGalleryItem> items;
  final int initialIndex;
  final String sessionCookie;

  const MediaGalleryViewerScreen({
    super.key,
    required this.items,
    this.initialIndex = 0,
    required this.sessionCookie,
  });

  @override
  State<MediaGalleryViewerScreen> createState() => _MediaGalleryViewerScreenState();
}

class _MediaGalleryViewerScreenState extends State<MediaGalleryViewerScreen> {
  late final PageController _pageCtrl;
  late int _currentIndex;
  bool _downloading = false;
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageCtrl = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadCurrent() async {
    if (widget.items.isEmpty) return;
    final item = widget.items[_currentIndex];
    setState(() => _downloading = true);
    try {
      List<int>? bytes;
      if (!item.isVideo) {
        final cached = await MediaCache.getOrFetch(item.url, widget.sessionCookie);
        if (cached != null) bytes = await cached.readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        final res = await ApiClient.get(item.url, widget.sessionCookie);
        if (res.statusCode == 200) bytes = res.bodyBytes;
      }
      if (bytes != null && bytes.isNotEmpty) {
        final rawName = Uri.decodeFull(item.url.split('/').last.split('?').first);
        final safeName = rawName.isNotEmpty
            ? rawName
            : (item.isVideo
                ? 'vb_video_${DateTime.now().millisecondsSinceEpoch}.mp4'
                : 'vb_${DateTime.now().millisecondsSinceEpoch}.jpg');
        final savedPath = await ApiClient.saveMediaToGallery(
          safeName,
          bytes,
          isVideo: item.isVideo,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppLocale.tr(
                  'Сохранено в Галерею: $savedPath',
                  'Saved to Gallery: $savedPath',
                ),
              ),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocale.tr('Не удалось скачать файл', 'Failed to download file')),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocale.tr('Ошибка сохранения: $e', 'Save error: $e'))),
        );
      }
    }
    if (mounted) setState(() => _downloading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: widget.items.length > 1
            ? Text('${_currentIndex + 1} / ${widget.items.length}',
                style: const TextStyle(fontSize: 16))
            : null,
        actions: [
          IconButton(
            icon: _downloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.download),
            onPressed: _downloading ? null : _downloadCurrent,
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageCtrl,
        physics: _isZoomed ? const NeverScrollableScrollPhysics() : null,
        itemCount: widget.items.length,
        onPageChanged: (idx) {
          setState(() {
            _currentIndex = idx;
            _isZoomed = false;
          });
        },
        itemBuilder: (ctx, i) {
          final item = widget.items[i];
          if (item.isVideo) {
            return _GalleryVideoSlide(
              videoUrl: item.url,
              sessionCookie: widget.sessionCookie,
              isActive: i == _currentIndex,
            );
          }
          return _ZoomableCachedPhoto(
            imageUrl: item.url,
            sessionCookie: widget.sessionCookie,
            onZoomChanged: (z) {
              if (i == _currentIndex && _isZoomed != z && mounted) {
                setState(() => _isZoomed = z);
              }
            },
          );
        },
      ),
    );
  }
}

class _ZoomableCachedPhoto extends StatefulWidget {
  final String imageUrl;
  final String sessionCookie;
  final ValueChanged<bool> onZoomChanged;

  const _ZoomableCachedPhoto({
    required this.imageUrl,
    required this.sessionCookie,
    required this.onZoomChanged,
  });

  @override
  State<_ZoomableCachedPhoto> createState() => _ZoomableCachedPhotoState();
}

class _ZoomableCachedPhotoState extends State<_ZoomableCachedPhoto> {
  final TransformationController _transformCtrl = TransformationController();
  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_checkZoom);
  }

  void _checkZoom() {
    final scale = _transformCtrl.value.getMaxScaleOnAxis();
    widget.onZoomChanged(scale > 1.05);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_checkZoom);
    _transformCtrl.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_transformCtrl.value != Matrix4.identity()) {
      _transformCtrl.value = Matrix4.identity();
    } else if (_doubleTapDetails != null) {
      final pos = _doubleTapDetails!.localPosition;
      const scale = 2.5;
      _transformCtrl.value = Matrix4.diagonal3Values(scale, scale, 1.0)
        ..setTranslationRaw(-pos.dx * (scale - 1), -pos.dy * (scale - 1), 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _doubleTapDetails = d,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformCtrl,
        minScale: 1.0,
        maxScale: 5.0,
        child: SizedBox.expand(
          child: CachedNetImage(
            url: widget.imageUrl,
            sessionCookie: widget.sessionCookie,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Center(
              child: Text(
                AppLocale.tr('Не удалось загрузить изображение', 'Failed to load image'),
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryVideoSlide extends StatefulWidget {
  final String videoUrl;
  final String sessionCookie;
  final bool isActive;

  const _GalleryVideoSlide({
    required this.videoUrl,
    required this.sessionCookie,
    required this.isActive,
  });

  @override
  State<_GalleryVideoSlide> createState() => _GalleryVideoSlideState();
}

class _GalleryVideoSlideState extends State<_GalleryVideoSlide> {
  late VideoPlayerController controller;
  bool initialized = false;
  bool hasError = false;

  @override
  void initState() {
    super.initState();
    controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.videoUrl),
      httpHeaders: {'Cookie': ApiClient.withTimezoneCookie(widget.sessionCookie)},
    )..initialize().then((_) {
        if (mounted) {
          setState(() => initialized = true);
          if (widget.isActive) controller.play();
        }
      }).catchError((_) {
        if (mounted) setState(() => hasError = true);
      });
  }

  @override
  void didUpdateWidget(_GalleryVideoSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (initialized && oldWidget.isActive != widget.isActive) {
      if (!widget.isActive && controller.value.isPlaying) {
        controller.pause();
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppSettingsController.instance.effectiveAccentColor(context);
    if (hasError) {
      return Center(
        child: Text(
          AppLocale.tr('Не удалось загрузить видео', 'Failed to load video'),
          style: const TextStyle(color: Colors.white70),
        ),
      );
    }
    if (!initialized) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    return Center(
      child: GestureDetector(
        onTap: () => setState(() {
          controller.value.isPlaying ? controller.pause() : controller.play();
        }),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    VideoPlayer(controller),
                    if (!controller.value.isPlaying)
                      const CircleAvatar(
                        radius: 28,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.play_arrow, color: Colors.white, size: 36),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: VideoProgressColors(playedColor: accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ImageViewerScreen extends StatelessWidget {
  final String imageUrl;
  final String sessionCookie;
  const ImageViewerScreen({
    super.key,
    required this.imageUrl,
    required this.sessionCookie,
  });

  @override
  Widget build(BuildContext context) {
    return MediaGalleryViewerScreen(
      items: [MediaGalleryItem(url: imageUrl)],
      sessionCookie: sessionCookie,
    );
  }
}

class PostVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final String sessionCookie;
  final VoidCallback? onOpenFullScreen;
  const PostVideoPlayer({
    super.key,
    required this.videoUrl,
    required this.sessionCookie,
    this.onOpenFullScreen,
  });

  @override
  State<PostVideoPlayer> createState() => PostVideoPlayerState();
}

class PostVideoPlayerState extends State<PostVideoPlayer> {
  late VideoPlayerController controller;
  bool initialized = false;
  bool hasError = false;

  @override
  void initState() {
    super.initState();
    controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.videoUrl),
      httpHeaders: {'Cookie': ApiClient.withTimezoneCookie(widget.sessionCookie)},
    )..initialize().then((_) {
        if (mounted) setState(() => initialized = true);
      }).catchError((_) {
        if (mounted) setState(() => hasError = true);
      });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void openFullScreen() {
    controller.pause();
    if (widget.onOpenFullScreen != null) {
      widget.onOpenFullScreen!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoViewerScreen(
          videoUrl: widget.videoUrl,
          sessionCookie: widget.sessionCookie,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = AppSettingsController.instance.cornerRadius;
    final accent = AppSettingsController.instance.effectiveAccentColor(context);

    if (hasError) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(r),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(AppLocale.tr('Не удалось воспроизвести', 'Failed to play')),
            IconButton(
              icon: const Icon(Icons.open_in_full),
              onPressed: openFullScreen,
            ),
          ],
        ),
      );
    }
    if (!initialized) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(r),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: VideoPlayer(controller),
          ),
          Positioned.fill(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  controller.value.isPlaying ? controller.pause() : controller.play();
                });
              },
              child: Container(
                color: Colors.transparent,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: controller.value.isPlaying ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: const CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.play_arrow, color: Colors.white, size: 34),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: CircleAvatar(
              radius: 16,
              backgroundColor: Colors.black54,
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.fullscreen, color: Colors.white, size: 18),
                onPressed: openFullScreen,
              ),
            ),
          ),
          VideoProgressIndicator(
            controller,
            allowScrubbing: true,
            colors: VideoProgressColors(playedColor: accent),
          ),
        ],
      ),
    );
  }
}

class VideoViewerScreen extends StatelessWidget {
  final String videoUrl;
  final String sessionCookie;
  const VideoViewerScreen({
    super.key,
    required this.videoUrl,
    required this.sessionCookie,
  });

  @override
  Widget build(BuildContext context) {
    return MediaGalleryViewerScreen(
      items: [MediaGalleryItem(url: videoUrl, isVideo: true)],
      sessionCookie: sessionCookie,
    );
  }
}