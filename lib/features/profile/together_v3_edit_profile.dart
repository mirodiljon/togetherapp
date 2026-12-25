import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_typography.dart';
import '../../core/theme/together_motion.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_loading.dart';
import '../../core/widgets/glass_text_field.dart';

class EditProfileV3Screen extends StatefulWidget {
  const EditProfileV3Screen({
    super.key,
    required this.onBack,
    required this.onSave,
    required this.onCancel,
    required this.initialProfile,
    required this.currentAvatarUrl,
    required this.isLoading,
  });

  final VoidCallback onBack;
  final ValueChanged<Map<String, dynamic>> onSave;
  final VoidCallback onCancel;
  final Map<String, dynamic> initialProfile;
  final String? currentAvatarUrl;
  final bool isLoading;

  @override
  State<EditProfileV3Screen> createState() => _EditProfileV3ScreenState();
}

class _EditProfileV3ScreenState extends State<EditProfileV3Screen> {
  static const List<String> _supportedEmojis = [
    '😊', '😍', '🥰', '😎', '🤩', '🥳', '😴', '🤔',
    '🥺', '😢', '😡', '😇', '🤗', '😉', '🙃', '😌',
  ];

  static const int _nameMaxLength = 40;
  static const int _bioMaxLength = 150;
  static const int _phoneMaxLength = 20;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  late final TextEditingController _phoneController;

  String _selectedEmoji = '😊';
  XFile? _pickedAvatar;
  bool _isPickingAvatar = false;
  bool _isUploadingAvatar = false;
  bool _isFormValid = true;

  bool get _canSave => _isFormValid && !widget.isLoading;

  @override
  void initState() {
    super.initState();
    final profile = widget.initialProfile;
    final initialName = (profile['display_name'] ?? profile['name']) as String? ?? '';
    final initialBio = profile['bio'] as String? ?? '';
    final initialPhone =
        (profile['phone_number'] ?? profile['phone']) as String? ?? '';

    _nameController = TextEditingController(text: initialName);
    _bioController = TextEditingController(text: initialBio);
    _phoneController = TextEditingController(text: initialPhone);

    final profileEmoji = profile['emoji_status'] as String? ?? '😊';
    _selectedEmoji =
        _supportedEmojis.contains(profileEmoji) ? profileEmoji : '😊';

    _recomputeValidity();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Display name is required';
    if (text.length > _nameMaxLength) {
      return 'Display name must be $_nameMaxLength characters or fewer';
    }
    return null;
  }

  String? _validateBio(String? value) {
    final text = value?.trim() ?? '';
    if (text.length > _bioMaxLength) {
      return 'Bio must be $_bioMaxLength characters or fewer';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (text.length > _phoneMaxLength) {
      return 'Phone number must be $_phoneMaxLength characters or fewer';
    }
    if (!RegExp(r'^\+?[0-9\s\-()]+$').hasMatch(text)) {
      return 'Enter a valid phone number';
    }
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7 || digits.length > 15) {
      return 'Enter a valid phone number in international format';
    }
    return null;
  }

  void _recomputeValidity() {
    _isFormValid =
        _validateName(_nameController.text) == null &&
        _validateBio(_bioController.text) == null &&
        _validatePhone(_phoneController.text) == null;
  }

  void _enforceMaxLength(TextEditingController controller, int maxLength) {
    final value = controller.value;
    if (value.text.length <= maxLength) return;
    controller.value = value.copyWith(
      text: value.text.substring(0, maxLength),
      selection: TextSelection.collapsed(offset: maxLength),
      composing: TextRange.empty,
    );
  }

  void _onNameChanged(String value) {
    _enforceMaxLength(_nameController, _nameMaxLength);
    setState(_recomputeValidity);
  }

  void _onBioChanged(String value) {
    _enforceMaxLength(_bioController, _bioMaxLength);
    setState(_recomputeValidity);
  }

  void _onPhoneChanged(String value) {
    _enforceMaxLength(_phoneController, _phoneMaxLength);
    setState(_recomputeValidity);
  }

  void _onEmojiSelected(String emoji) {
    if (emoji == _selectedEmoji) return;
    setState(() => _selectedEmoji = emoji);
  }

  Future<void> _pickAvatar(ImageSource source) async {
    if (_isPickingAvatar) return;
    setState(() => _isPickingAvatar = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (!mounted) return;
      setState(() => _pickedAvatar = picked);
    } catch (error) {
      if (!mounted) return;
      _showErrorSnackBar('Could not open ${source == ImageSource.camera ? 'camera' : 'gallery'}. Please try again.');
    } finally {
      if (mounted) setState(() => _isPickingAvatar = false);
    }
  }

  Future<void> _handleSave() async {
    FocusScope.of(context).unfocus();
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      _showErrorSnackBar('Please fix the highlighted fields');
      return;
    }

    final name = _nameController.text.trim();
    final bio = _bioController.text.trim();
    final phone = _phoneController.text.trim();

    if (_validateName(name) != null ||
        _validateBio(bio) != null ||
        _validatePhone(phone) != null) {
      return;
    }

    String? avatarStoragePath;
    if (_pickedAvatar != null) {
      setState(() => _isUploadingAvatar = true);
      try {
        final user = Supabase.instance.client.auth.currentUser;
        if (user == null) {
          if (mounted) _showErrorSnackBar('You must be signed in to change your avatar.');
          return;
        }
        // The avatars storage policy only accepts
        // "<user_id>/avatar_<digits>.<jpg|jpeg|png|webp>".
        final pickedName = _pickedAvatar!.name;
        final dot = pickedName.lastIndexOf('.');
        final rawExt =
            dot == -1 ? '' : pickedName.substring(dot + 1).toLowerCase();
        final ext = const {'jpg', 'jpeg', 'png', 'webp'}.contains(rawExt)
            ? rawExt
            : 'jpg';
        final contentType = switch (ext) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => 'image/jpeg',
        };
        final path =
            '${user.id}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
        final bytes = await _pickedAvatar!.readAsBytes();
        await Supabase.instance.client.storage
            .from('avatars')
            .uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: contentType, upsert: false),
            );
        avatarStoragePath = path;
      } catch (error) {
        if (!mounted) return;
        setState(() => _isUploadingAvatar = false);
        _showErrorSnackBar('Avatar upload failed: ${error.toString()}');
        return;
      } finally {
        if (mounted) setState(() => _isUploadingAvatar = false);
      }
    }

    widget.onSave({
      'display_name': name,
      'bio': bio,
      'phone_number': phone,
      'emoji_status': _selectedEmoji,
      'avatar_path': avatarStoragePath,
      'avatar_changed': _pickedAvatar != null,
    });
  }

  void _showErrorSnackBar(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TogetherTypography.bodyMedium.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: TogetherColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String get _nameInitial {
    final name = _nameController.text.trim();
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _buildAppBar(context),
                  Expanded(
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        children: [
                          _AvatarPicker(
                            imageUrl: widget.currentAvatarUrl,
                            pickedImage: _pickedAvatar,
                            isPicking: _isPickingAvatar || _isUploadingAvatar,
                            nameInitial: _nameInitial,
                            onPick: _pickAvatar,
                          ),
                          const SizedBox(height: 24),
                          GlassCard(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildSectionTitle(context, 'Profile Details'),
                                const SizedBox(height: 16),
                                _FormFieldWithCounter(
                                  label: 'Display Name',
                                  controller: _nameController,
                                  maxLength: _nameMaxLength,
                                  hint: 'Your display name',
                                  helperText: 'Shown to your partner',
                                  textCapitalization: TextCapitalization.words,
                                  prefixIcon: const Icon(Icons.person_outline),
                                  validator: _validateName,
                                  onChanged: _onNameChanged,
                                ),
                                const SizedBox(height: 16),
                                _FormFieldWithCounter(
                                  label: 'Bio',
                                  controller: _bioController,
                                  maxLength: _bioMaxLength,
                                  hint: 'A little about you',
                                  helperText: 'Optional',
                                  maxLines: 3,
                                  keyboardType: TextInputType.multiline,
                                  textInputAction: TextInputAction.newline,
                                  validator: _validateBio,
                                  onChanged: _onBioChanged,
                                ),
                                const SizedBox(height: 16),
                                _FormFieldWithCounter(
                                  label: 'Phone Number',
                                  controller: _phoneController,
                                  maxLength: _phoneMaxLength,
                                  hint: 'e.g. +1 555 123 4567',
                                  helperText: 'Optional, international format',
                                  keyboardType: TextInputType.phone,
                                  prefixIcon: const Icon(Icons.phone_outlined),
                                  validator: _validatePhone,
                                  onChanged: _onPhoneChanged,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          _EmojiSelector(
                            emojis: _supportedEmojis,
                            selected: _selectedEmoji,
                            onSelect: _onEmojiSelected,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.isLoading)
                const Positioned.fill(
                  child: GlassLoadingOverlay(
                    message: 'Saving changes...',
                    subMessage: 'Please wait',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    return Text(
      title,
      style: TogetherTypography.titleMedium.copyWith(
        color: textColor,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      child: Row(
        children: [
          GlassIconButton(
            onPressed: widget.onBack,
            icon: const Icon(Icons.arrow_back_ios_new, size: 20),
            variant: GlassIconButtonVariant.standard,
            size: GlassIconButtonSize.medium,
            tooltip: 'Back',
          ),
          const SizedBox(width: 4),
          Text(
            'Edit Profile',
            style: TogetherTypography.titleLarge.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          GlassButton(
            onPressed: widget.onCancel,
            variant: GlassButtonVariant.ghost,
            size: GlassButtonSize.small,
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          GlassButton(
            onPressed: _canSave ? _handleSave : null,
            isLoading: widget.isLoading,
            isDisabled: !_isFormValid,
            variant: GlassButtonVariant.primary,
            size: GlassButtonSize.small,
            icon: const Icon(Icons.check, size: 16),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({
    required this.imageUrl,
    required this.pickedImage,
    required this.isPicking,
    required this.nameInitial,
    required this.onPick,
  });

  static const double _avatarSize = 112;

  final String? imageUrl;
  final XFile? pickedImage;
  final bool isPicking;
  final String nameInitial;
  final ValueChanged<ImageSource> onPick;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColorSecondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return Column(
      children: [
        GestureDetector(
          onTap: isPicking ? null : () => _showSourcePicker(context),
          child: SizedBox(
            width: _avatarSize + 12,
            height: _avatarSize + 12,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: _avatarSize + 6,
                  height: _avatarSize + 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        TogetherColors.primary,
                        TogetherColors.secondary,
                        TogetherColors.accent,
                        TogetherColors.primary,
                      ],
                      stops: [0.0, 0.35, 0.7, 1.0],
                    ),
                  ),
                ),
                Container(
                  width: _avatarSize,
                  height: _avatarSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? TogetherColors.darkSurface
                        : TogetherColors.lightSurface,
                  ),
                  child: ClipOval(child: _buildImage()),
                ),
                if (isPicking)
                  ClipOval(
                    child: Container(
                      width: _avatarSize,
                      height: _avatarSize,
                      color: Colors.black.withValues(alpha: 0.45),
                      child: const Center(
                        child: GlassLoadingIndicator(
                          size: 28,
                          strokeWidth: 3,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: GlassIconButton(
                    onPressed: isPicking
                        ? null
                        : () => _showSourcePicker(context),
                    icon: const Icon(Icons.photo_camera, size: 18),
                    variant: GlassIconButtonVariant.primary,
                    size: GlassIconButtonSize.small,
                    tooltip: 'Change profile photo',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          isPicking ? 'Processing image...' : 'Tap to change profile photo',
          style: TogetherTypography.bodySmall.copyWith(
            color: textColorSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildImage() {
    final fallback = Center(
      child: Text(
        nameInitial,
        style: TogetherTypography.headlineMedium.copyWith(
          color: TogetherColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    if (pickedImage != null) {
      return Image.file(
        File(pickedImage!.path),
        width: _avatarSize,
        height: _avatarSize,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return Image.network(
        imageUrl!,
        width: _avatarSize,
        height: _avatarSize,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return fallback;
        },
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return fallback;
  }

  Future<void> _showSourcePicker(BuildContext context) async {
    if (isPicking) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: TogetherGlass.adaptive(
              context: sheetContext,
              radius: TogetherGlass.radiusLarge,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.photo_camera_outlined,
                      color: TogetherColors.primary,
                    ),
                    title: const Text('Take Photo'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onPick(ImageSource.camera);
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.photo_library_outlined,
                      color: TogetherColors.primary,
                    ),
                    title: const Text('Choose from Gallery'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onPick(ImageSource.gallery);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmojiSelector extends StatelessWidget {
  const _EmojiSelector({
    required this.emojis,
    required this.selected,
    required this.onSelect,
  });

  final List<String> emojis;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Status Emoji',
                style: TogetherTypography.titleMedium.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                'How are you feeling?',
                style: TogetherTypography.bodySmall.copyWith(
                  color: textColorSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 8,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final emoji in emojis)
                _EmojiCell(
                  emoji: emoji,
                  isSelected: emoji == selected,
                  onTap: () => onSelect(emoji),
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
    required this.isSelected,
    required this.onTap,
  });

  final String emoji;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Status emoji $emoji',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: TogetherMotion.getDuration(
            context,
            TogetherMotion.fastMedium,
          ),
          curve: TogetherMotion.emphasized,
          decoration: BoxDecoration(
            gradient: isSelected ? TogetherColors.primaryGradient : null,
            color: isSelected
                ? null
                : (isDark
                        ? TogetherColors.darkSurfaceVariant
                        : TogetherColors.lightSurfaceVariant)
                    .withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
            border: Border.all(
              color: isSelected
                  ? TogetherColors.primary
                  : (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected ? TogetherGlass.shadowSubtle : null,
          ),
          child: Center(
            child: Text(
              emoji,
              style: const TextStyle(fontSize: 20),
            ),
          ),
        ),
      ),
    );
  }
}

class _FormFieldWithCounter extends StatelessWidget {
  const _FormFieldWithCounter({
    required this.label,
    required this.controller,
    required this.maxLength,
    this.hint,
    this.helperText,
    this.maxLines = 1,
    this.keyboardType = TextInputType.text,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.prefixIcon,
    this.validator,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final int maxLength;
  final String? hint;
  final String? helperText;
  final int maxLines;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Widget? prefixIcon;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TogetherTypography.labelLarge.copyWith(
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final length = value.text.length;
                final isAtLimit = length >= maxLength;
                return Text(
                  '$length/$maxLength',
                  style: TogetherTypography.labelSmall.copyWith(
                    color: isAtLimit
                        ? TogetherColors.error
                        : textColorSecondary.withValues(alpha: 0.7),
                    fontWeight: isAtLimit ? FontWeight.w600 : FontWeight.w500,
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        GlassTextField(
          controller: controller,
          hint: hint,
          helperText: helperText,
          maxLines: maxLines,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          textCapitalization: textCapitalization,
          prefixIcon: prefixIcon,
          validator: validator,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
