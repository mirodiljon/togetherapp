import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/couple_changes.dart';
import '../../core/localization.dart';
import '../../core/media_files.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_loading.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/photo_app_bar.dart';

/// Shared private photo memories for the pair.
///
/// Database contract (see supabase/migrations):
/// * `memories.image_url` holds a storage PATH in the private `memories`
///   bucket (never a public URL): `<couple_id>/<user_id>_<digits>.<ext>`.
/// * Only the owner may change `is_favorite` (RLS).
/// * Pictures are shown through short-lived signed URLs.
class TogetherV3Memories extends StatefulWidget {
  final VoidCallback onBack;
  final String coupleId;
  final String currentUserId;
  final String partnerId;
  final String partnerName;
  final List<Map<String, dynamic>> initialMemories;

  const TogetherV3Memories({
    super.key,
    required this.onBack,
    required this.coupleId,
    required this.currentUserId,
    required this.partnerId,
    required this.partnerName,
    this.initialMemories = const [],
  });

  @override
  State<TogetherV3Memories> createState() => _TogetherV3MemoriesState();
}

enum _MemoryFilter { all, favorites }

class _TogetherV3MemoriesState extends State<TogetherV3Memories> {
  static const _bucket = 'memories';
  static const _pageSize = 60;
  static const _maxCaptionLength = 200;

  final SupabaseClient _supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _searchController = TextEditingController();
  final Map<String, _SignedUrl> _signedUrls = {};

  List<Map<String, dynamic>> _memories = [];

  /// Grows while the person scrolls down.
  int _loadLimit = _pageSize;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loading = true;
  Object? _error;
  bool _uploading = false;
  _MemoryFilter _filter = _MemoryFilter.all;
  String _search = '';
  RealtimeChannel? _channel;
  Timer? _reloadDebounce;

  bool get _hasCouple =>
      widget.coupleId.isNotEmpty && widget.currentUserId.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _memories = List.from(widget.initialMemories);
    if (!_hasCouple) {
      _loading = false;
      return;
    }
    unawaited(_loadMemories());
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) unawaited(_supabase.removeChannel(channel));
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMemories({bool showSpinner = true}) async {
    if (!_hasCouple) return;
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final limit = _loadLimit;
    try {
      final rows = await _supabase
          .from('memories')
          .select()
          .eq('couple_id', widget.coupleId)
          .order('memory_date', ascending: false)
          .order('created_at', ascending: false)
          .limit(limit);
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

  void _subscribeRealtime() {
    _channel = _supabase
        .channel('v3_memories_${widget.coupleId}')
        .onCoupleChanges(
          table: 'memories',
          coupleId: widget.coupleId,
          onStored: (_) => _reloadSoon(),
          onDeleted: (key) {
            if (_memories.any((memory) => memory['id'] == key['id'])) {
              _reloadSoon();
            }
          },
        )
        .subscribe();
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
      return await _supabase.storage.from(_bucket).createSignedUrl(path, 3600);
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
      final updated = await _supabase
          .from('memories')
          .update({'is_favorite': next})
          .eq('id', id)
          .select('id');
      if (updated.isEmpty) throw StateError('Memory was not updated.');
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
      // Delete the row first: a row without a file would show as broken.
      final deleted = await _supabase
          .from('memories')
          .delete()
          .eq('id', id)
          .select('id');
      if (deleted.isEmpty) throw StateError('Memory was not deleted.');
      final path = _pathOf(memory);
      if (path.isNotEmpty) {
        try {
          await _supabase.storage.from(_bucket).remove([path]);
        } catch (_) {
          // The row is gone; a leftover file is cleaned up server-side.
        }
      }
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

  Future<void> _uploadMemory() async {
    if (!_hasCouple || _uploading) return;

    XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
    } catch (error) {
      debugPrint('Opening gallery failed: $error');
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Galereyani ochib bo‘lmadi.',
            en: 'Could not open the gallery.',
          ),
        );
      }
      return;
    }
    if (file == null || !mounted) return;

    final details = await showDialog<_NewMemoryDetails>(
      context: context,
      builder: (_) => const _NewMemoryDialog(maxCaption: _maxCaptionLength),
    );
    if (details == null || !mounted) return;

    final target = coupleMediaTarget(
      coupleId: widget.coupleId,
      userId: widget.currentUserId,
      fileName: file.name,
      now: DateTime.now(),
    );
    final path = target.path;

    setState(() => _uploading = true);
    var uploaded = false;
    try {
      final bytes = await file.readAsBytes();
      await _supabase.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: target.contentType),
          );
      uploaded = true;

      final caption = details.caption.trim();
      await _supabase.from('memories').insert({
        'couple_id': widget.coupleId,
        'user_id': widget.currentUserId,
        'image_url': path,
        'caption': caption.isEmpty ? null : caption,
        'memory_date': details.date.toUtc().toIso8601String(),
      });
      await _loadMemories(showSpinner: false);
    } catch (error) {
      debugPrint('Uploading memory failed: $error');
      if (uploaded) {
        // Do not leave an orphan file if saving the row failed.
        try {
          await _supabase.storage.from(_bucket).remove([path]);
        } catch (_) {}
      }
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Xotira yuklanmadi. Qayta urinib ko‘ring.',
            en: 'The memory was not uploaded. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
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
            if (_hasCouple)
              IconButton(
                tooltip: tr(context, uz: 'Rasm qo‘shish', en: 'Add photo'),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                onPressed: _uploading ? null : _uploadMemory,
              ),
          ],
          bottom: _uploading
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(3),
                  child: LinearProgressIndicator(minHeight: 3),
                )
              : null,
        ),
        body: _buildBody(cols),
      ),
    );
  }

  Widget _buildBody(int cols) {
    if (!_hasCouple) {
      return EmptyStateWidget(
        title: tr(context, uz: 'Avval juftingizni ulang', en: 'Pair first'),
        subtitle: tr(
          context,
          uz: 'Umumiy xotiralar juftlik ulangandan keyin ochiladi.',
          en: 'Shared memories open after you pair with your partner.',
        ),
      );
    }
    if (_loading) return const Center(child: GlassLoadingIndicator());
    final error = _error;
    if (_memories.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadMemories(showSpinner: false),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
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
                        onAction: _uploadMemory,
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
                child: Row(
                  children: [
                    _FilterChip(
                      label: tr(context, uz: 'Hammasi', en: 'All'),
                      selected: _filter == _MemoryFilter.all,
                      onTap: () => setState(() => _filter = _MemoryFilter.all),
                    ),
                    const SizedBox(width: 8),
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
              child: SizedBox(
                height: 96,
                child: _loadingMore
                    ? const Center(child: CircularProgressIndicator())
                    : null,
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
  const _NewMemoryDialog({required this.maxCaption});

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
      title: Text(tr(context, uz: 'Yangi xotira', en: 'New memory')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
      body: Column(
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
                      style: const TextStyle(color: Colors.white, fontSize: 18),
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
