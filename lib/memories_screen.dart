import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/localization.dart';
import 'core/responsive_layout.dart';
import 'core/theme/together_colors.dart';
import 'pairing_screen.dart';

class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({super.key});

  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  final supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();

  static const Color purple = TogetherColors.primary;
  Color get darkText => Theme.of(context).colorScheme.onSurface;
  Color get lightBg => Theme.of(context).scaffoldBackgroundColor;

  bool _loading = true;
  bool _isPaired = false;
  String? _coupleId;

  List<Map<String, dynamic>> _memories = [];
  bool _filterFavoritesOnly = false;
  bool _uploading = false;
  String? _tableMissingError;
  String? _loadError;
  RealtimeChannel? _memoriesChannel;
  final Map<String, ({String url, DateTime expiresAt})> _signedMemoryUrls = {};

  @override
  void initState() {
    super.initState();
    _initMemories();
  }

  @override
  void dispose() {
    _memoriesChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _initMemories() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      // 1. Try atomic RPC get_my_pairing_info
      try {
        final pairInfo = await supabase.rpc('get_my_pairing_info');
        if (pairInfo is Map && pairInfo['is_paired'] == true) {
          final coupleId = pairInfo['couple_id']?.toString();

          if (coupleId != null && mounted) {
            setState(() {
              _isPaired = true;
              _coupleId = coupleId;
            });
            await _loadMemories();
            _subscribeToRealtime();
            return;
          }
        }
      } catch (_) {
        // Fallback to table queries below
      }

      // 2. Direct table fallback
      final membership = await supabase
          .from('couple_members')
          .select('couple_id')
          .eq('user_id', user.id)
          .maybeSingle();

      if (membership != null && membership['couple_id'] != null) {
        final coupleId = membership['couple_id'].toString();

        if (mounted) {
          setState(() {
            _isPaired = true;
            _coupleId = coupleId;
          });
        }

        await _loadMemories();
        _subscribeToRealtime();
      } else {
        if (mounted) {
          setState(() {
            _isPaired = false;
            _coupleId = null;
          });
        }
      }
    } catch (e) {
      debugPrint('Error initializing memories: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMemories() async {
    if (_coupleId == null) return;
    try {
      final data = await supabase
          .from('memories')
          .select()
          .eq('couple_id', _coupleId!)
          .order('memory_date', ascending: false);

      final memories = await Future.wait(
        List<Map<String, dynamic>>.from(data).map((memory) async {
          final path = _memoryStoragePath(
            memory['image_url']?.toString() ?? '',
          );
          final signedUrl = await _resolveMemoryUrl(path);
          return {...memory, 'storage_path': path, 'image_url': signedUrl};
        }),
      );

      if (mounted) {
        setState(() {
          _memories = memories;
          _tableMissingError = null;
          _loadError = null;
        });
      }
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST205' ||
          e.message.contains('relation "public.memories" does not exist')) {
        if (mounted) {
          setState(() {
            _tableMissingError =
                'Xotiralar jadvali Supabaseâ€™da topilmadi. '
                'supabase_memories_schema.sql sxemasini qoâ€˜llang.';
            _loadError = null;
          });
        }
      } else if (mounted) {
        setState(
          () => _loadError = 'Xotiralarni yuklab boâ€˜lmadi: ${e.message}',
        );
      }
    } catch (e) {
      debugPrint('Error loading memories: $e');
      if (mounted) {
        setState(() => _loadError = 'Xotira rasmlarini ochib boâ€˜lmadi: $e');
      }
    }
  }

  String _memoryStoragePath(String reference) {
    const publicPath = '/storage/v1/object/public/memories/';
    final pathStart = reference.indexOf(publicPath);
    if (pathStart >= 0) {
      return reference.substring(pathStart + publicPath.length);
    }
    return reference;
  }

  Future<String> _resolveMemoryUrl(String path) async {
    final cached = _signedMemoryUrls[path];
    if (cached != null &&
        cached.expiresAt.isAfter(
          DateTime.now().add(const Duration(minutes: 1)),
        )) {
      return cached.url;
    }

    final url = await supabase.storage
        .from('memories')
        .createSignedUrl(path, 3600);
    _signedMemoryUrls[path] = (
      url: url,
      expiresAt: DateTime.now().add(const Duration(minutes: 59)),
    );
    return url;
  }

  void _subscribeToRealtime() {
    if (_coupleId == null) return;
    _memoriesChannel?.unsubscribe();

    _memoriesChannel = supabase.channel('memories_room_$_coupleId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'memories',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'couple_id',
          value: _coupleId!,
        ),
        callback: (payload) {
          if (mounted) unawaited(_loadMemories());
        },
      )
      ..subscribe();
  }

  Future<void> _pickAndUploadMemory() async {
    final user = supabase.auth.currentUser;
    if (user == null || _coupleId == null) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 18),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFF0EAFE),
                  child: Icon(Icons.photo_library_rounded, color: purple),
                ),
                title: Text(
                  tr(
                    context,
                    uz: 'Galereyadan tanlash',
                    en: 'Choose from gallery',
                  ),
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFCEBF1),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    color: Color(0xFFE99AB8),
                  ),
                ),
                title: Text(
                  tr(context, uz: 'Kameraga suratga olish', en: 'Take a photo'),
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;

    final image = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (image == null) return;

    if (!mounted) return;

    // Show dialog for caption and memory date
    final memoryData = await _showAddMemoryDialog();
    if (memoryData == null) return;

    setState(() => _uploading = true);

    try {
      final bytes = await image.readAsBytes();
      final ext = image.name.split('.').last.toLowerCase();
      final filename =
          '${user.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final path = '$_coupleId/$filename';

      await supabase.storage
          .from('memories')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
          );

      await supabase.from('memories').insert({
        'couple_id': _coupleId,
        'user_id': user.id,
        'image_url': path,
        'caption': memoryData['caption'],
        'memory_date': DateFormat('yyyy-MM-dd').format(memoryData['date']),
        'is_favorite': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                uz: 'Xotira muvaffaqiyatli saqlandi! âœ¨',
                en: 'Memory saved! âœ¨',
              ),
            ),
            backgroundColor: purple,
          ),
        );
      }
      await _loadMemories();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Xotirani saqlashda xatolik: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<Map<String, dynamic>?> _showAddMemoryDialog() async {
    final captionCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();

    try {
      return await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Yangi xotira',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(ctx).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: captionCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Ushbu lahza haqida nimadir yozing...',
                    hintStyle: TextStyle(
                      color: Theme.of(ctx).colorScheme.onSurface
                          .withValues(alpha: 0.5),
                      fontSize: 14,
                    ),
                    filled: true,
                    fillColor: Theme.of(ctx).colorScheme.surfaceContainerLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: Theme.of(ctx).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sana:',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(ctx).colorScheme.onSurface,
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: purple,
                      ),
                      label: Text(
                        DateFormat('dd.MM.yyyy').format(selectedDate),
                        style: TextStyle(
                          color: purple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedDate = picked);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx, {
                      'caption': captionCtrl.text.trim().isEmpty
                          ? null
                          : captionCtrl.text.trim(),
                      'date': selectedDate,
                    });
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: purple,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text(
                    'Saqlash',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      captionCtrl.dispose();
    }
  }

  Future<void> _toggleFavorite(Map<String, dynamic> memory) async {
    final id = memory['id'];
    final currentFav = memory['is_favorite'] == true;
    final newFav = !currentFav;

    setState(() {
      memory['is_favorite'] = newFav;
    });

    try {
      await supabase
          .from('memories')
          .update({'is_favorite': newFav})
          .eq('id', id);
    } catch (e) {
      if (mounted) {
        setState(() => memory['is_favorite'] = currentFav);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Xatolik: $e')));
      }
    }
  }

  Future<void> _deleteMemory(String memoryId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(tr(context, uz: 'Xotirani oâ€˜chirish', en: 'Delete memory')),
        content: const Text(
          'Ushbu xotirani butunlay oâ€˜chirib tashlamoqchimisiz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(context, uz: 'Oâ€˜chirish', en: 'Delete')),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await supabase.from('memories').delete().eq('id', memoryId);
        setState(() {
          _memories.removeWhere((m) => m['id'] == memoryId);
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr(context, uz: 'Xotira oâ€˜chirildi', en: 'Memory deleted'),
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Oâ€˜chirishda xatolik: $e')));
        }
      }
    }
  }

  void _openFullScreenViewer(Map<String, dynamic> memory) {
    final storagePath =
        memory['storage_path']?.toString() ??
        _memoryStoragePath(memory['image_url']?.toString() ?? '');
    unawaited(_openFullScreenViewerWithFreshUrl(memory, storagePath));
  }

  Future<void> _openFullScreenViewerWithFreshUrl(
    Map<String, dynamic> memory,
    String storagePath,
  ) async {
    try {
      final imageUrl = await _resolveMemoryUrl(storagePath);
      if (!mounted) return;
      final viewerMemory = {...memory, 'image_url': imageUrl};
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FullScreenMemoryViewer(
            memory: viewerMemory,
            onToggleFavorite: () => _toggleFavorite(memory),
            onDelete: () async {
              Navigator.pop(context);
              await _deleteMemory(memory['id']);
            },
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Xotira rasmini ochib boâ€˜lmadi: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: lightBg,
        body: Center(child: CircularProgressIndicator(color: purple)),
      );
    }

    if (!_isPaired) {
      return _buildUnpairedPlaceholder();
    }

    final filteredList = _filterFavoritesOnly
        ? _memories.where((m) => m['is_favorite'] == true).toList()
        : _memories;

    return Scaffold(
      backgroundColor: lightBg,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          tr(context, uz: 'Xotiralar', en: 'Memories'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: tr(context, uz: 'Xotira qoâ€˜shish', en: 'Add memory'),
            icon: const Icon(Icons.add_photo_alternate_rounded, color: purple),
            onPressed: _uploading ? null : _pickAndUploadMemory,
          ),
          IconButton(
            tooltip: tr(context, uz: 'Yangilash', en: 'Refresh'),
            icon: const Icon(Icons.refresh_rounded, color: purple),
            onPressed: _loadMemories,
          ),
        ],
      ),
      floatingActionButton: context.isMobile
          ? FloatingActionButton(
              onPressed: _uploading ? null : _pickAndUploadMemory,
              backgroundColor: purple,
              foregroundColor: Colors.white,
              child: _uploading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_photo_alternate_rounded),
            )
          : FloatingActionButton.extended(
              onPressed: _uploading ? null : _pickAndUploadMemory,
              backgroundColor: purple,
              foregroundColor: Colors.white,
              icon: _uploading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_photo_alternate_rounded),
              label: Text(
                _uploading
                    ? tr(context, uz: 'Yuklanmoqda...', en: 'Uploading...')
                    : tr(context, uz: 'Xotira qoâ€˜shish', en: 'Add memory'),
              ),
            ),
      body: Column(
        children: [
          if (_tableMissingError != null)
            Container(
              margin: EdgeInsets.all(context.responsivePadding * 0.75),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3CD),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFEEBA)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFF856404)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _tableMissingError!,
                      style: TextStyle(color: Color(0xFF856404), fontSize: 12),
                    ),
                  ),
                  if (_loadError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Row(
                        children: [
                          Expanded(child: Text(_loadError!)),
                          TextButton(
                            onPressed: _loadMemories,
                            child: Text(
                              tr(context, uz: 'Qayta urinish', en: 'Retry'),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          // Filter Tabs (Barchasi vs Sevimli)
          Padding(
            padding: EdgeInsets.fromLTRB(context.responsivePadding, 12, context.responsivePadding, 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _buildFilterChip(
                  tr(
                    context,
                    uz: 'Barchasi (${_memories.length})',
                    en: 'All (${_memories.length})',
                  ),
                  !_filterFavoritesOnly,
                  () {
                    setState(() => _filterFavoritesOnly = false);
                  },
                ),
                const SizedBox(width: 10),
                _buildFilterChip(
                  tr(
                    context,
                    uz: 'Sevimli â¤ï¸ (${_memories.where((m) => m['is_favorite'] == true).length})',
                    en: 'Favorites â¤ï¸ (${_memories.where((m) => m['is_favorite'] == true).length})',
                  ),
                  _filterFavoritesOnly,
                  () {
                    setState(() => _filterFavoritesOnly = true);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: filteredList.isEmpty
                ? _buildEmptyState()
                : GridView.builder(
                    padding: EdgeInsets.fromLTRB(context.responsivePadding, 8, context.responsivePadding, 80),
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: context.responsiveGridColumns,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: responsiveGridChildAspectRatio(context),
                        ),
                    itemCount: filteredList.length,
                    itemBuilder: (context, index) {
                      final memory = filteredList[index];
                      return _buildMemoryCard(memory);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? purple : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? purple
                : Theme.of(context).colorScheme.outlineVariant,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: purple.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : darkText,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildMemoryCard(Map<String, dynamic> memory) {
    final imageUrl = memory['image_url'] ?? '';
    final caption = memory['caption']?.toString();
    final isFavorite = memory['is_favorite'] == true;
    final dateStr = memory['memory_date']?.toString();

    String formattedDate = '';
    if (dateStr != null) {
      try {
        final d = DateTime.parse(dateStr);
        formattedDate = DateFormat('dd.MM.yyyy').format(d);
      } catch (_) {
        formattedDate = dateStr;
      }
    }

    return GestureDetector(
      onTap: () => _openFullScreenViewer(memory),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              imageUrl,
              fit: BoxFit.cover,
              loadingBuilder: (ctx, child, progress) {
                if (progress == null) return child;
                return Container(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: purple,
                    ),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) => Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Icon(
                  Icons.broken_image_rounded,
                  color: Colors.grey,
                ),
              ),
            ),
            // Bottom Gradient with date and caption
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.75),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (formattedDate.isNotEmpty)
                      Text(
                        formattedDate,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (caption != null && caption.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Top-right Favorite Heart Button
            Positioned(
              top: 6,
              right: 6,
              child: GestureDetector(
                onTap: () => _toggleFavorite(memory),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: isFavorite ? Colors.redAccent : Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.responsivePadding * 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: Color(0xFFFCEBF1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.photo_library_outlined,
                size: 55,
                color: Color(0xFFE99AB8),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _filterFavoritesOnly
                  ? 'Sevimli xotiralar yoâ€˜q'
                  : 'Birgalikdagi xotiralar',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: darkText,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _filterFavoritesOnly
                  ? 'Yurakcha belgisini bosib, sevimli suratlaringizni bu yerga qoâ€˜shing.'
                  : 'Har bir unutilmas lahzani bu yerda saqlang. Birinchi suratingizni yuklang âœ¨',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnpairedPlaceholder() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.responsivePadding * 1.75),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: Color(0xFFFCEBF1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.photo_library_rounded,
                size: 60,
                color: Color(0xFFE99AB8),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              tr(context, uz: 'Birgalikdagi Xotiralar', en: 'Shared memories'),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: darkText,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              tr(
                context,
                uz: 'Xotiralar galereyasi faqat ulangan juftliklar uchun ochiq. Birgalikdagi fotosuratlarni saqlash uchun avval juftingizni ulang.',
                en: 'The memories gallery is only available to connected pairs. Connect with your partner to save shared photos.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PairingScreen()),
                ).then((_) => _initMemories());
              },
              icon: const Icon(Icons.people_alt_rounded),
              label: Text(
                tr(
                  context,
                  uz: 'Juftingizni ulang',
                  en: 'Connect with your partner',
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: purple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FullScreenMemoryViewer extends StatelessWidget {
  final Map<String, dynamic> memory;
  final VoidCallback onToggleFavorite;
  final VoidCallback onDelete;

  const FullScreenMemoryViewer({
    super.key,
    required this.memory,
    required this.onToggleFavorite,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = memory['image_url'] ?? '';
    final caption = memory['caption']?.toString();
    final isFavorite = memory['is_favorite'] == true;
    final dateStr = memory['memory_date']?.toString();

    String formattedDate = '';
    if (dateStr != null) {
      try {
        final d = DateTime.parse(dateStr);
        formattedDate = DateFormat('dd.MM.yyyy').format(d);
      } catch (_) {
        formattedDate = dateStr;
      }
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Zoomable Interactive Viewer
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.broken_image_rounded,
                  color: Colors.white54,
                  size: 60,
                ),
              ),
            ),
          ),
          // Top Navigation Bar
          Positioned(
            top: 40,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: isFavorite ? Colors.redAccent : Colors.white,
                        size: 26,
                      ),
                      onPressed: onToggleFavorite,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Bottom Caption & Date Overlay
          if (caption != null || formattedDate.isNotEmpty)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 40, 24, 30),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (formattedDate.isNotEmpty)
                      Text(
                        formattedDate,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (caption != null && caption.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        caption,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
