import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/photo_picker.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_loading.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/photo_app_bar.dart';
import 'memories_api.dart';

/// Shared private photo memories for the pair.
///
/// Database contract (see supabase/migrations):
/// * `memories.image_url` holds a storage PATH in the private `memories`
///   bucket (never a public URL): `<couple_id>/<user_id>_<digits>.<ext>`.
/// * Only the owner may change `is_favorite` (RLS).
/// * Pictures are shown through short-lived signed URLs.
class TogetherV3Memories extends StatefulWidget {
  final VoidCallback onBack;
  final MemoriesApi api;
  final String currentUserId;
  final String partnerName;
  final PhotoPicker pickPhoto;

  const TogetherV3Memories({
    super.key,
    required this.onBack,
    required this.api,
    required this.currentUserId,
    required this.partnerName,
    this.pickPhoto = pickPhotoFromPhone,
  });

  @override
  State<TogetherV3Memories> createState() => _TogetherV3MemoriesState();
}

enum _MemoryFilter { all, favorites }

class _TogetherV3MemoriesState extends State<TogetherV3Memories> {
  static const _pageSize = 60;
  static const _maxCaptionLength = 200;

  late final MemoriesApi _api = widget.api;
  final TextEditingController _searchController = TextEditingController();
  final Map<String, _SignedUrl> _signedUrls = {};

  List<Map<String, dynamic>> _memories = [];

  /// Grows while the person scrolls down.
  int _loadLimit = _pageSize;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loading = true;
  Object? _error;
  bool _choosing = false;
  bool _uploading = false;

  /// A memory that did not get through, kept with its photo and caption.
  NewMemory? _unsent;
  Object? _unsentReason;
  _MemoryFilter _filter = _MemoryFilter.all;
  String _search = '';
  void Function()? _stopListening;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMemories());
    _stopListening = _api.listen(
      onStored: _reloadSoon,
      onDeleted: (id) {
        if (_memories.any((memory) => memory['id'] == id)) _reloadSoon();
      },
    );
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _stopListening?.call();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMemories({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final limit = _loadLimit;
    try {
      final rows = await _api.newest(limit);
      if (!mounted) return;
      setState(() {
        _memories = rows.map((row) => Map<String, dynamic>.from(row)).toList();
        _hasMore = rows.length == limit;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      debugPrint('Loading memories failed: $error');
      if (!mounted) return;
      // Memories that are already on the screen stay there.
      if (_memories.isNotEmpty) _showMessage(friendlyError(context, error));
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    _loadLimit = _memories.length + _pageSize;
    await _loadMemories(showSpinner: false);
    if (mounted) setState(() => _loadingMore = false);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.extentAfter < 600 && _error == null) {
      unawaited(_loadMore());
    }
    return false;
  }

  /// Several changes can arrive at once; reload only once, quietly.
  void _reloadSoon() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(_loadMemories(showSpinner: false)),
    );
  }

  List<Map<String, dynamic>> get _filtered {
    var list = _memories;
    if (_filter == _MemoryFilter.favorites) {
      list = list.where((m) => m['is_favorite'] == true).toList();
    }
    final query = _search.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list
          .where(
            (m) =>
                (m['caption'] ?? '').toString().toLowerCase().contains(query),
          )
          .toList();
    }
    return list;
  }

  String _pathOf(Map<String, dynamic> memory) =>
      memory['image_url']?.toString() ?? '';

  bool _isOwner(Map<String, dynamic> memory) =>
      memory['user_id']?.toString() == widget.currentUserId;

  /// Signed URLs expire after one hour; cache them for 55 minutes so a
  /// rebuild (for example while typing in search) does not request them again.
  Future<String?> _signedUrl(String path) {
    if (path.isEmpty) return Future.value(null);
    final now = DateTime.now();
    final cached = _signedUrls[path];
    if (cached != null && cached.expiresAt.isAfter(now)) return cached.url;
    final future = _createSignedUrl(path);
    _signedUrls[path] = _SignedUrl(
      url: future,
      expiresAt: now.add(const Duration(minutes: 55)),
    );
    return future;
  }

  Future<String?> _createSignedUrl(String path) async {
    try {
      return await _api.photoLink(path);
    } catch (error) {
      debugPrint('Signed URL failed: $error');
      _signedUrls.remove(path); // Try again on the next build.
      return null;
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleFavorite(Map<String, dynamic> memory) async {
    // The database lets only the owner change the favorite flag.
    if (!_isOwner(memory)) return;
    final id = memory['id']?.toString();
    if (id == null) return;
    final next = memory['is_favorite'] != true;
    try {
      await _api.setFavorite(id, next);
      if (!mounted) return;
      setState(() {
        final index = _memories.indexWhere((m) => m['id']?.toString() == id);
        if (index != -1) {
          _memories[index] = {..._memories[index], 'is_favorite': next};
        }
      });
    } catch (error) {
      debugPrint('Toggling favorite failed: $error');
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Sevimlilarni saqlab bo‘lmadi.',
            en: 'Could not update favorites.',
          ),
        );
      }
    }
  }

  Future<void> _deleteMemory(Map<String, dynamic> memory) async {
    if (!_isOwner(memory)) return;
    final id = memory['id']?.toString();
    if (id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          tr(context, uz: 'Xotirani o‘chirasizmi?', en: 'Delete memory?'),
        ),
        content: Text(
          tr(
            context,
            uz: 'Bu rasm ikkalangiz uchun ham o‘chiriladi. Qaytarib bo‘lmaydi.',
            en: 'This photo will be deleted for both of you. It cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(context, uz: 'O‘chirish', en: 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _api.delete(id, _pathOf(memory));
      if (!mounted) return;
      setState(() => _memories.removeWhere((m) => m['id']?.toString() == id));
    } catch (error) {
      debugPrint('Deleting memory failed: $error');
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Xotirani o‘chirib bo‘lmadi.',
            en: 'Could not delete the memory.',
          ),
        );
      }
    }
  }

  Future<void> _addMemory() async {
    if (_choosing || _uploading || _unsent != null) return;
    _choosing = true;
    try {
      final photo = await widget.pickPhoto(context, maxSize: 2048, quality: 85);
      if (photo == null || !mounted) return;
      final details = await showDialog<_NewMemoryDetails>(
        context: context,
        builder: (_) =>
            _NewMemoryDialog(photo: photo, maxCaption: _maxCaptionLength),
      );
      if (details == null || !mounted) return;
      await _send(
        NewMemory(photo: photo, caption: details.caption, date: details.date),
      );
    } finally {
      _choosing = false;
    }
  }

  Future<void> _send(NewMemory memory) async {
    setState(() {
      _unsent = memory;
      _unsentReason = null;
      _uploading = true;
    });
    try {
      await _api.add(memory);
      if (!mounted) return;
      setState(() => _unsent = null);
      await _loadMemories(showSpinner: false);
    } catch (error) {
      debugPrint('Uploading memory failed: $error');
      _unsentReason = error;
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _giveUp(NewMemory memory) {
    setState(() => _unsent = null);
    unawaited(_api.giveUp(memory));
  }

  Widget _unsentCard(BuildContext context) {
    final memory = _unsent!;
    final reason = _unsentReason;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    memory.photo.bytes,
                    width: 52,
                    height: 52,
                    cacheWidth: 160,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.image_outlined, size: 40),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          context,
                          uz: 'Rasm hali yuklanmadi',
                          en: 'The photo isn’t uploaded yet',
                        ),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (reason != null)
                        Text(
                          friendlyError(context, reason),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _giveUp(memory),
                  child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
                ),
                TextButton(
                  onPressed: () => _send(memory),
                  child: Text(
                    tr(context, uz: 'Qayta yuklash', en: 'Upload again'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openDetails(Map<String, dynamic> memory) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _MemoryDetailsScreen(
          memory: memory,
          signedUrlFuture: _signedUrl(_pathOf(memory)),
          authorName: _isOwner(memory)
              ? tr(context, uz: 'Siz', en: 'You')
              : widget.partnerName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 900
        ? 4
        : width >= 600
        ? 3
        : 2;

    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(
            tr(context, uz: 'Xotiralar', en: 'Memories'),
            style: TogetherTypography.headlineMedium,
          ),
          leading: IconButton(
            tooltip: tr(context, uz: 'Orqaga', en: 'Back'),
            icon: const Icon(Icons.arrow_back),
            onPressed: widget.onBack,
          ),
          actions: [
            IconButton(
              tooltip: tr(context, uz: 'Rasm qo‘shish', en: 'Add photo'),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: _uploading || _unsent != null ? null : _addMemory,
            ),
          ],
          bottom: _uploading
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(3),
                  child: LinearProgressIndicator(minHeight: 3),
                )
              : null,
        ),
        body: Column(
          children: [
            if (_unsent != null && !_uploading) _unsentCard(context),
            Expanded(child: _buildBody(cols)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(int cols) {
    if (_loading) return const Center(child: GlassLoadingIndicator());
    final error = _error;
    if (_memories.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadMemories(showSpinner: false),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: MediaQuery.paddingOf(context),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(
                  0,
                  constraints.maxHeight -
                      MediaQuery.paddingOf(context).vertical,
                ),
              ),
              child: Center(
                child: error != null
                    ? EmptyStateWidget(
                        icon: const Icon(Icons.cloud_off_rounded, size: 40),
                        title: tr(
                          context,
                          uz: 'Xotiralar yuklanmadi',
                          en: 'Memories didn’t load',
                        ),
                        subtitle: friendlyError(context, error),
                        actionLabel: tr(
                          context,
                          uz: 'Qayta urinish',
                          en: 'Try again',
                        ),
                        onAction: _loadMemories,
                      )
                    : EmptyStateWidget(
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 40,
                        ),
                        title: tr(
                          context,
                          uz: 'Hali xotira yo‘q',
                          en: 'No memories yet',
                        ),
                        subtitle: tr(
                          context,
                          uz: 'Birinchi umumiy rasmingizni qo‘shing.',
                          en: 'Add your first shared photo.',
                        ),
                        actionLabel: tr(
                          context,
                          uz: 'Rasm qo‘shish',
                          en: 'Add photo',
                        ),
                        onAction: _unsent == null ? _addMemory : null,
                      ),
              ),
            ),
          ),
        ),
      );
    }

    final filtered = _filtered;
    return RefreshIndicator(
      onRefresh: () => _loadMemories(showSpinner: false),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _FeaturedMemoryCard(
                memory: _memories.first,
                signedUrlFuture: _signedUrl(_pathOf(_memories.first)),
                onTap: () => _openDetails(_memories.first),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    labelText: tr(
                      context,
                      uz: 'Izoh bo‘yicha qidirish',
                      en: 'Search captions',
                    ),
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _search = value),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    _FilterChip(
                      label: tr(context, uz: 'Hammasi', en: 'All'),
                      selected: _filter == _MemoryFilter.all,
                      onTap: () => setState(() => _filter = _MemoryFilter.all),
                    ),
                    _FilterChip(
                      label: tr(context, uz: 'Sevimlilar', en: 'Favorites'),
                      selected: _filter == _MemoryFilter.favorites,
                      onTap: () =>
                          setState(() => _filter = _MemoryFilter.favorites),
                    ),
                  ],
                ),
              ),
            ),
            if (filtered.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      tr(
                        context,
                        uz: 'Mos xotira topilmadi.',
                        en: 'No matching memories.',
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(12),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final memory = filtered[i];
                    return _V3MemoryCard(
                      key: ValueKey(memory['id']),
                      memory: memory,
                      signedUrlFuture: _signedUrl(_pathOf(memory)),
                      onTap: () => _openDetails(memory),
                      onFavorite: () => _toggleFavorite(memory),
                      onDelete: () => _deleteMemory(memory),
                      isOwner: _isOwner(memory),
                    );
                  }, childCount: filtered.length),
                ),
              ),
            SliverToBoxAdapter(
              child: Container(
                height: 72 + MediaQuery.paddingOf(context).bottom,
                padding: const EdgeInsets.only(top: 16),
                alignment: Alignment.topCenter,
                child: _loadingMore ? const CircularProgressIndicator() : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignedUrl {
  const _SignedUrl({required this.url, required this.expiresAt});

  final Future<String?> url;
  final DateTime expiresAt;
}

class _NewMemoryDetails {
  const _NewMemoryDetails({required this.caption, required this.date});

  final String caption;
  final DateTime date;
}

/// Asks for a caption and a date. Owns its TextEditingController so it is
/// disposed correctly when the dialog closes.
class _NewMemoryDialog extends StatefulWidget {
  const _NewMemoryDialog({required this.photo, required this.maxCaption});

  final NewPhoto photo;
  final int maxCaption;

  @override
  State<_NewMemoryDialog> createState() => _NewMemoryDialogState();
}

class _NewMemoryDialogState extends State<_NewMemoryDialog> {
  final _captionController = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // With the keyboard open, a small phone has no room for all of it.
      scrollable: true,
      title: Text(tr(context, uz: 'Yangi xotira', en: 'New memory')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(
              widget.photo.bytes,
              height: 160,
              width: double.infinity,
              cacheWidth: 800,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(
                height: 80,
                child: Center(child: Icon(Icons.image_outlined, size: 40)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _captionController,
            maxLength: widget.maxCaption,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: tr(context, uz: 'Izoh', en: 'Caption'),
            ),
          ),
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event_outlined),
            label: Text(DateFormat('dd.MM.yyyy').format(_date)),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            _NewMemoryDetails(caption: _captionController.text, date: _date),
          ),
          child: Text(tr(context, uz: 'Yuklash', en: 'Upload')),
        ),
      ],
    );
  }
}

class _MemoryImage extends StatelessWidget {
  const _MemoryImage({
    required this.signedUrlFuture,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
  });

  final Future<String?> signedUrlFuture;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: signedUrlFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return SizedBox(
            width: width,
            height: height,
            child: const Center(child: GlassLoadingIndicator()),
          );
        }
        final url = snapshot.data;
        if (url == null) {
          return SizedBox(
            width: width,
            height: height,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          );
        }
        return Image.network(
          url,
          fit: fit,
          width: width,
          height: height,
          // Decode smaller images to keep memory use low on small phones.
          cacheWidth: cacheWidth,
          errorBuilder: (context, error, stackTrace) => SizedBox(
            width: width,
            height: height,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          ),
        );
      },
    );
  }
}

/// What a screen reader says for a photo.
String _photoLabel(BuildContext context, Map<String, dynamic> memory) {
  final caption = memory['caption']?.toString() ?? '';
  final photo = tr(context, uz: 'Rasm', en: 'Photo');
  return caption.isEmpty ? photo : '$photo: $caption';
}

class _FeaturedMemoryCard extends StatelessWidget {
  final Map<String, dynamic> memory;
  final Future<String?> signedUrlFuture;
  final VoidCallback onTap;

  const _FeaturedMemoryCard({
    required this.memory,
    required this.signedUrlFuture,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final caption = memory['caption']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Semantics(
        button: true,
        label: _photoLabel(context, memory),
        child: GestureDetector(
          onTap: onTap,
          child: GlassCard(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  _MemoryImage(
                    signedUrlFuture: signedUrlFuture,
                    width: double.infinity,
                    height: 220,
                    cacheWidth: 1080,
                  ),
                  if (caption.isNotEmpty)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black54, Colors.transparent],
                          ),
                        ),
                        child: ExcludeSemantics(
                          child: Text(
                            caption,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3MemoryCard extends StatelessWidget {
  final Map<String, dynamic> memory;
  final Future<String?> signedUrlFuture;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onDelete;
  final bool isOwner;

  const _V3MemoryCard({
    super.key,
    required this.memory,
    required this.signedUrlFuture,
    required this.onTap,
    required this.onFavorite,
    required this.onDelete,
    required this.isOwner,
  });

  @override
  Widget build(BuildContext context) {
    final favorite = memory['is_favorite'] == true;
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              button: true,
              label: _photoLabel(context, memory),
              onTap: onTap,
              child: _MemoryImage(
                signedUrlFuture: signedUrlFuture,
                cacheWidth: 480,
              ),
            ),
            Positioned(
              top: 2,
              right: 2,
              // The shade keeps the icons visible on a bright photo.
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Only the owner can change the favorite flag (RLS);
                    // the partner just sees it.
                    if (isOwner)
                      IconButton(
                        tooltip: favorite
                            ? tr(
                                context,
                                uz: 'Sevimlilardan olish',
                                en: 'Remove from favorites',
                              )
                            : tr(
                                context,
                                uz: 'Sevimlilarga qo‘shish',
                                en: 'Add to favorites',
                              ),
                        icon: Icon(
                          favorite ? Icons.favorite : Icons.favorite_border,
                          color: const Color(0xFFFF8A9A),
                        ),
                        onPressed: onFavorite,
                      )
                    else if (favorite)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.favorite, color: Color(0xFFFF8A9A)),
                      ),
                    if (isOwner)
                      IconButton(
                        tooltip: tr(context, uz: 'O‘chirish', en: 'Delete'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.white,
                        ),
                        onPressed: onDelete,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemoryDetailsScreen extends StatelessWidget {
  final Map<String, dynamic> memory;
  final Future<String?> signedUrlFuture;
  final String authorName;

  const _MemoryDetailsScreen({
    required this.memory,
    required this.signedUrlFuture,
    required this.authorName,
  });

  @override
  Widget build(BuildContext context) {
    final caption = memory['caption']?.toString() ?? '';
    final date = DateTime.tryParse(memory['memory_date']?.toString() ?? '')
        ?.toLocal();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: PhotoAppBar(title: caption),
      body: PhotoBody(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: _MemoryImage(
                    signedUrlFuture: signedUrlFuture,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption.isNotEmpty)
                      Text(
                        caption,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                        ),
                      ),
                    if (date != null)
                      Text(
                        DateFormat('dd.MM.yyyy').format(date),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    Text(
                      tr(context, uz: 'Qo‘shgan: ', en: 'Added by: ') +
                          authorName,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: TogetherColors.primary.withValues(alpha: 0.25),
      onSelected: (_) => onTap(),
    );
  }
}
