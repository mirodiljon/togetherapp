import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/photo_picker.dart';
import '../../core/theme/together_colors.dart';
import 'stories_api.dart';

/// A horizontal row of stories at the top of Home: a bubble to add one, then a
/// bubble each for me and my partner when they have one that has not run out.
///
/// Database contract (see supabase/migrations/..._stories.sql):
/// * `stories.image_url` is a storage PATH in the private `memories` bucket, or
///   null for a words-only story. Photos are shown through signed URLs.
/// * A story is visible only to the pair and only until `expires_at` (24h).
/// * `seen_at` is set once, by the partner, through `mark_story_seen`.
class StoriesStrip extends StatefulWidget {
  const StoriesStrip({
    super.key,
    required this.api,
    required this.currentUserId,
    required this.userName,
    required this.partnerName,
    required this.onReply,
    this.pickPhoto = pickPhotoFromPhone,
  });

  final StoriesApi api;
  final String currentUserId;
  final String userName;
  final String partnerName;

  /// Opens the chat, so a reply to a story lands there.
  final VoidCallback onReply;
  final PhotoPicker pickPhoto;

  @override
  State<StoriesStrip> createState() => _StoriesStripState();
}

class _StoriesStripState extends State<StoriesStrip> {
  final Map<String, Future<String?>> _links = {};
  List<Map<String, dynamic>> _stories = [];
  void Function()? _stopListening;
  Timer? _reloadDebounce;
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(widget.api.purgeExpired());
    _stopListening = widget.api.listen(onChanged: _reloadSoon);
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _stopListening?.call();
    super.dispose();
  }

  void _reloadSoon() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(_load());
    });
  }

  Future<void> _load() async {
    try {
      final rows = await widget.api.active();
      if (!mounted) return;
      setState(() {
        _stories = rows.map((r) => Map<String, dynamic>.from(r)).toList();
        _loaded = true;
      });
    } catch (error) {
      debugPrint('Loading stories failed: $error');
      if (mounted) setState(() => _loaded = true);
    }
  }

  List<Map<String, dynamic>> get _mine =>
      _stories.where((s) => s['user_id'] == widget.currentUserId).toList();

  List<Map<String, dynamic>> get _theirs =>
      _stories.where((s) => s['user_id'] != widget.currentUserId).toList();

  // Memoise the future itself, so a rebuild reuses it instead of re-signing
  // the URL and flickering.
  Future<String?> _link(String path) => _links[path] ??= _fetchLink(path);

  Future<String?> _fetchLink(String path) async {
    try {
      return await widget.api.photoLink(path);
    } catch (error) {
      debugPrint('Story photo link failed: $error');
      _links.remove(path); // let a later build try again
      return null;
    }
  }

  Future<void> _postStory(NewStory story) async {
    setState(() => _busy = true);
    try {
      await widget.api.add(story);
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(context, error))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openViewer(List<Map<String, dynamic>> stories, bool mine) async {
    if (stories.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _StoryViewer(
          stories: stories,
          mine: mine,
          authorName: mine ? widget.userName : widget.partnerName,
          link: _link,
          onSeen: mine ? null : _markSeen,
          onDelete: mine ? _deleteStory : null,
          onReply: mine ? null : () {
            Navigator.of(context).pop();
            widget.onReply();
          },
        ),
      ),
    );
    await _load();
  }

  Future<void> _markSeen(String id) async {
    try {
      await widget.api.markSeen(id);
      final story = _stories.firstWhere(
        (s) => s['id'] == id,
        orElse: () => <String, dynamic>{},
      );
      if (story.isNotEmpty) story['seen_at'] = DateTime.now().toIso8601String();
    } catch (error) {
      debugPrint('Marking story seen failed: $error');
    }
  }

  Future<void> _deleteStory(Map<String, dynamic> story) async {
    try {
      await widget.api.delete(
        story['id'] as String,
        story['image_url'] as String?,
      );
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(context, error))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded && _stories.isEmpty) {
      return const SizedBox(height: 108);
    }
    final mine = _mine;
    final theirs = _theirs;
    final unseen = theirs.any((s) => s['seen_at'] == null);

    return SizedBox(
      height: 108,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _StoryBubble(
            label: tr(context, uz: 'Qo\u2018shish', en: 'Add'),
            ring: _StoryRing.add,
            onTap: () => _addFlow(),
            icon: Icons.add,
            busy: _busy,
          ),
          if (mine.isNotEmpty)
            _StoryBubble(
              label: tr(context, uz: 'Siz', en: 'You'),
              ring: _StoryRing.mine,
              onTap: () => _openViewer(mine, true),
              thumbPath: mine.last['image_url'] as String?,
              link: _link,
            ),
          if (theirs.isNotEmpty)
            _StoryBubble(
              label: widget.partnerName,
              ring: unseen ? _StoryRing.unseen : _StoryRing.seen,
              onTap: () => _openViewer(theirs, false),
              thumbPath: theirs.last['image_url'] as String?,
              link: _link,
            ),
        ],
      ),
    );
  }

  Future<void> _addFlow() async {
    final story = await showModalBottomSheet<NewStory>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StoryComposer(pickPhoto: widget.pickPhoto),
    );
    if (story != null) await _postStory(story);
  }
}

enum _StoryRing { add, mine, seen, unseen }

class _StoryBubble extends StatelessWidget {
  const _StoryBubble({
    required this.label,
    required this.ring,
    required this.onTap,
    this.icon,
    this.thumbPath,
    this.link,
    this.busy = false,
  });

  final String label;
  final _StoryRing ring;
  final VoidCallback onTap;
  final IconData? icon;
  final String? thumbPath;
  final Future<String?> Function(String path)? link;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ringColor = switch (ring) {
      _StoryRing.add => scheme.outlineVariant,
      _StoryRing.mine => scheme.primary.withValues(alpha: 0.55),
      _StoryRing.seen => scheme.outlineVariant,
      _StoryRing.unseen => TogetherColors.accent,
    };
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ringColor, width: 2.5),
              ),
              child: ClipOval(child: _inner(context, scheme)),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 72,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inner(BuildContext context, ColorScheme scheme) {
    if (busy) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (icon != null) {
      return Container(
        color: scheme.surfaceContainerHighest,
        child: Icon(icon, color: scheme.primary),
      );
    }
    final path = thumbPath;
    if (path != null && link != null) {
      return FutureBuilder<String?>(
        future: link!(path),
        builder: (context, snap) {
          final url = snap.data;
          if (url == null) {
            return Container(color: scheme.surfaceContainerHighest);
          }
          return Image.network(url, fit: BoxFit.cover, cacheWidth: 220,
              errorBuilder: (_, _, _) =>
                  Container(color: scheme.surfaceContainerHighest));
        },
      );
    }
    return Container(
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.chat_bubble_outline, color: scheme.primary, size: 26),
    );
  }
}

/// Full-screen walk through one person's stories, oldest first.
class _StoryViewer extends StatefulWidget {
  const _StoryViewer({
    required this.stories,
    required this.mine,
    required this.authorName,
    required this.link,
    this.onSeen,
    this.onDelete,
    this.onReply,
  });

  final List<Map<String, dynamic>> stories;
  final bool mine;
  final String authorName;
  final Future<String?> Function(String path) link;
  final Future<void> Function(String id)? onSeen;
  final Future<void> Function(Map<String, dynamic> story)? onDelete;
  final VoidCallback? onReply;

  @override
  State<_StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<_StoryViewer> {
  late final PageController _pages = PageController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _seen(0);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _seen(int i) {
    final onSeen = widget.onSeen;
    if (onSeen == null || i >= widget.stories.length) return;
    final story = widget.stories[i];
    if (story['seen_at'] == null) unawaited(onSeen(story['id'] as String));
  }

  void _next() {
    if (_index < widget.stories.length - 1) {
      _pages.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            GestureDetector(
              onTapUp: (details) {
                final width = MediaQuery.sizeOf(context).width;
                if (details.globalPosition.dx < width * 0.3 && _index > 0) {
                  _pages.previousPage(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  );
                } else {
                  _next();
                }
              },
              child: PageView.builder(
                controller: _pages,
                itemCount: widget.stories.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  _seen(i);
                },
                itemBuilder: (_, i) => _StoryPage(
                  story: widget.stories[i],
                  link: widget.link,
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  for (var i = 0; i < widget.stories.length; i++)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: i <= _index
                              ? Colors.white
                              : Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              top: 20,
              left: 16,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.authorName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.onDelete != null)
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.white),
                      onPressed: _confirmDelete,
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (widget.onReply != null)
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: OutlinedButton.icon(
                  onPressed: widget.onReply,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.reply),
                  label: Text(tr(context, uz: 'Javob yozish', en: 'Reply')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        content: Text(tr(dialog,
            uz: 'Bu storisni o\u2018chirasizmi?',
            en: 'Delete this story?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr(dialog, uz: 'Bekor', en: 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr(dialog, uz: 'O\u2018chirish', en: 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await widget.onDelete?.call(widget.stories[_index]);
    if (mounted) Navigator.of(context).pop();
  }
}

class _StoryPage extends StatelessWidget {
  const _StoryPage({required this.story, required this.link});

  final Map<String, dynamic> story;
  final Future<String?> Function(String path) link;

  @override
  Widget build(BuildContext context) {
    final path = story['image_url'] as String?;
    final caption = (story['caption'] as String?)?.trim() ?? '';
    return Stack(
      fit: StackFit.expand,
      children: [
        if (path != null)
          FutureBuilder<String?>(
            future: link(path),
            builder: (context, snap) {
              final url = snap.data;
              if (url == null) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }
              return Center(
                child: Image.network(url, fit: BoxFit.contain, cacheWidth: 1080,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image,
                        color: Colors.white38, size: 48)),
              );
            },
          )
        else
          Container(color: const Color(0xFF1B1030)),
        if (caption.isNotEmpty)
          Align(
            alignment: path == null ? Alignment.center : Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 90),
              decoration: path == null
                  ? null
                  : const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.center,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: path == null ? 24 : 18,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pick a photo and/or write a few words, then post.
class _StoryComposer extends StatefulWidget {
  const _StoryComposer({required this.pickPhoto});

  final PhotoPicker pickPhoto;

  @override
  State<_StoryComposer> createState() => _StoryComposerState();
}

class _StoryComposerState extends State<_StoryComposer> {
  static const _maxCaption = 200;
  final TextEditingController _caption = TextEditingController();
  NewPhoto? _photo;
  bool _choosing = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_choosing) return;
    setState(() => _choosing = true);
    try {
      final photo = await widget.pickPhoto(
        context,
        maxSize: 1600,
        quality: 82,
      );
      if (photo != null && mounted) setState(() => _photo = photo);
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasContent =
        _photo != null || _caption.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(context, uz: 'Storis qo\u2018shish', en: 'Add a story'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            tr(context,
                uz: '24 soatdan keyin yo\u2018qoladi, faqat juftingiz ko\u2018radi.',
                en: 'Gone after 24 hours, only your partner sees it.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          _PhotoSlot(photo: _photo, choosing: _choosing, onPick: _pick,
              onClear: () => setState(() => _photo = null)),
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            maxLength: _maxCaption,
            maxLines: 3,
            minLines: 1,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: tr(context,
                  uz: 'Bir-ikki og\u2018iz so\u2018z\u2026',
                  en: 'A few words\u2026'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: hasContent
                ? () => Navigator.of(context).pop(
                      NewStory(photo: _photo, caption: _caption.text),
                    )
                : null,
            child: Text(tr(context, uz: 'Joylash', en: 'Share')),
          ),
        ],
      ),
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({
    required this.photo,
    required this.choosing,
    required this.onPick,
    required this.onClear,
  });

  final NewPhoto? photo;
  final bool choosing;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = photo?.bytes;
    return AspectRatio(
      aspectRatio: 16 / 10,
      child: InkWell(
        onTap: choosing ? null : onPick,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: choosing
              ? const Center(child: CircularProgressIndicator())
              : bytes == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined,
                            color: scheme.primary, size: 30),
                        const SizedBox(height: 8),
                        Text(tr(context,
                            uz: 'Rasm (ixtiyoriy)', en: 'Photo (optional)')),
                      ],
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(bytes, fit: BoxFit.cover, cacheWidth: 800),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: CircleAvatar(
                            backgroundColor: Colors.black54,
                            radius: 16,
                            child: IconButton(
                              icon: const Icon(Icons.close,
                                  color: Colors.white, size: 18),
                              onPressed: onClear,
                            ),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
