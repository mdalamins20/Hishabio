import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../../providers/profile_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/google_drive_service.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../providers/sync_logs_provider.dart';
import 'package:intl/intl.dart';
import 'sync_log_details_screen.dart';

class CloudSyncScreen extends ConsumerStatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  ConsumerState<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends ConsumerState<CloudSyncScreen> {
  bool _isLoading = true;
  GoogleSignInAccount? _account;
  bool _agreedToTerms = false;

  @override
  void initState() {
    super.initState();
    _checkCurrentUser();
  }

  Future<void> _updateProfilePictureIfNeeded(GoogleSignInAccount account) async {
    final profileState = ref.read(profileManagerProvider);
    final activeProfile = profileState.activeProfile;
    
    // Only update photo if personal profile doesn't have one yet; never overwrite custom/shared profile names!
    if (activeProfile != null && !activeProfile.isShared && activeProfile.imagePath == null && account.photoUrl != null) {
      String? imagePath;
      try {
        final response = await http.get(Uri.parse(account.photoUrl!));
        if (response.statusCode == 200) {
          final directory = await getApplicationDocumentsDirectory();
          imagePath = '${directory.path}/profile_${DateTime.now().millisecondsSinceEpoch}.jpg';
          final file = File(imagePath);
          await file.writeAsBytes(response.bodyBytes);
        }
      } catch (e) {
        debugPrint('Failed to download Google profile picture: $e');
      }
      if (imagePath != null) {
        await ref.read(profileManagerProvider.notifier).editProfile(
          activeProfile.id,
          activeProfile.name,
          iconCodePoint: activeProfile.iconCodePoint,
          imagePath: imagePath,
        );
      }
    }
  }

  Future<void> _checkCurrentUser() async {
    final service = ref.read(googleDriveServiceProvider);
    final account = await service.currentUser;
    if (account != null) {
      await _updateProfilePictureIfNeeded(account);
    }
    if (!mounted) return;
    setState(() {
      _account = account;
      _isLoading = false;
    });
  }

  Future<void> _signIn() async {
    setState(() => _isLoading = true);
    final service = ref.read(googleDriveServiceProvider);
    final account = await service.signIn();
    if (account != null) {
      await _updateProfilePictureIfNeeded(account);
    } else if (mounted && service.lastError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(service.lastError!),
          backgroundColor: Colors.red,
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _account = account;
      _isLoading = false;
    });
  }

  Future<void> _signOut() async {
    setState(() => _isLoading = true);
    final service = ref.read(googleDriveServiceProvider);
    await service.signOut();
    if (!mounted) return;
    setState(() {
      _account = null;
      _isLoading = false;
    });
  }

  Future<void> _backupData() async {
    setState(() => _isLoading = true);
    final service = ref.read(googleDriveServiceProvider);
    final success = await service.backupData(forceFullSync: true);
    if (!mounted) return;
    setState(() => _isLoading = false);
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? 'Backup successful!' : 'Backup failed.'),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _restoreData() async {
    setState(() => _isLoading = true);
    final service = ref.read(googleDriveServiceProvider);
    final data = await service.downloadBackup();
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No backup found or restore failed.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final success = await service.restoreDataFromJson(data);
    
    if (!mounted) return;
    
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data restored successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to restore data. Check format.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
  void _showAgreementDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.gpp_good_rounded, color: Colors.green),
            SizedBox(width: 8),
            Expanded(child: Text('Cloud Backup Agreement', style: TextStyle(fontSize: 18))),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('By signing in with Google, you agree to the following terms:', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 16),
              Text('• Isolated Storage: Hishabio will only create and access its own specific appData folder inside your Google Drive. It CANNOT see, read, or modify any of your personal files, photos, or documents.'),
              SizedBox(height: 8),
              Text('• Local First: Your data is still stored securely on your device. Google Drive is only used as a safe, private backup vault.'),
              SizedBox(height: 8),
              Text('• Total Control: You can revoke this access at any time from your Google Account settings.'),
              SizedBox(height: 8),
              Text('• No Liability: The developer is not responsible for data loss due to Google Drive syncing errors, deleted backups, or compromised Google accounts.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Understand & Close'),
          ),
        ],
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
        systemOverlayStyle: theme.brightness == Brightness.dark 
            ? SystemUiOverlayStyle.light 
            : SystemUiOverlayStyle.dark,
        title: Text(
          'CLOUD BACKUP',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.cloud_sync,
                    size: 80,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  if (_account == null) ...[
                    const Text(
                      'Secure your data in Google Drive',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Connect your Google account to enable cloud backup and restore your data anytime, anywhere.',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _agreedToTerms,
                            onChanged: (value) {
                              setState(() {
                                _agreedToTerms = value ?? false;
                              });
                            },
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: _showAgreementDialog,
                              child: Text.rich(
                                TextSpan(
                                  text: 'I understand and agree to the ',
                                  style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                                  children: [
                                    TextSpan(
                                      text: 'Cloud Backup Agreement',
                                      style: TextStyle(
                                        color: theme.colorScheme.primary,
                                        fontWeight: FontWeight.bold,
                                        decoration: TextDecoration.underline,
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
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _agreedToTerms ? _signIn : null,
                      icon: const Icon(Icons.login),
                      label: const Text('Sign in with Google'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 56),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.cardTheme.color,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: theme.colorScheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundImage: _account!.photoUrl != null
                                ? NetworkImage(_account!.photoUrl!)
                                : null,
                            child: _account!.photoUrl == null
                                ? const Icon(Icons.person)
                                : null,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _account!.displayName ?? 'User',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  _account!.email,
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.logout, color: Colors.red),
                            onPressed: _signOut,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 40),
                    ElevatedButton.icon(
                      onPressed: _backupData,
                      icon: const Icon(Icons.cloud_upload),
                      label: const Text('Backup Now'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 56),
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _restoreData,
                      icon: const Icon(Icons.cloud_download),
                      label: const Text('Restore Data'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 56),
                        backgroundColor: theme.cardTheme.color,
                        foregroundColor: theme.colorScheme.onSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Recent Sync Activity',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: Consumer(
                        builder: (context, ref, child) {
                          final logs = ref.watch(syncLogsProvider);
                          
                          if (logs.isEmpty) {
                            return const Center(
                              child: Text('No sync history found.', style: TextStyle(color: Colors.grey)),
                            );
                          }
                          
                          return ListView.builder(
                            itemCount: logs.length,
                            itemBuilder: (context, index) {
                              final log = logs[index];
                              final isSuccess = log.isSuccess;
                              
                              return Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                                ),
                                child: ListTile(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => SyncLogDetailsScreen(log: log),
                                      ),
                                    );
                                  },
                                  leading: CircleAvatar(
                                    backgroundColor: isSuccess ? Colors.green.withValues(alpha: 0.1) : Colors.red.withValues(alpha: 0.1),
                                    child: Icon(
                                      log.operationType == 'Backup' ? Icons.cloud_upload : Icons.cloud_download,
                                      color: isSuccess ? Colors.green : Colors.red,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text('${log.operationType} ${isSuccess ? "Successful" : "Failed"}'),
                                  subtitle: Text(DateFormat('MMM dd, hh:mm a').format(log.timestamp)),
                                  trailing: const Icon(Icons.chevron_right),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
