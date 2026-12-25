import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_text_field.dart';
import '../../core/widgets/person_avatar.dart';

/// Where a new profile photo goes: `<user>/avatar_<digits>.<ext>`, the only
/// shape the storage rules accept.
({String path, String contentType}) avatarUploadTarget(
  String userId,
  String fileName,
  DateTime now,
) {
  final dot = fileName.lastIndexOf('.');
  final raw = dot == -1 ? '' : fileName.substring(dot + 1).toLowerCase();
  final (ext, type) = switch (raw) {
    'png' => ('png', 'image/png'),
    'webp' => ('webp', 'image/webp'),
    _ => ('jpg', 'image/jpeg'),
  };
  return (
    path: '$userId/avatar_${now.millisecondsSinceEpoch}.$ext',
    contentType: type,
  );
}

class EditProfileV3Screen extends StatefulWidget {
  const EditProfileV3Screen({
    super.key,
    required this.client,
    required this.initialProfile,
    required this.currentAvatarUrl,
    required this.onSave,
  });

  final SupabaseClient client;
  final Map<String, dynamic> initialProfile;
  final String? currentAvatarUrl;

  /// Finishes once the changes are stored, and throws when they are not.
  final Future<void> Function(Map<String, dynamic> changes) onSave;

  @override
  State<EditProfileV3Screen> createState() => _EditProfileV3ScreenState();
}

class _EditProfileV3ScreenState extends State<EditProfileV3Screen> {
  static const _emojis = [
    '😊', '😍', '🥰', '😎', '🤩', '🥳', '😴', '🤔', //
    '🥺', '😢', '😡', '😇', '🤗', '😉', '🙃', '😌',
  ];
  static const _nameMax = 40;
  static const _bioMax = 150;
  static const _phoneMax = 20;

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: _initial('display_name'));
  late final _bio = TextEditingController(text: _initial('bio'));
  late final _phone = TextEditingController(text: _initial('phone_number'));
  late String _emoji = _initial('emoji_status');
  XFile? _photo;
  bool _picking = false;
  bool _saving = false;

  String _initial(String key) =>
      widget.initialProfile[key]?.toString().trim() ?? '';

  bool get _changed =>
      _photo != null ||
      _name.text.trim() != _initial('display_name') ||
      _bio.text.trim() != _initial('bio') ||
      _phone.text.trim() != _initial('phone_number') ||
      _emoji != _initial('emoji_status');

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _checkName(String? value) {
    return (value?.trim() ?? '').isEmpty
        ? tr(context, uz: 'Ismingizni yozing.', en: 'Write your name.')
        : null;
  }

  String? _checkPhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final digits = text.replaceAll(RegExp(r'\D'), '').length;
    if (RegExp(r'^\+?[0-9\s\-()]+$').hasMatch(text) &&
        digits >= 7 &&
        digits <= 15) {
      return null;
    }
    return tr(
      context,
      uz: 'Raqamni to‘liq yozing, masalan +998 90 123 45 67.',
      en: 'Write the whole number, like +998 90 123 45 67.',
    );
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _choosePhoto() async {
    if (_picking || _saving) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                tr(sheet, uz: 'Galereyadan tanlash', en: 'From the gallery'),
              ),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr(sheet, uz: 'Rasmga olish', en: 'Take a photo')),
              onTap: () => Navigator.pop(sheet, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => _picking = true);
    try {
      // 800 points is plenty for the largest avatar in the app.
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (photo != null && mounted) setState(() => _photo = photo);
    } catch (_) {
      if (!mounted) return;
      _say(
        source == ImageSource.camera
            ? tr(
                context,
                uz: 'Kamera ochilmadi. Telefon sozlamalarida ruxsatni '
                    'tekshiring.',
                en: 'The camera did not open. Check its permission in the '
                    'phone settings.',
              )
            : tr(
                context,
                uz: 'Rasm ochilmadi. Boshqasini tanlab ko‘ring.',
                en: 'The photo did not open. Try another one.',
              ),
      );
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<String> _upload(XFile photo) async {
    final target = avatarUploadTarget(
      widget.client.auth.currentUser!.id,
      photo.name,
      DateTime.now(),
    );
    await widget.client.storage
        .from('avatars')
        .uploadBinary(
          target.path,
          await photo.readAsBytes(),
          fileOptions: FileOptions(contentType: target.contentType),
        );
    return target.path;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      final photo = _photo;
      final path = photo == null ? null : await _upload(photo);
      await widget.onSave({
        'display_name': _name.text.trim(),
        'bio': _bio.text.trim(),
        'phone_number': _phone.text.trim(),
        'emoji_status': _emoji,
        'avatar_path': ?path,
      });
      if (!mounted) return;
      _photo = null;
      setState(() => _saving = false);
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _say(friendlyError(context, error));
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          tr(
            dialog,
            uz: 'O‘zgarishlar saqlanmasinmi?',
            en: 'Leave without saving?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr(dialog, uz: 'Qolish', en: 'Stay')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr(dialog, uz: 'Saqlamay chiqish', en: 'Leave')),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            tr(context, uz: 'Profilni tahrirlash', en: 'Edit profile'),
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: _form,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    _photoPicker(context),
                    const SizedBox(height: 20),
                    GlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          GlassTextField(
                            controller: _name,
                            label: tr(context, uz: 'Ism', en: 'Name'),
                            maxLength: _nameMax,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            prefixIcon: const Icon(Icons.person_outline),
                            validator: _checkName,
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 8),
                          GlassTextField(
                            controller: _bio,
                            label: tr(
                              context,
                              uz: 'O‘zim haqimda',
                              en: 'About me',
                            ),
                            maxLength: _bioMax,
                            maxLines: 3,
                            keyboardType: TextInputType.multiline,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 8),
                          GlassTextField(
                            controller: _phone,
                            label: tr(
                              context,
                              uz: 'Telefon (ixtiyoriy)',
                              en: 'Phone (optional)',
                            ),
                            hint: '+998 90 123 45 67',
                            maxLength: _phoneMax,
                            keyboardType: TextInputType.phone,
                            prefixIcon: const Icon(Icons.phone_outlined),
                            validator: _checkPhone,
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _emojiPicker(context),
                    const SizedBox(height: 24),
                    GlassButton(
                      onPressed: _changed ? _save : null,
                      isLoading: _saving,
                      isDisabled: !_changed,
                      size: GlassButtonSize.large,
                      expanded: true,
                      child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoPicker(BuildContext context) {
    const radius = 56.0;
    final photo = _photo;
    return Column(
      children: [
        Semantics(
          button: true,
          label: tr(context, uz: 'Rasmni almashtirish', en: 'Change the photo'),
          excludeSemantics: true,
          child: InkResponse(
            onTap: _choosePhoto,
            radius: radius + 12,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (photo == null)
                  PersonAvatar(
                    url: widget.currentAvatarUrl,
                    name: _name.text,
                    radius: radius,
                  )
                else
                  CircleAvatar(
                    radius: radius,
                    backgroundImage: FileImage(File(photo.path)),
                  ),
                if (_picking) const CircularProgressIndicator(),
                const Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: TogetherColors.primary,
                    child: Icon(
                      Icons.photo_camera_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: _choosePhoto,
          child: Text(
            tr(context, uz: 'Rasmni almashtirish', en: 'Change the photo'),
          ),
        ),
      ],
    );
  }

  Widget _emojiPicker(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(context, uz: 'Kayfiyatim', en: 'My mood'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              context,
              uz: 'Ismingiz yonida ko‘rinadi. Yana bossangiz, olib tashlanadi.',
              en: 'Shown next to your name. Tap again to remove it.',
            ),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          GridView.extent(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            maxCrossAxisExtent: 52,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final emoji in _emojis)
                _EmojiCell(
                  emoji: emoji,
                  selected: emoji == _emoji,
                  onTap: () =>
                      setState(() => _emoji = emoji == _emoji ? '' : emoji),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(TogetherGlass.radiusSmall);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: TogetherColors.primary.withValues(alpha: selected ? 0.24 : 0.07),
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(
            color: selected ? TogetherColors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          child: Center(
            child: Text(
              emoji,
              style: const TextStyle(fontSize: 22),
              textScaler: TextScaler.noScaling,
            ),
          ),
        ),
      ),
    );
  }
}
