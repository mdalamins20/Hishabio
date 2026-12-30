import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/profile_manager.dart';
import '../../services/auto_sync_service.dart';
import '../../services/shared_profile_service.dart';

class ProfileShareScreen extends ConsumerStatefulWidget {
  final String profileId;

  const ProfileShareScreen({super.key, required this.profileId});

  @override
  ConsumerState<ProfileShareScreen> createState() => _ProfileShareScreenState();
}

class _ProfileShareScreenState extends ConsumerState<ProfileShareScreen> {
  final TextEditingController _emailController = TextEditingController();
  GoogleSignInAccount? _googleAccount;
  List<SharedMemberInfo> _members = const [];
  bool _isCheckingAuth = true;
  bool _isBusy = false;
  bool _isLoadingMembers = false;
  String _inviteRole = 'editor';
  String _codeJoinRole = 'editor';

  @override
  void initState() {
    super.initState();
    _initStateAsync();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  ProfileInfo? _currentProfile() {
    final profiles = ref.read(profileManagerProvider).profiles;
    for (final p in profiles) {
      if (p.id == widget.profileId) return p;
    }
    return null;
  }

  Future<void> _initStateAsync() async {
    final service = ref.read(sharedProfileServiceProvider);
    final account = await service.currentUser;
    if (!mounted) return;
    setState(() {
      _googleAccount = account;
      _isCheckingAuth = false;
    });
    final profile = _currentProfile();
    if (account != null && profile != null && profile.isShared) {
      await _loadMembers(profile);
    }
  }

  Future<void> _signInGoogle() async {
    setState(() => _isBusy = true);
    final service = ref.read(sharedProfileServiceProvider);
    final account = await service.signIn();
    if (!mounted) return;
    setState(() {
      _googleAccount = account;
      _isBusy = false;
    });
    if (account == null) {
      _showSnack('Google Sign-In was cancelled.', isError: true);
    } else {
      final profile = _currentProfile();
      if (profile != null && profile.isShared) {
        await _loadMembers(profile);
      }
    }
  }

  Future<void> _loadMembers(ProfileInfo profile) async {
    setState(() => _isLoadingMembers = true);
    final list = await ref.read(sharedProfileServiceProvider).listMembers(profile);
    if (!mounted) return;
    setState(() {
      _members = list;
      _isLoadingMembers = false;
    });
  }

  Future<void> _enableSharing(ProfileInfo profile) async {
    setState(() => _isBusy = true);
    final service = ref.read(sharedProfileServiceProvider);
    final updated = await service.enableSharing(
      profile,
      allowCodeJoin: true,
      codeJoinRole: _codeJoinRole,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (updated != null) {
      _showSnack('Family Share enabled! Live encrypted sync is now active.');
      await _loadMembers(updated);
    } else {
      _showSnack(service.lastError ?? 'Failed to enable sharing.', isError: true);
    }
  }

  Future<void> _sendGmailInvite(ProfileInfo profile) async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showSnack('Please enter a valid Gmail address.', isError: true);
      return;
    }

    setState(() => _isBusy = true);
    final service = ref.read(sharedProfileServiceProvider);
    final ok = await service.inviteByGmail(profile, email, role: _inviteRole);
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      _emailController.clear();
      _showSnack('Invite sent to $email (${_inviteRole == 'viewer' ? 'View Only' : 'Editor'})!');
      await _loadMembers(profile);
    } else {
      _showSnack(service.lastError ?? 'Could not send invite.', isError: true);
    }
  }

  Future<void> _toggleCodeJoin(ProfileInfo profile, bool enabled) async {
    setState(() => _isBusy = true);
    final service = ref.read(sharedProfileServiceProvider);
    final updated = await service.setCodeJoinEnabled(
      profile,
      enabled: enabled,
      role: _codeJoinRole,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (updated != null) {
      _showSnack(enabled ? 'Code & QR joining enabled' : 'Switched to Gmail Invite only');
    } else {
      _showSnack(service.lastError ?? 'Failed to update setting.', isError: true);
    }
  }

  Future<void> _rotateKey(ProfileInfo profile) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset Share Code & QR?'),
        content: const Text(
          'This generates a brand-new AES-256 security key. Old Share Codes and QR codes will stop working immediately.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryColor, foregroundColor: Colors.white),
            child: const Text('Reset Key'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isBusy = true);
    final service = ref.read(sharedProfileServiceProvider);
    final updated = await service.rotateShareKey(profile);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (updated != null) {
      _showSnack('New Share Code & QR generated!');
      await _loadMembers(updated);
    } else {
      _showSnack(service.lastError ?? 'Could not rotate security key.', isError: true);
    }
  }

  Future<void> _syncNow(ProfileInfo profile) async {
    setState(() => _isBusy = true);
    final result = await ref.read(sharedProfileServiceProvider).syncSharedProfile(profile, pushLocalChanges: true);
    if (!mounted) return;
    setState(() => _isBusy = false);
    _showSnack(result.message, isError: !result.success);
    if (result.success) {
      await _loadMembers(_currentProfile() ?? profile);
    }
  }

  Future<void> _confirmStopOrLeave(ProfileInfo profile) async {
    final isOwner = profile.isSharedOwner;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(isOwner ? 'Stop Sharing Profile?' : 'Leave Shared Profile?'),
        content: Text(
          isOwner
              ? 'All invited family members will lose access to "${profile.name}". Your local data remains completely safe on your phone.'
              : 'You will stop receiving updates from "${profile.name}".',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: Text(isOwner ? 'Stop Sharing' : 'Leave'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    final service = ref.read(sharedProfileServiceProvider);
    final ok = await service.stopSharingOrLeave(
          profile,
          deleteLocalProfile: !isOwner,
        );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (ok) {
      _showSnack(isOwner ? 'Profile sharing stopped.' : 'Left shared profile.');
      if (!isOwner) Navigator.maybePop(context);
    } else {
      _showSnack(service.lastError ?? 'Could not complete action.', isError: true);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  String _formatSyncTime(String? iso) {
    if (iso == null || iso.isEmpty) return 'Not synced yet';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return 'Synced recently';
    return DateFormat('MMM d, h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileManagerProvider);
    final isSyncingGlobal = ref.watch(sharedSyncInProgressProvider);
    final theme = Theme.of(context);

    final profile = profileState.profiles.cast<ProfileInfo?>().firstWhere(
          (p) => p?.id == widget.profileId,
          orElse: () => null,
        );

    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile Share')),
        body: const Center(child: Text('Profile not found.')),
      );
    }

    final shareCode = ref.read(sharedProfileServiceProvider).buildShareCode(profile, role: _codeJoinRole);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: theme.colorScheme.onSurface,
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: Text(
          'FAMILY & PROFILE SHARE',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.8,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ),
      body: _isCheckingAuth
          ? const Center(child: CircularProgressIndicator())
          : _googleAccount == null
              ? _buildSignInRequired(theme)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  children: [
                    _buildProfileHeaderCard(profile, theme, isSyncingGlobal),
                    const SizedBox(height: 20),
                    if (!profile.isShared) ...[
                      _buildEnableSharingCard(profile, theme),
                    ] else ...[
                      if (profile.isSharedOwner) ...[
                        _buildGmailInviteCard(profile, theme),
                        const SizedBox(height: 20),
                        if (shareCode != null) ...[
                          _buildQrAndCodeCard(profile, shareCode, theme),
                          const SizedBox(height: 20),
                        ],
                      ],
                      _buildMembersCard(profile, theme),
                      const SizedBox(height: 24),
                      _buildStopOrLeaveButton(profile, theme),
                    ],
                  ],
                ),
    );
  }

  Widget _buildSignInRequired(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: theme.cardTheme.color,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A3D62).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_done_rounded, size: 36, color: Color(0xFF0A3D62)),
              ),
              const SizedBox(height: 16),
              Text(
                'Connect Google Account',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Sign in once with Google for instant real-time AES-256 Family Share. Your personal profiles stay on your 15 GB Google Drive.',
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant, height: 1.45),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isBusy ? null : _signInGoogle,
                  icon: const Icon(Icons.login_rounded),
                  label: Text(_isBusy ? 'Connecting...' : 'Sign in with Google'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0A3D62),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeaderCard(ProfileInfo profile, ThemeData theme, bool isSyncingGlobal) {
    final roleLabel = !profile.isShared
        ? 'PRIVATE PROFILE'
        : profile.isSharedOwner
            ? 'SHARED • OWNER'
            : profile.isReadOnlyViewer
                ? 'SHARED • VIEW ONLY'
                : 'SHARED • EDITOR';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0A3D62),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A3D62).withValues(alpha: 0.22),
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
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  profile.isShared ? Icons.groups_rounded : Icons.lock_outline_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        roleLabel,
                        style: const TextStyle(
                          color: Color(0xFF4ADE80),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      profile.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (profile.isShared) ...[
            const SizedBox(height: 16),
            Divider(color: Colors.white.withValues(alpha: 0.15), height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.sync_rounded, size: 16, color: Colors.white.withValues(alpha: 0.78)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Last synced: ${_formatSyncTime(profile.lastSharedSyncAt)}',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12.5),
                  ),
                ),
                SizedBox(
                  height: 36,
                  child: ElevatedButton.icon(
                    onPressed: (_isBusy || isSyncingGlobal) ? null : () => _syncNow(profile),
                    icon: (_isBusy || isSyncingGlobal)
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0A3D62)),
                          )
                        : const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Sync Now', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0A3D62),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEnableSharingCard(ProfileInfo profile, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Share with Family or Partners',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Only "${profile.name}" will sync live using GZip + AES-256 encryption. Your personal profiles stay 100% private on Google Drive.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant, height: 1.45, fontSize: 13.5),
          ),
          const SizedBox(height: 16),
          _buildFeatureBullet(Icons.verified_user_outlined, 'GZip + AES-256 encrypted real-time family sync', theme),
          const SizedBox(height: 8),
          _buildFeatureBullet(Icons.merge_type_rounded, 'Smart conflict-free merge across multiple phones', theme),
          const SizedBox(height: 8),
          _buildFeatureBullet(Icons.qr_code_2_rounded, 'Invite by Gmail, Share Code, or instant QR Code', theme),
          const SizedBox(height: 20),
          Text(
            'Default role for Code / QR join',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          _buildRoleSelector(
            selected: _codeJoinRole,
            onChanged: (val) => setState(() => _codeJoinRole = val),
            theme: theme,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _isBusy ? null : () => _enableSharing(profile),
              icon: _isBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.share_rounded),
              label: Text(
                _isBusy ? 'Creating Encrypted Share...' : 'Enable Family Share',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0A3D62),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGmailInviteCard(ProfileInfo profile, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.mail_outline_rounded, size: 20, color: Color(0xFF0A3D62)),
              const SizedBox(width: 8),
              Text(
                'Invite via Gmail',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Enter a family member\'s Gmail. The invite appears instantly inside their Hishabio app (Gmail Invites tab).',
            style: TextStyle(fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              hintText: 'familymember@gmail.com',
              prefixIcon: const Icon(Icons.alternate_email_rounded, size: 20),
              filled: true,
              fillColor: theme.scaffoldBackgroundColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildRoleSelector(
            selected: _inviteRole,
            onChanged: (val) => setState(() => _inviteRole = val),
            theme: theme,
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isBusy ? null : () => _sendGmailInvite(profile),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Send Gmail Invite', style: TextStyle(fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0A3D62),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQrAndCodeCard(ProfileInfo profile, String shareCode, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2_rounded, size: 20, color: Color(0xFF0A3D62)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Share Code & QR Code',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Switch(
                value: profile.allowCodeJoin,
                activeThumbColor: const Color(0xFF0A3D62),
                onChanged: _isBusy ? null : (val) => _toggleCodeJoin(profile, val),
              ),
            ],
          ),
          Text(
            profile.allowCodeJoin
                ? 'Anyone with this encrypted QR or Share Code can join immediately.'
                : 'Code/QR open join is off. Only invited Gmail accounts can use this QR/Code.',
            style: TextStyle(fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
          ),
          if (profile.allowCodeJoin) ...[
            const SizedBox(height: 12),
            _buildRoleSelector(
              selected: _codeJoinRole,
              onChanged: (val) async {
                setState(() => _codeJoinRole = val);
                await _toggleCodeJoin(profile, true);
              },
              theme: theme,
            ),
          ],
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: QrImageView(
                data: shareCode,
                version: QrVersions.auto,
                size: 196,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF0A3D62),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: Text(
              shareCode,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: shareCode));
                      _showSnack('Share Code copied to clipboard!');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy Code', style: TextStyle(fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0A3D62),
                      side: const BorderSide(color: Color(0xFF0A3D62)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      SharePlus.instance.share(
                        ShareParams(
                          text: 'Join my "${profile.name}" profile on Hishabio!\n\n'
                              'Open Hishabio → Profiles → Join Shared Profile → Paste this Share Code:\n\n$shareCode',
                          subject: 'Hishabio Family Share Invite — ${profile.name}',
                        ),
                      );
                    },
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share', style: TextStyle(fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0A3D62),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _isBusy ? null : () => _rotateKey(profile),
              icon: const Icon(Icons.key_rounded, size: 16),
              label: const Text('Reset Share Code / Rotate AES Key', style: TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersCard(ProfileInfo profile, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.people_alt_outlined, size: 20, color: Color(0xFF0A3D62)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Members (${_members.length})',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: _isLoadingMembers ? null : () => _loadMembers(profile),
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          if (_isLoadingMembers)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
            )
          else if (_members.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No invited Gmail members yet. Invite via Gmail or share your QR / Code above.',
                style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else
            ..._members.map((member) {
              final roleColor = member.role == 'owner'
                  ? const Color(0xFF0A3D62)
                  : member.role == 'editor'
                      ? const Color(0xFF059669)
                      : const Color(0xFFD97706);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: roleColor.withValues(alpha: 0.12),
                      backgroundImage: member.photoUrl != null ? NetworkImage(member.photoUrl!) : null,
                      child: member.photoUrl == null
                          ? Text(
                              member.displayName.isNotEmpty ? member.displayName[0].toUpperCase() : '?',
                              style: TextStyle(fontWeight: FontWeight.w800, color: roleColor),
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.displayName,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (member.email.isNotEmpty)
                            Text(
                              member.email,
                              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: roleColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        member.role == 'viewer' ? 'View Only' : member.role.toUpperCase(),
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: roleColor),
                      ),
                    ),
                    if (profile.isSharedOwner && member.role != 'owner')
                      PopupMenuButton<String>(
                        enabled: !_isBusy,
                        onSelected: (action) async {
                          if (_isBusy) return;
                          setState(() => _isBusy = true);
                          final service = ref.read(sharedProfileServiceProvider);
                          bool ok = false;
                          if (action == 'editor' || action == 'viewer') {
                            ok = await service.updateMemberRole(profile, member.permissionId, action);
                            if (!mounted) return;
                            setState(() => _isBusy = false);
                            if (ok) {
                              _showSnack('Updated ${member.displayName} to ${action == 'viewer' ? 'View Only' : 'Editor'}');
                              await _loadMembers(_currentProfile() ?? profile);
                            } else {
                              _showSnack(service.lastError ?? 'Could not update role.', isError: true);
                            }
                          } else if (action == 'remove') {
                            ok = await service.removeMember(profile, member.permissionId);
                            if (!mounted) return;
                            setState(() => _isBusy = false);
                            if (ok) {
                              _showSnack('Removed ${member.displayName}');
                              await _loadMembers(_currentProfile() ?? profile);
                            } else {
                              _showSnack(service.lastError ?? 'Could not remove member.', isError: true);
                            }
                          } else {
                            if (mounted) setState(() => _isBusy = false);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: member.role == 'editor' ? 'viewer' : 'editor',
                            child: Text(member.role == 'editor' ? 'Make View Only' : 'Make Editor'),
                          ),
                          const PopupMenuItem(
                            value: 'remove',
                            child: Text('Remove Access', style: TextStyle(color: Colors.redAccent)),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStopOrLeaveButton(ProfileInfo profile, ThemeData theme) {
    final isOwner = profile.isSharedOwner;
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: _isBusy ? null : () => _confirmStopOrLeave(profile),
        icon: Icon(isOwner ? Icons.link_off_rounded : Icons.exit_to_app_rounded, color: Colors.redAccent),
        label: Text(
          isOwner ? 'Stop Sharing This Profile' : 'Leave Shared Profile',
          style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700),
        ),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.45)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  Widget _buildRoleSelector({
    required String selected,
    required ValueChanged<String> onChanged,
    required ThemeData theme,
  }) {
    Widget chip(String value, String label, IconData icon) {
      final isSelected = selected == value;
      return Expanded(
        child: GestureDetector(
          onTap: _isBusy ? null : () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFF0A3D62) : theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected ? const Color(0xFF0A3D62) : theme.colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: isSelected ? Colors.white : theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('editor', 'Editor', Icons.edit_note_rounded),
        const SizedBox(width: 10),
        chip('viewer', 'View Only', Icons.visibility_outlined),
      ],
    );
  }

  Widget _buildFeatureBullet(IconData icon, String text, ThemeData theme) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF059669)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurface)),
        ),
      ],
    );
  }
}
