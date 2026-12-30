import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../services/shared_profile_service.dart';

class JoinSharedProfileScreen extends ConsumerStatefulWidget {
  const JoinSharedProfileScreen({super.key});

  @override
  ConsumerState<JoinSharedProfileScreen> createState() => _JoinSharedProfileScreenState();
}

class _JoinSharedProfileScreenState extends ConsumerState<JoinSharedProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _codeController = TextEditingController();

  GoogleSignInAccount? _googleAccount;
  List<PendingDriveInvite> _gmailInvites = const [];
  bool _isCheckingAuth = true;
  bool _isJoining = false;
  bool _isLoadingInvites = false;
  int _activeTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted && _activeTabIndex != _tabController.index) {
        setState(() => _activeTabIndex = _tabController.index);
      }
    });
    _initAsync();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _initAsync() async {
    final service = ref.read(sharedProfileServiceProvider);
    final account = await service.currentUser;
    if (!mounted) return;
    setState(() {
      _googleAccount = account;
      _isCheckingAuth = false;
    });
    if (account != null) {
      await _loadGmailInvites();
    }
  }

  Future<void> _signInGoogle() async {
    setState(() => _isJoining = true);
    final account = await ref.read(sharedProfileServiceProvider).signIn();
    if (!mounted) return;
    setState(() {
      _googleAccount = account;
      _isJoining = false;
    });
    if (account != null) {
      await _loadGmailInvites();
    } else {
      _showSnack('Google Sign-In is required to sync shared profiles.', isError: true);
    }
  }

  Future<void> _loadGmailInvites() async {
    setState(() => _isLoadingInvites = true);
    final invites = await ref.read(sharedProfileServiceProvider).fetchPendingGmailInvites();
    if (!mounted) return;
    setState(() {
      _gmailInvites = invites;
      _isLoadingInvites = false;
    });
  }

  Future<void> _joinWithCode(String rawCode) async {
    if (_isJoining) return;
    final trimmed = rawCode.trim();
    if (trimmed.isEmpty) {
      _showSnack('Please enter or paste a Hishabio Share Code.', isError: true);
      return;
    }

    setState(() => _isJoining = true);
    final service = ref.read(sharedProfileServiceProvider);
    final joined = await service.joinByShareCode(trimmed);
    if (!mounted) return;
    setState(() => _isJoining = false);

    if (joined != null) {
      _showSnack('Joined "${joined.name}" successfully!');
      Navigator.pop(context, true);
    } else {
      _showSnack(service.lastError ?? 'Could not join shared profile.', isError: true);
    }
  }

  Future<void> _joinFromInvite(PendingDriveInvite invite) async {
    if (_isJoining) return;
    String? extraCode;

    if (invite.needsShareCodeKey) {
      extraCode = await _promptForShareCode(invite.profileName);
      if (!mounted || extraCode == null || extraCode.trim().isEmpty) return;
    }

    setState(() => _isJoining = true);
    final service = ref.read(sharedProfileServiceProvider);
    final joined = await service.joinFromGmailInvite(invite, shareCodeOverride: extraCode);
    if (!mounted) return;
    setState(() => _isJoining = false);

    if (joined != null) {
      _showSnack('Joined "${joined.name}" successfully!');
      Navigator.pop(context, true);
    } else {
      _showSnack(service.lastError ?? 'Could not join invite.', isError: true);
    }
  }

  Future<String?> _promptForShareCode(String profileName) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Security Key for $profileName'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'This profile has AES-256 Code/QR protection enabled. Paste the Share Code from the owner to unlock:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'HSB1:...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0A3D62), foregroundColor: Colors.white),
            child: const Text('Unlock & Join'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      setState(() => _codeController.text = text);
    } else {
      _showSnack('Clipboard is empty.', isError: true);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
          'JOIN SHARED PROFILE',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.8,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
        bottom: _googleAccount != null
            ? TabBar(
                controller: _tabController,
                labelColor: const Color(0xFF0A3D62),
                unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                indicatorColor: const Color(0xFF0A3D62),
                indicatorWeight: 3,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                tabs: const [
                  Tab(icon: Icon(Icons.qr_code_scanner_rounded, size: 20), text: 'Scan QR'),
                  Tab(icon: Icon(Icons.vpn_key_outlined, size: 20), text: 'Share Code'),
                  Tab(icon: Icon(Icons.mail_outline_rounded, size: 20), text: 'Gmail Invites'),
                ],
              )
            : null,
      ),
      body: _isCheckingAuth
          ? const Center(child: CircularProgressIndicator())
          : _googleAccount == null
              ? _buildSignInPrompt(theme)
              : Stack(
                  children: [
                    TabBarView(
                      controller: _tabController,
                      children: [
                        _buildQrScannerTab(theme),
                        _buildShareCodeTab(theme),
                        _buildGmailInvitesTab(theme),
                      ],
                    ),
                    if (_isJoining)
                      Container(
                        color: Colors.black.withValues(alpha: 0.45),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                            decoration: BoxDecoration(
                              color: theme.cardTheme.color,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(color: Color(0xFF0A3D62)),
                                SizedBox(height: 16),
                                Text(
                                  'Decrypting & syncing shared profile...',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  Widget _buildSignInPrompt(ThemeData theme) {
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
                child: const Icon(Icons.group_add_rounded, size: 36, color: Color(0xFF0A3D62)),
              ),
              const SizedBox(height: 16),
              Text(
                'Sign in to Join Family Profile',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Connect your Google account so Hishabio can verify your identity and sync shared family profiles live.',
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant, height: 1.45),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isJoining ? null : _signInGoogle,
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Sign in with Google', style: TextStyle(fontWeight: FontWeight.w700)),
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

  Widget _buildQrScannerTab(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            'Point your camera at the owner\'s Hishabio QR Code',
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13.5),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _activeTabIndex == 0
                ? _QrScannerPane(
                    isBusy: _isJoining,
                    onCodeDetected: (code) => _joinWithCode(code),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: () => _tabController.animateTo(1),
            icon: const Icon(Icons.paste_rounded, size: 18),
            label: const Text('Have a Share Code instead? Paste it here'),
          ),
        ],
      ),
    );
  }

  Widget _buildShareCodeTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Container(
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
              'Enter Hishabio Share Code',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Paste the encrypted code (starts with HSB1:) sent by the profile owner on WhatsApp or message.',
              style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant, height: 1.45),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _codeController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'HSB1:eyJmIjoi...',
                filled: true,
                fillColor: theme.scaffoldBackgroundColor,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _pasteClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: const Text('Paste', style: TextStyle(fontWeight: FontWeight.w700)),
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
                  flex: 2,
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _isJoining ? null : () => _joinWithCode(_codeController.text),
                      icon: const Icon(Icons.group_add_rounded, size: 18),
                      label: const Text('Join Profile', style: TextStyle(fontWeight: FontWeight.w700)),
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
          ],
        ),
      ),
    );
  }

  Widget _buildGmailInvitesTab(ThemeData theme) {
    return RefreshIndicator(
      onRefresh: _loadGmailInvites,
      color: const Color(0xFF0A3D62),
      child: _isLoadingInvites
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0A3D62)))
          : _gmailInvites.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const SizedBox(height: 48),
                    Icon(Icons.mark_email_read_outlined, size: 54, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45)),
                    const SizedBox(height: 16),
                    Text(
                      'No Pending Gmail Invites',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Signed in as ${_googleAccount?.email ?? ''}.\nAsk the profile owner to invite your Gmail address, then pull down to refresh.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant, height: 1.5),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: _gmailInvites.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final invite = _gmailInvites[index];
                    final roleColor = invite.role == 'viewer' ? const Color(0xFFD97706) : const Color(0xFF059669);
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.cardTheme.color,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A3D62).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.family_restroom_rounded, color: Color(0xFF0A3D62)),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  invite.profileName,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'By ${invite.ownerName}',
                                  style: TextStyle(fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: roleColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    invite.role == 'viewer' ? 'VIEW ONLY' : 'EDITOR',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: roleColor),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 40,
                            child: ElevatedButton(
                              onPressed: invite.alreadyJoined ? null : () => _joinFromInvite(invite),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0A3D62),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text(invite.alreadyJoined ? 'Joined' : 'Join'),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

/// Isolated camera lifecycle widget so switching tabs cleanly starts/stops MobileScanner.
class _QrScannerPane extends StatefulWidget {
  final bool isBusy;
  final ValueChanged<String> onCodeDetected;

  const _QrScannerPane({
    required this.isBusy,
    required this.onCodeDetected,
  });

  @override
  State<_QrScannerPane> createState() => _QrScannerPaneState();
}

class _QrScannerPaneState extends State<_QrScannerPane> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _torchOn = false;
  DateTime? _lastTrigger;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (widget.isBusy) return;
              final now = DateTime.now();
              if (_lastTrigger != null && now.difference(_lastTrigger!) < const Duration(seconds: 3)) {
                return;
              }
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue;
                if (raw != null && raw.contains(SharedInvitePayload.prefix)) {
                  _lastTrigger = now;
                  widget.onCodeDetected(raw);
                  break;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 3),
              ),
            ),
          ),
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton.small(
              heroTag: 'qr_torch_btn',
              backgroundColor: Colors.black.withValues(alpha: 0.6),
              foregroundColor: Colors.white,
              onPressed: () async {
                try {
                  await _controller.toggleTorch();
                  if (mounted) setState(() => _torchOn = !_torchOn);
                } catch (_) {}
              },
              child: Icon(_torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded),
            ),
          ),
        ],
      ),
    );
  }
}
