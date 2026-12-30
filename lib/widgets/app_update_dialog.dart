import 'dart:io';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/app_update_service.dart';

enum _UpdatePhase {
  idle,
  downloading,
  verifying,
  awaitingPermission,
  readyToInstall,
  error,
}

class AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo updateInfo;
  final ApkArtifact artifact;
  final InstalledAppInfo installedInfo;

  const AppUpdateDialog({
    super.key,
    required this.updateInfo,
    required this.artifact,
    required this.installedInfo,
  });

  static bool _isDialogShowing = false;
  static bool _isChecking = false;
  static DateTime? _lastUpToDateCheckAt;

  /// Silently checks for update on startup/resume and immediately enforces the mandatory dialog if available.
  /// Returns `true` if check completed (up-to-date or dialog shown), or `false` if network failed (eligible for retry).
  static Future<bool> checkOnStartup(BuildContext context, {bool force = false}) async {
    if (_isDialogShowing || _isChecking) return true;

    // Avoid redundant network hits within 20s only if we just confirmed the user is up to date
    if (!force &&
        _lastUpToDateCheckAt != null &&
        DateTime.now().difference(_lastUpToDateCheckAt!) < const Duration(seconds: 20)) {
      return true;
    }

    _isChecking = true;
    try {
      final result = await AppUpdateService.checkForUpdate(isManual: false);
      if (!context.mounted) return false;
      if (result.hasUpdate && result.remote != null && result.matchedArtifact != null) {
        _lastUpToDateCheckAt = null;
        await show(
          context,
          updateInfo: result.remote!,
          artifact: result.matchedArtifact!,
          installedInfo: result.installed,
        );
        return true;
      }
      if (result.remote != null) {
        _lastUpToDateCheckAt = DateTime.now();
        return true;
      }
      return false;
    } finally {
      _isChecking = false;
    }
  }

  /// Displays the non-dismissible mandatory update dialog above all routes.
  static Future<void> show(
    BuildContext context, {
    required AppUpdateInfo updateInfo,
    required ApkArtifact artifact,
    required InstalledAppInfo installedInfo,
  }) async {
    if (_isDialogShowing) return;
    _isDialogShowing = true;
    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (_) => AppUpdateDialog(
          updateInfo: updateInfo,
          artifact: artifact,
          installedInfo: installedInfo,
        ),
      );
    } finally {
      _isDialogShowing = false;
    }
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> with WidgetsBindingObserver {
  _UpdatePhase _phase = _UpdatePhase.idle;
  double _progress = 0.0;
  double _downloadedMb = 0.0;
  double _totalMb = 0.0;
  String? _errorMessage;
  File? _downloadedFile;

  @override
  void initState() {
    super.initState();
    _totalMb = widget.artifact.sizeMb;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When user returns from Android "Allow from this source" permission screen, auto-launch installer!
    if (state == AppLifecycleState.resumed &&
        _phase == _UpdatePhase.awaitingPermission &&
        _downloadedFile != null) {
      _checkPermissionAndInstall();
    }
  }

  Future<void> _startUpdate() async {
    if (_downloadedFile != null && await _downloadedFile!.exists()) {
      await _checkPermissionAndInstall();
      return;
    }

    setState(() {
      _phase = _UpdatePhase.downloading;
      _progress = 0.0;
      _downloadedMb = 0.0;
      _errorMessage = null;
    });

    try {
      final file = await AppUpdateService.downloadAndVerifyApk(
        artifact: widget.artifact,
        onProgress: (progress, downloadedMb, totalMb) {
          if (!mounted) return;
          setState(() {
            _progress = progress;
            _downloadedMb = downloadedMb;
            _totalMb = totalMb;
          });
        },
        onVerifying: () {
          if (!mounted) return;
          setState(() => _phase = _UpdatePhase.verifying);
        },
      );

      if (!mounted) return;
      _downloadedFile = file;
      await _checkPermissionAndInstall();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _checkPermissionAndInstall() async {
    final file = _downloadedFile;
    if (file == null || !await file.exists()) {
      setState(() => _phase = _UpdatePhase.idle);
      return;
    }

    final allowed = await AppUpdateService.canInstallPackages();
    if (!mounted) return;

    if (!allowed) {
      setState(() => _phase = _UpdatePhase.awaitingPermission);
      await AppUpdateService.openInstallPermissionSettings();
      return;
    }

    setState(() => _phase = _UpdatePhase.readyToInstall);
    try {
      await AppUpdateService.installApk(file.path);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = 'Installer could not open: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final changelog = widget.updateInfo.changelog;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          // Pressing Back on a mandatory update closes the app instead of bypassing
          AppUpdateService.exitApp();
        }
      },
      child: Dialog(
        backgroundColor: theme.cardTheme.color ?? (isDark ? const Color(0xFF1E293B) : Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.system_update_rounded, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Update Required',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'v${widget.updateInfo.latestVersion} (Build ${widget.updateInfo.latestVersionCode}) • ${widget.artifact.sizeMb > 0 ? '${widget.artifact.sizeMb.toStringAsFixed(1)} MB' : widget.artifact.abi}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Changelog Section
              Text(
                "WHAT'S NEW",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 200),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: changelog.isEmpty
                    ? Text(
                        'Performance improvements, security hardening, and bug fixes.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: theme.colorScheme.onSurface,
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: changelog.map((item) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 5),
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.secondary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      item,
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.4,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
              ),

              const SizedBox(height: 16),

              // Progress / Status Area
              if (_phase == _UpdatePhase.downloading) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Downloading secure APK...',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface),
                    ),
                    Text(
                      '${(_progress * 100).toStringAsFixed(0)}%',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: theme.colorScheme.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 8,
                    backgroundColor: theme.colorScheme.surfaceContainer,
                    valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.secondaryColor),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _totalMb > 0
                      ? '${_downloadedMb.toStringAsFixed(1)} MB / ${_totalMb.toStringAsFixed(1)} MB (${widget.artifact.abi})'
                      : '${_downloadedMb.toStringAsFixed(1)} MB downloaded',
                  style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
              ] else if (_phase == _UpdatePhase.verifying) ...[
                Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Verifying SHA-256 integrity...',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ] else if (_phase == _UpdatePhase.awaitingPermission) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Please enable "Allow from this source" in Android Settings, then tap Install Now.',
                    style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurface),
                  ),
                ),
                const SizedBox(height: 14),
              ] else if (_phase == _UpdatePhase.error && _errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(fontSize: 12, color: Colors.red),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _phase == _UpdatePhase.downloading || _phase == _UpdatePhase.verifying
                          ? null
                          : () => AppUpdateService.exitApp(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(color: theme.colorScheme.outlineVariant),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        'Update Later',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: (_phase == _UpdatePhase.downloading || _phase == _UpdatePhase.verifying)
                          ? null
                          : _startUpdate,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: AppTheme.primaryContainer,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        _phase == _UpdatePhase.readyToInstall || _phase == _UpdatePhase.awaitingPermission
                            ? 'Install Now'
                            : (_phase == _UpdatePhase.error ? 'Retry Update' : 'Update Now'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
