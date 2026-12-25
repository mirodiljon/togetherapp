import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/responsive_layout.dart';
import 'core/theme/together_colors.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final supabase = Supabase.instance.client;
  final codeController = TextEditingController();

  static const Color purple = TogetherColors.primary;
  Color get darkText => Theme.of(context).colorScheme.onSurface;

  bool loading = true;
  bool isPaired = false;
  Map<String, dynamic>? partnerProfile;

  // Active invite details
  String? currentInviteCode;
  DateTime? inviteExpiresAt;
  Timer? _countdownTimer;
  String _countdownText = '';

  // Incoming pair requests
  List<Map<String, dynamic>> pairRequests = [];
  bool generatingInvite = false;
  bool submittingCode = false;
  String? processingRequestId;

  @override
  void initState() {
    super.initState();
    _loadInitialState();
  }

  @override
  void dispose() {
    codeController.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : purple,
      ),
    );
  }

  Future<void> _loadInitialState() async {
    setState(() => loading = true);
    await Future.wait([_checkPairingStatus(), _loadPairRequests()]);
    if (mounted) setState(() => loading = false);
  }

  Future<void> _checkPairingStatus() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      // 1. Try high-performance RPC get_my_pairing_info
      try {
        final res = await supabase.rpc('get_my_pairing_info');
        if (res is Map) {
          final isP = res['is_paired'] == true;
          final pProfile = res['partner_profile'] is Map
              ? Map<String, dynamic>.from(res['partner_profile'])
              : null;
          if (mounted) {
            setState(() {
              isPaired = isP;
              partnerProfile = pProfile;
            });
          }
          return;
        }
      } catch (_) {
        // Fallback to direct table queries below
      }

      // 2. Direct table fallback with non-recursive RLS
      final membership = await supabase
          .from('couple_members')
          .select('couple_id')
          .eq('user_id', user.id)
          .maybeSingle();

      if (membership != null && membership['couple_id'] != null) {
        final coupleId = membership['couple_id'];

        // Find partner
        final partnerMembership = await supabase
            .from('couple_members')
            .select('user_id')
            .eq('couple_id', coupleId)
            .neq('user_id', user.id)
            .maybeSingle();

        if (partnerMembership != null) {
          final pId = partnerMembership['user_id'];
          final pProfile = await supabase
              .from('profiles')
              .select()
              .eq('id', pId)
              .maybeSingle();

          if (mounted) {
            setState(() {
              isPaired = true;
              partnerProfile = pProfile;
            });
          }
          return;
        }
      }

      if (mounted) {
        setState(() {
          isPaired = false;
          partnerProfile = null;
        });
      }
    } catch (_) {
      // Ignored or handle gracefully
    }
  }

  Future<void> _loadPairRequests() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final res = await supabase.rpc('list_pair_requests');
      if (res != null) {
        final List<Map<String, dynamic>> list = [];
        final rawList = res is List ? res : [res];
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            list.add(item);
          } else if (item is Map) {
            list.add(Map<String, dynamic>.from(item));
          }
        }
        if (mounted) {
          setState(() {
            pairRequests = list;
          });
        }
      }
    } catch (_) {
      // Table fallback if RPC returns error/empty
      try {
        final List<dynamic> res = await supabase
            .from('pair_requests')
            .select('*, sender:profiles!pair_requests_sender_id_fkey(*)')
            .eq('status', 'pending');
        if (mounted) {
          setState(() {
            pairRequests = List<Map<String, dynamic>>.from(res);
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _createInvite() async {
    setState(() => generatingInvite = true);
    try {
      final res = await supabase.rpc('create_pair_invite');
      String? code;
      DateTime? expires;

      if (res is Map) {
        code = res['code']?.toString();
        if (res['expires_at'] != null) {
          expires = DateTime.tryParse(res['expires_at'].toString());
        }
      } else if (res is String) {
        try {
          final decoded = jsonDecode(res);
          if (decoded is Map) {
            code = decoded['code']?.toString();
            if (decoded['expires_at'] != null) {
              expires = DateTime.tryParse(decoded['expires_at'].toString());
            }
          } else {
            code = res;
          }
        } catch (_) {
          code = res;
        }
      }

      expires ??= DateTime.now().add(const Duration(minutes: 10));

      if (code != null && code.isNotEmpty) {
        setState(() {
          currentInviteCode = code;
          inviteExpiresAt = expires;
        });
        _startCountdown();
        _showSnack('Yangi ulanish kodi yaratildi!');
      } else {
        _showSnack('Kod yaratishda javob olinmadi: $res', isError: true);
      }
    } on PostgrestException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack('Xatolik: $e', isError: true);
    } finally {
      if (mounted) setState(() => generatingInvite = false);
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _updateCountdown();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
    });
  }

  void _updateCountdown() {
    if (inviteExpiresAt == null) return;
    final diff = inviteExpiresAt!.difference(DateTime.now());
    if (diff.isNegative) {
      _countdownTimer?.cancel();
      if (mounted) {
        setState(() {
          _countdownText = 'Kod muddati tugadi';
          currentInviteCode = null;
        });
      }
    } else {
      final m = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
      final s = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
      if (mounted) {
        setState(() {
          _countdownText = '$m:$s qoldi';
        });
      }
    }
  }

  Future<void> _submitPairCode() async {
    final code = codeController.text.trim().toUpperCase();
    if (code.length != 6) {
      _showSnack('6 xonali kodni to‘liq kiriting', isError: true);
      return;
    }

    if (code == currentInviteCode) {
      _showSnack(
        'O‘zingiz yaratgan kodga so‘rov yubora olmaysiz!',
        isError: true,
      );
      return;
    }

    setState(() => submittingCode = true);
    try {
      await supabase.rpc('request_pairing', params: {'p_code': code});
      codeController.clear();
      _showSnack('Ulanish so‘rovi muvaffaqiyatli yuborildi!');
      await _loadPairRequests();
    } catch (e) {
      _showSnack('So‘rov yuborishda xatolik: $e', isError: true);
    } finally {
      if (mounted) setState(() => submittingCode = false);
    }
  }

  Future<void> _approveRequest(dynamic requestId) async {
    setState(() => processingRequestId = requestId.toString());
    try {
      await supabase.rpc(
        'approve_pair_request',
        params: {'p_request_id': requestId},
      );
      _showSnack('Ulanish muvaffaqiyatli tasdiqlandi! 🎉');
      await _loadInitialState();
    } catch (e) {
      _showSnack('Tasdiqlashda xatolik: $e', isError: true);
    } finally {
      if (mounted) setState(() => processingRequestId = null);
    }
  }

  Future<void> _rejectRequest(dynamic requestId) async {
    setState(() => processingRequestId = requestId.toString());
    try {
      await supabase.rpc(
        'reject_pair_request',
        params: {'p_request_id': requestId},
      );
      _showSnack('So‘rov rad etildi');
      await _loadPairRequests();
    } catch (e) {
      _showSnack('Rad etishda xatolik: $e', isError: true);
    } finally {
      if (mounted) setState(() => processingRequestId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Juftingizni ulang',
          style: TextStyle(color: darkText, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: darkText),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: purple),
            onPressed: _loadInitialState,
          ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Theme.of(context).scaffoldBackgroundColor,
              Theme.of(context).colorScheme.surface,
            ],
          ),
        ),
        child: loading
            ? const Center(child: CircularProgressIndicator(color: purple))
            : isPaired
            ? _buildPairedView()
            : _buildUnpairedView(),
      ),
    );
  }

  Widget _buildPairedView() {
    final name = partnerProfile?['display_name'] ?? 'Juftingiz';
    final emoji = partnerProfile?['emoji_status'] ?? '❤️';
    final bio = partnerProfile?['bio'] ?? '';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFB9A7F6), Color(0xFF8E79D5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: purple.withValues(alpha: 0.25),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const Icon(
                Icons.favorite_rounded,
                size: 80,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 26),
            Text(
              'Muvaffaqiyatli ulandingiz!',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold, color: darkText),
            ),
            const SizedBox(height: 8),
            Text(
              'Siz va $name $emoji endi ulandingiz.',
              style: const TextStyle(color: Colors.black54, fontSize: 16),
            ),
            if (bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '“$bio”',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Colors.black45,
                ),
              ),
            ],
            const SizedBox(height: 28),
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface
                        .withValues(alpha: 0.84),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: purple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          color: purple,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Sizning maxsus juftlik olagingiz tayyor. Barcha xabarlar va xotiralar faqat ikkingiz uchun ko‘rinadi.',
                          style: TextStyle(color: darkText, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnpairedView() {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: context.responsivePadding, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section 1: Invitation Code Generation
          _buildInviteCard(),
          const SizedBox(height: 20),

          // Section 2: Enter Partner's Code
          _buildEnterCodeCard(),
          const SizedBox(height: 20),

          // Section 3: Incoming Requests
          _buildRequestsCard(),
        ],
      ),
    );
  }

  Widget _buildInviteCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: EdgeInsets.all(context.responsivePadding),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.78),
              ],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: purple.withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.qr_code_rounded, color: purple),
                  SizedBox(width: 10),
                  Text(
                    'Taklif kodi yaratish',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: darkText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Ushbu kodni juftingizga bering. U ilovaga kiritgach sizga so‘rov yuboriladi.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.62),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              if (currentInviteCode != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: purple.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentInviteCode!,
                            style: TextStyle(
                              fontSize: context.isMobile ? 22 : 28,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 6,
                              color: purple,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _countdownText,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.redAccent,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: purple,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: currentInviteCode!),
                          );
                          _showSnack('Kod nusxalandi: $currentInviteCode');
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.tonal(
                  onPressed: generatingInvite ? null : _createInvite,
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    foregroundColor: purple,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: generatingInvite
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: purple,
                          ),
                        )
                      : Text(
                          currentInviteCode == null
                              ? '6 xonali kod yaratish'
                              : 'Yangi kod yaratish',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEnterCodeCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: EdgeInsets.all(context.responsivePadding),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.78),
              ],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.input_rounded, color: purple),
                  SizedBox(width: 10),
                  Text(
                    'Kod orqali ulanish',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: darkText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Juftingiz yaratgan 6 xonali taklif kodini kiriting:',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.62),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: codeController,
                maxLength: 6,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 8,
                  color: darkText,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'KOD123',
                  hintStyle: TextStyle(
                    letterSpacing: 8,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.3),
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: purple, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: submittingCode ? null : _submitPairCode,
                  style: FilledButton.styleFrom(
                    backgroundColor: purple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: submittingCode
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Ulanish so‘rovi yuborish',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRequestsCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: EdgeInsets.all(context.responsivePadding),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.78),
              ],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.mail_outline_rounded, color: purple),
                      SizedBox(width: 10),
                      Text(
                        'Kiruvchi so‘rovlar',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: darkText,
                        ),
                      ),
                    ],
                  ),
                  if (pairRequests.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: purple.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${pairRequests.length}',
                        style: TextStyle(
                          color: purple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Sizning kodingiz orqali ulanmoqchi bo‘lganlar:',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.62),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              if (pairRequests.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      Icon(
                        Icons.mark_email_read_outlined,
                        size: 40,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.35),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Hozircha hech qanday so‘rov yo‘q',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.62),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: pairRequests.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 24),
                  itemBuilder: (context, index) {
                    final req = pairRequests[index];
                    final requestId = req['id'] ?? req['request_id'];
                    final sender = req['sender'] is Map ? req['sender'] : req;
                    final senderName =
                        sender['display_name'] ??
                        sender['sender_name'] ??
                        'Do‘st';
                    final senderEmoji = sender['emoji_status'] ?? '👋';
                    final isProcessing =
                        processingRequestId == requestId?.toString();

                    return Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: Text(
                            senderEmoji,
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                senderName,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: darkText,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                'Siz bilan ulanmoqchi',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.62),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isProcessing)
                          const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: purple,
                            ),
                          )
                        else ...[
                          IconButton(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.red.withValues(
                                alpha: 0.1,
                              ),
                              foregroundColor: Colors.redAccent,
                            ),
                            icon: const Icon(Icons.close_rounded, size: 20),
                            tooltip: 'Rad etish',
                            onPressed: () => _rejectRequest(requestId),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFFE8F5E9),
                              foregroundColor: Colors.green,
                            ),
                            icon: const Icon(Icons.check_rounded, size: 20),
                            tooltip: 'Qabul qilish',
                            onPressed: () => _approveRequest(requestId),
                          ),
                        ],
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
