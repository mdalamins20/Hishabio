import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../providers/profile_manager.dart';

import '../../core/theme/app_theme.dart';
import '../settings/settings_screen.dart';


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
                              backgroundImage: selectedImagePath != null ? FileImage(File(selectedImagePath!)) : null,
                              child: selectedImagePath == null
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Profile?'),
        content: Text('Are you sure you want to delete the profile "${profile.name}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              ref.read(profileManagerProvider.notifier).deleteProfile(profile.id);
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileManagerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;


    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          'PROFILES',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
            },
            icon: Icon(Icons.settings_outlined, color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor),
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
              Text('Switch Profile', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              Text('Manage your personal and business accounts in one place.', style: TextStyle(fontSize: 16, color: Colors.grey[600])),
              const SizedBox(height: 32),
              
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
                    return _buildAddProfileCard(isDark);
                  }
                  final profile = profileState.profiles[index];
                  final isActive = profile.id == profileState.activeProfileId;
                  return _buildProfileCard(profile, isActive, isDark);
                },
              ),
              
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileCard(ProfileInfo profile, bool isActive, bool isDark) {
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
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: isActive ? Border.all(color: AppTheme.primaryColor, width: 2) : Border.all(color: Colors.grey.withValues(alpha: 0.2)),
          boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                profile.imagePath != null
                    ? CircleAvatar(
                        radius: 24,
                        backgroundImage: FileImage(File(profile.imagePath!)),
                      )
                    : Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isActive ? AppTheme.primaryColor.withValues(alpha: 0.1) : AppTheme.secondaryColor.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(iconData, color: isActive ? AppTheme.primaryColor : AppTheme.secondaryColor, size: 24),
                      ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text('ACTIVE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.onSecondaryContainer)),
                  ),
              ],
            ),
            const Spacer(),
            Text(profile.name.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey[500], letterSpacing: 1.1)),
            const SizedBox(height: 4),
            Text(profile.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Row(
              children: [
                GestureDetector(
                  onTap: () => _showAddEditProfileSheet(context, profileToEdit: profile),
                  child: const Icon(Icons.edit_outlined, size: 18, color: Colors.grey),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => _showDeleteConfirmation(context, profile),
                  child: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildAddProfileCard(bool isDark) {
    return GestureDetector(
      onTap: () => _showAddEditProfileSheet(context),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Colors.transparent : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.withValues(alpha: 0.4), style: BorderStyle.solid, width: 2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.add_rounded, color: AppTheme.primaryColor, size: 32),
            ),
            const SizedBox(height: 12),
            const Text('Add New Profile', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryColor, fontSize: 16), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
