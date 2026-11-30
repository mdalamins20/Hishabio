import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../providers/profile_manager.dart';
import '../../services/google_drive_service.dart';
import 'onboarding_profile_screen.dart';

class WelcomeOptionsScreen extends ConsumerStatefulWidget {
  const WelcomeOptionsScreen({super.key});

  @override
  ConsumerState<WelcomeOptionsScreen> createState() => _WelcomeOptionsScreenState();
}

class _WelcomeOptionsScreenState extends ConsumerState<WelcomeOptionsScreen> {
  bool _isLoading = false;
  bool _agreedToTerms = false;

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

  Future<void> _handleCloudBackup() async {
    setState(() => _isLoading = true);
    
    try {
      final googleService = ref.read(googleDriveServiceProvider);
      final account = await googleService.signIn();
      
      if (account != null) {
        // 1. Try to download backup
        final backupData = await googleService.downloadBackup();
        
        String? localImagePath;
        if (account.photoUrl != null) {
          if (kIsWeb) {
            // On Web, just use the URL directly, because local file system isn't available
            localImagePath = account.photoUrl;
          } else {
            try {
              final response = await http.get(Uri.parse(account.photoUrl!));
              if (response.statusCode == 200) {
                final directory = await getApplicationDocumentsDirectory();
                localImagePath = '${directory.path}/profile_${DateTime.now().millisecondsSinceEpoch}.jpg';
                final file = File(localImagePath);
                await file.writeAsBytes(response.bodyBytes);
              }
            } catch (e) {
              debugPrint('Image download failed: $e');
            }
          }
        }

        if (backupData != null) {
          // Restore existing backup
          final success = await googleService.restoreDataFromJson(backupData);
          if (success && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Backup Restored Successfully!'),
                backgroundColor: Colors.green,
              ),
            );
            
            // Update active profile with Google's name and image if available
            final activeProfile = ref.read(profileManagerProvider).activeProfile;
            if (activeProfile != null) {
              await ref.read(profileManagerProvider.notifier).editProfile(
                activeProfile.id,
                account.displayName ?? activeProfile.name,
                iconCodePoint: activeProfile.iconCodePoint,
                imagePath: localImagePath ?? activeProfile.imagePath,
              );
            }
          } else if (!success && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(googleService.lastError ?? 'Failed to restore backup.'),
                backgroundColor: Colors.red,
              ),
            );
          }
        } else {
          // No backup found. Create a new profile based on Google Account!
          await ref.read(profileManagerProvider.notifier).addProfile(
            account.displayName ?? 'My Profile',
            imagePath: localImagePath,
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Connected with Google. Created new profile.'),
              ),
            );
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(googleService.lastError ?? 'Google Sign-In failed or was cancelled.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  // Logo and Welcome Text
                  Center(
                    child: ClipOval(
                      child: Image.asset(
                        'assets/logo.png',
                        height: 100,
                        width: 100,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => 
                          Icon(Icons.account_balance_wallet, size: 100, color: theme.colorScheme.primary),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Welcome to Hishabio',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Choose how you want to store your financial data.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Spacer(),
                  
                  // Agreement Checkbox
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

                  // Cloud Backup Button
                  ElevatedButton.icon(
                    onPressed: _agreedToTerms ? _handleCloudBackup : null,
                    icon: const Icon(Icons.cloud_sync, size: 24),
                    label: const Text(
                      'Enable Cloud Backup',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                  ),
                  
                  const SizedBox(height: 16),
                  
                  // Continue Offline Button
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const OnboardingProfileScreen()),
                      );
                    },
                    icon: Icon(Icons.offline_pin_outlined, size: 24, color: theme.colorScheme.primary),
                    label: Text(
                      'Continue Offline',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(color: theme.colorScheme.primary, width: 2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
      ),
    );
  }
}
