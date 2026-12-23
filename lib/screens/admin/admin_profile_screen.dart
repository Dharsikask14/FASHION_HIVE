import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';

class AdminProfileScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback? onOpenStorefront;

  const AdminProfileScreen({
    super.key,
    required this.appState,
    this.onOpenStorefront,
  });

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();

  bool _isEditing = false;
  bool _isSaving = false;
  File? _profilePhoto;
  String? _cachedB64;
  Uint8List? _cachedBytes;

  @override
  void initState() {
    super.initState();
    _syncFromAppState();
    widget.appState.addListener(_onAppStateChanged);
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onAppStateChanged);
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _roleCtrl.dispose();
    super.dispose();
  }

  void _onAppStateChanged() {
    if (!mounted) return;
    setState(_syncFromAppState);
  }

  void _syncFromAppState() {
    if (_isEditing) return;
    _nameCtrl.text = widget.appState.userName.isNotEmpty
        ? widget.appState.userName
        : 'Store Admin';
    _emailCtrl.text = widget.appState.userEmail;
    _phoneCtrl.text = widget.appState.userPhone;
    _roleCtrl.text = widget.appState.adminRoleLabel;
  }

  Uint8List? _decodedProfileBytes() {
    final b64 = widget.appState.profileImage;
    if (b64.isEmpty) {
      _cachedB64 = null;
      _cachedBytes = null;
      return null;
    }
    if (_cachedB64 != b64) {
      _cachedB64 = b64;
      try {
        _cachedBytes = base64Decode(b64);
      } catch (_) {
        _cachedBytes = null;
      }
    }
    return _cachedBytes;
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (picked == null || !mounted) return;

    final file = File(picked.path);
    setState(() => _profilePhoto = file);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Uploading admin profile photo...'),
        behavior: SnackBarBehavior.floating,
      ),
    );

    final err = await widget.appState.uploadProfileImage(file);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Admin profile photo updated!'),
        backgroundColor: err != null ? AppTheme.error : AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openPhotoPreview(String displayName) {
    final memBytes = _decodedProfileBytes();
    if (_profilePhoto == null && memBytes == null) {
      _pickPhoto();
      return;
    }

    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    displayName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: 280,
              height: 280,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.secondary, width: 3),
              ),
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: _profilePhoto != null
                    ? Image.file(
                        _profilePhoto!,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                      )
                    : Image.memory(
                        memBytes!,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                        gaplessPlayback: true,
                      ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _pickPhoto();
              },
              icon: const Icon(Icons.camera_alt_rounded, size: 18),
              label: const Text('Change Photo'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveInlineProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    final err = await widget.appState.updateProfile(
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      adminRoleLabel: _roleCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (err == null) {
        _isEditing = false;
        _syncFromAppState();
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Admin profile updated!'),
        backgroundColor: err != null ? AppTheme.error : AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showChangePasswordDialog() {
    final currCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confCtrl = TextEditingController();
    final fKey = GlobalKey<FormState>();
    bool updating = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Change Admin Password',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: fKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: currCtrl,
                    obscureText: true,
                    validator: (v) =>
                        (v == null || v.isEmpty) ? 'Enter current password' : null,
                    decoration: const InputDecoration(
                      labelText: 'Current Password',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: newCtrl,
                    obscureText: true,
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Enter new password';
                      if (v.length < 6) return 'Minimum 6 characters';
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'New Password',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: confCtrl,
                    obscureText: true,
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Confirm password';
                      if (v != newCtrl.text) return 'Passwords do not match';
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Confirm New Password',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: updating ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: updating
                  ? null
                  : () async {
                      if (!fKey.currentState!.validate()) return;
                      setDialogState(() => updating = true);
                      final err = await widget.appState.changePassword(
                        currentPassword: currCtrl.text,
                        newPassword: newCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      setDialogState(() => updating = false);
                      if (err == null) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(err ?? 'Admin password updated!'),
                            backgroundColor:
                                err != null ? AppTheme.error : AppTheme.success,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
              child: Text(updating ? 'Updating...' : 'Update'),
            ),
          ],
        ),
      ),
    );
  }

  void _openStorefront() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (widget.onOpenStorefront != null) {
      widget.onOpenStorefront!();
    } else {
      widget.appState.exitAdminSession();
    }
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Logout Admin?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Return to the sign-in screen?',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    await widget.appState.logout();
  }

  @override
  Widget build(BuildContext context) {
    final memBytes = _decodedProfileBytes();
    final name = widget.appState.userName.isNotEmpty
        ? widget.appState.userName
        : 'Store Admin';
    final email = widget.appState.userEmail.isNotEmpty
        ? widget.appState.userEmail
        : AppState.adminEmail;
    final phone = widget.appState.userPhone.isNotEmpty
        ? widget.appState.userPhone
        : 'Not set';
    final roleLabel = widget.appState.adminRoleLabel;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'A';

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Admin Profile',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppTheme.primaryDark, AppTheme.primary],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    GestureDetector(
                      onTap: () => _openPhotoPreview(name),
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.14),
                          border: Border.all(
                            color: AppTheme.secondary,
                            width: 2.5,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _profilePhoto != null
                            ? Image.file(_profilePhoto!, fit: BoxFit.cover)
                            : (memBytes != null
                                ? Image.memory(
                                    memBytes,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                  )
                                : Center(
                                    child: Text(
                                      initial,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 32,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  )),
                      ),
                    ),
                    GestureDetector(
                      onTap: _pickPhoto,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppTheme.secondary,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.primaryDark, width: 2),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 14,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  email,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.secondary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppTheme.secondary.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    'ADMIN • ${roleLabel.toUpperCase()}',
                    style: const TextStyle(
                      color: AppTheme.secondaryLight,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.divider),
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Admin Account Details',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (_isEditing) ...[
                        TextButton(
                          onPressed: _isSaving
                              ? null
                              : () {
                                  setState(() {
                                    _isEditing = false;
                                    _syncFromAppState();
                                  });
                                },
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      GestureDetector(
                        onTap: _isSaving
                            ? null
                            : () {
                                if (_isEditing) {
                                  _saveInlineProfile();
                                } else {
                                  setState(() => _isEditing = true);
                                }
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _isEditing
                                ? AppTheme.primary
                                : AppTheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isEditing
                                    ? Icons.check_rounded
                                    : Icons.edit_outlined,
                                size: 13,
                                color:
                                    _isEditing ? Colors.white : AppTheme.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _isSaving
                                    ? 'Saving...'
                                    : (_isEditing ? 'Save' : 'Edit'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _isEditing
                                      ? Colors.white
                                      : AppTheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: AppTheme.divider),
                  const SizedBox(height: 10),
                  _detailRow(
                    icon: Icons.badge_outlined,
                    label: 'Name',
                    displayValue: name,
                    controller: _nameCtrl,
                    keyboardType: TextInputType.name,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter admin name'
                        : null,
                  ),
                  _detailRow(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    displayValue: email,
                    controller: _emailCtrl,
                    readOnly: true,
                  ),
                  _detailRow(
                    icon: Icons.phone_rounded,
                    label: 'Phone',
                    displayValue: phone,
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.number,
                    isPhone: true,
                  ),
                  _detailRow(
                    icon: Icons.admin_panel_settings_outlined,
                    label: 'Role',
                    displayValue: roleLabel,
                    controller: _roleCtrl,
                    keyboardType: TextInputType.text,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter role title'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.divider),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _statItem(
                  widget.appState.isLoadingProducts
                      ? '–'
                      : '${widget.appState.products.length}',
                  'Catalog Items',
                ),
                Container(width: 1, height: 32, color: AppTheme.divider),
                _statItem(
                  widget.appState.isLoadingUsers &&
                          widget.appState.registeredUsers.isEmpty
                      ? '–'
                      : '${widget.appState.registeredUsersCount}',
                  'Registered Users',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.divider),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.lock_outline_rounded,
                    color: AppTheme.primary,
                  ),
                  title: const Text(
                    'Change Password',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Update your Firebase admin login password',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showChangePasswordDialog,
                ),
                const Divider(height: 1, indent: 56, color: AppTheme.divider),
                ListTile(
                  leading: const Icon(
                    Icons.storefront_rounded,
                    color: AppTheme.primaryDark,
                  ),
                  title: const Text(
                    'View Storefront',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Preview catalog as a customer',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _openStorefront,
                ),
                const Divider(height: 1, indent: 56, color: AppTheme.divider),
                ListTile(
                  leading: const Icon(
                    Icons.logout_rounded,
                    color: AppTheme.error,
                  ),
                  title: const Text(
                    'Logout',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.error,
                    ),
                  ),
                  onTap: _confirmLogout,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String displayValue,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    bool readOnly = false,
    bool isPhone = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppTheme.primary),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: _isEditing && !readOnly
                ? TextFormField(
                    controller: controller,
                    keyboardType:
                        isPhone ? TextInputType.number : keyboardType,
                    maxLength: isPhone ? 10 : null,
                    inputFormatters: isPhone
                        ? [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ]
                        : null,
                    validator: isPhone
                        ? (v) => (v == null || v.trim().isEmpty)
                            ? null
                            : PhoneUtils.validateTenDigit(v)
                        : validator,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: isPhone ? '10-digit phone' : 'Enter $label',
                      counterText: '',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 5,
                        horizontal: 8,
                      ),
                      border: const UnderlineInputBorder(
                        borderSide: BorderSide(color: AppTheme.divider),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: AppTheme.primary),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Text(
                          displayValue,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (readOnly && _isEditing)
                        const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: 13,
                            color: AppTheme.textLight,
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String value, String label) => Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      );
}
