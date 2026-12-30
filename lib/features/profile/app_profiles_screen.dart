import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../providers/profile_manager.dart';

import '../../core/theme/app_theme.dart';
import '../settings/settings_screen.dart';
import 'profile_share_screen.dart';
import 'join_shared_profile_screen.dart';
import '../../services/shared_profile_service.dart';
import '../../services/shared_sync_metadata.dart';


class AppProfilesScreen extends ConsumerStatefulWidget {
  const AppProfilesScreen({super.key});

  @override
  ConsumerState<AppProfilesScreen> createState() => _AppProfilesScreenState();
}

class _AppProfilesScreenState extends ConsumerState<AppProfilesScreen> {
  final List<IconData> _availableIcons = [
    Icons.person_rounded,
    Icons.work_rounded,
    Icons.family_restroom_rounded,
    Icons.pets_rounded,
    Icons.flight_takeoff_rounded,
    Icons.shopping_bag_rounded,
    Icons.favorite_rounded,
    Icons.school_rounded,
    Icons.business_center_rounded,
    Icons.home_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.savings_rounded,
  ];

  void _showAddEditProfileSheet(BuildContext context, {ProfileInfo? profileToEdit}) {
    final nameController = TextEditingController(text: profileToEdit?.name ?? '');
    IconData selectedIcon = _availableIcons.first;
    String? selectedImagePath = profileToEdit?.imagePath;
    
    if (profileToEdit?.iconCodePoint != null) {
      final matchedIcon = _availableIcons.cast<IconData?>().firstWhere(
        (icon) => icon?.codePoint == profileToEdit!.iconCodePoint,
        orElse: () => null,
      );
      if (matchedIcon != null) {
        selectedIcon = matchedIcon;
      } else {
        // ignore: non_const_argument_for_const_parameter
        selectedIcon = IconData(profileToEdit!.iconCodePoint!, fontFamily: 'MaterialIcons');
      }
    }

    final ImagePicker picker = ImagePicker();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            final isDark = theme.brightness == Brightness.dark;
            final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

            Future<void> pickImage(ImageSource source) async {
              try {
                final XFile? pickedFile = await picker.pickImage(source: source, maxWidth: 800, maxHeight: 800);
                if (pickedFile != null) {
                  final appDir = await getApplicationDocumentsDirectory();
                  final fileName = 'profile_${const Uuid().v4()}.jpg';
                  final savedImage = await File(pickedFile.path).copy('${appDir.path}/$fileName');
                  if (!context.mounted) return;
                  setState(() {
                    selectedImagePath = savedImage.path;
                  });
                }
              } catch (e) {
                debugPrint("Error picking image: $e");
              }
            }

            void showImageSourceActionSheet() {
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                builder: (context) => Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Select Profile Photo', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              pickImage(ImageSource.camera);
                            },
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(color: AppTheme.primaryColor.withValues(alpha: 0.1), shape: BoxShape.circle),
                                  child: const Icon(Icons.camera_alt_rounded, size: 32, color: AppTheme.primaryColor),
                                ),
                                const SizedBox(height: 8),
                                const Text('Camera', style: TextStyle(fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              pickImage(ImageSource.gallery);
                            },
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(color: AppTheme.primaryColor.withValues(alpha: 0.1), shape: BoxShape.circle),
                                  child: const Icon(Icons.photo_library_rounded, size: 32, color: AppTheme.primaryColor),
                                ),
                                const SizedBox(height: 8),
                                const Text('Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              );
            }

            return Container(
              padding: EdgeInsets.only(bottom: bottomPadding + 24, left: 24, right: 24, top: 24),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        profileToEdit == null ? 'Create New Profile' : 'Edit Profile',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF1E293B),
                        ),
                      ),
                      GestureDetector(
                        onTap: showImageSourceActionSheet,
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: isDark ? Colors.grey[800] : Colors.blue[100],
                              backgroundImage: (selectedImagePath != null && selectedImagePath!.startsWith('http'))
                                  ? NetworkImage(selectedImagePath!)
                                  : (selectedImagePath != null && !kIsWeb && File(selectedImagePath!).existsSync()) 
                                      ? FileImage(File(selectedImagePath!)) as ImageProvider
                                      : null,
                              child: (selectedImagePath == null || (!selectedImagePath!.startsWith('http') && (kIsWeb || !File(selectedImagePath!).existsSync())))
                                  ? Icon(selectedIcon, color: AppTheme.primaryColor)
                                  : null,
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: theme.scaffoldBackgroundColor, width: 2),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: nameController,
                    autofocus: profileToEdit == null,
                    decoration: InputDecoration(
                      labelText: 'Profile Name',
                      hintText: 'e.g. Business, Personal',
                      prefixIcon: const Icon(Icons.badge_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (selectedImagePath == null) ...[
                    Text(
                      'Select Icon',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 160,
                      child: GridView.builder(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 6,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: _availableIcons.length,
                        itemBuilder: (context, index) {
                          final icon = _availableIcons[index];
                          final isSelected = selectedIcon == icon;
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                selectedIcon = icon;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.primaryColor.withValues(alpha: 0.2)
                                    : (isDark ? Colors.white10 : Colors.grey.shade100),
                                shape: BoxShape.circle,
                                border: isSelected
                                    ? Border.all(color: AppTheme.primaryColor, width: 2)
                                    : null,
                              ),
                              child: Icon(
                                icon,
                                color: isSelected
                                    ? AppTheme.primaryColor
                                    : (isDark ? Colors.white54 : Colors.black54),
                                size: 24,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final name = nameController.text.trim();
                        if (name.isEmpty) return;
                        
                        if (profileToEdit == null) {
                          await ref.read(profileManagerProvider.notifier).addProfile(
                            name,
                            iconCodePoint: selectedIcon.codePoint,
                            imagePath: selectedImagePath,
                          );
                        } else {
                          await ref.read(profileManagerProvider.notifier).editProfile(
                            profileToEdit.id,
                            name,
                            iconCodePoint: selectedIcon.codePoint,
                            imagePath: selectedImagePath,
                          );
                        }
                        
                        if (context.mounted) Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        profileToEdit == null ? 'Create Profile' : 'Save Changes',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showDeleteConfirmation(BuildContext context, ProfileInfo profile) {
    if (ref.read(profileManagerProvider).profiles.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least one profile is required.')),
      );
      return;
    }
    final isSharedOwner = profile.isSharedOwner;
    final isSharedMember = profile.isShared && !isSharedOwner;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(isSharedMember ? 'Leave & Remove Profile?' : 'Delete Profile?'),
        content: Text(
          isSharedOwner
              ? 'This is a shared family profile. Deleting it will revoke family members\' access and remove "${profile.name}" from this phone.'
              : isSharedMember
                  ? 'You will leave "${profile.name}" and remove its local copy from this phone. The owner\'s data will stay safe.'
                  : 'Are you sure you want to delete the profile "${profile.name}"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (profile.isShared) {
                await ref.read(sharedProfileServiceProvider).stopSharingOrLeave(
                      profile,
                      deleteLocalProfile: false,
                    );
              }
              await SharedSyncMetadata.clear(profile.id);
              await ref.read(profileManagerProvider.notifier).deleteProfile(profile.id);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: Text(isSharedMember ? 'Leave' : 'Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileManagerProvider);
    final theme = Theme.of(context);


    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: theme.appBarTheme.iconTheme?.color ?? theme.colorScheme.onSurface,
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: Text(
          'PROFILES',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
            },
            icon: Icon(Icons.settings_outlined, color: theme.appBarTheme.iconTheme?.color ?? theme.colorScheme.onSurface),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              Text('Switch Profile', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              Text('Manage your personal and shared family accounts in one place.', style: TextStyle(fontSize: 16, color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 20),

              // Join Shared Profile Action Card (QR / Share Code / Gmail Invites)
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const JoinSharedProfileScreen()),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A3D62),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0A3D62).withValues(alpha: 0.2),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.group_add_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Join Shared Family Profile',
                              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Scan QR, paste Share Code, or accept Gmail invite',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white70),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              
              // Profiles Grid
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 0.80,
                ),
                itemCount: profileState.profiles.length + 1, // +1 for Add New Profile
                itemBuilder: (context, index) {
                  if (index == profileState.profiles.length) {
                    return _buildAddProfileCard(theme);
                  }
                  final profile = profileState.profiles[index];
                  final isActive = profile.id == profileState.activeProfileId;
                  return _buildProfileCard(profile, isActive, theme);
                },
              ),
              
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileCard(ProfileInfo profile, bool isActive, ThemeData theme) {
    final iconData = profile.iconCodePoint != null
        // ignore: non_const_argument_for_const_parameter
        ? IconData(profile.iconCodePoint!, fontFamily: 'MaterialIcons')
        : Icons.person_rounded;
    
    return GestureDetector(
      onTap: () async {
        if (!isActive) {
          await ref.read(profileManagerProvider.notifier).switchProfile(profile.id);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Switched to ${profile.name}')),
            );
          }
        }
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: BorderRadius.circular(20),
          border: isActive ? Border.all(color: theme.colorScheme.primary, width: 2) : Border.all(color: theme.colorScheme.outlineVariant),
          boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                (profile.imagePath != null && (profile.imagePath!.startsWith('http') || (!kIsWeb && File(profile.imagePath!).existsSync())))
                    ? CircleAvatar(
                        radius: 24,
                        backgroundImage: profile.imagePath!.startsWith('http')
                            ? NetworkImage(profile.imagePath!)
                            : (!kIsWeb ? FileImage(File(profile.imagePath!)) as ImageProvider : null),
                      )
                    : Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isActive ? theme.colorScheme.primary.withValues(alpha: 0.1) : theme.colorScheme.secondary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(iconData, color: isActive ? theme.colorScheme.primary : theme.colorScheme.secondary, size: 24),
                      ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text('ACTIVE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: theme.colorScheme.onSecondaryContainer)),
                  ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Flexible(
                  child: Text(
                    profile.isShared
                        ? (profile.isReadOnlyViewer
                            ? 'VIEW ONLY'
                            : profile.isSharedOwner
                                ? 'SHARED • OWNER'
                                : 'SHARED • EDITOR')
                        : profile.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: profile.isShared
                          ? (profile.isReadOnlyViewer ? const Color(0xFFD97706) : const Color(0xFF059669))
                          : theme.colorScheme.onSurfaceVariant,
                      letterSpacing: 1.0,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(profile.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => ProfileShareScreen(profileId: profile.id)),
                  ),
                  child: Icon(
                    profile.isShared ? Icons.people_alt_rounded : Icons.share_outlined,
                    size: 19,
                    color: profile.isShared ? const Color(0xFF059669) : const Color(0xFF0A3D62),
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => _showAddEditProfileSheet(context, profileToEdit: profile),
                  child: Icon(Icons.edit_outlined, size: 18, color: theme.colorScheme.onSurfaceVariant),
                ),
                if (ref.read(profileManagerProvider).profiles.length > 1) ...[
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => _showDeleteConfirmation(context, profile),
                    child: Icon(Icons.delete_outline, size: 18, color: theme.colorScheme.error),
                  ),
                ],
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildAddProfileCard(ThemeData theme) {
    return GestureDetector(
      onTap: () => _showAddEditProfileSheet(context),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant, style: BorderStyle.solid, width: 2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.add_rounded, color: theme.colorScheme.primary, size: 32),
            ),
            const SizedBox(height: 12),
            Text('Add New Profile', style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.primary, fontSize: 16), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
