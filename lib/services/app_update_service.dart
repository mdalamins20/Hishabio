import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class InstalledAppInfo {
  final String versionName;
  final int versionCode;
  final String primaryAbi;
  final List<String> supportedAbis;

  const InstalledAppInfo({
    required this.versionName,
    required this.versionCode,
    required this.primaryAbi,
    required this.supportedAbis,
  });
}

class ApkArtifact {
  final String abi;
  final String url;
  final String sha256;
  final double sizeMb;

  const ApkArtifact({
    required this.abi,
    required this.url,
    required this.sha256,
    required this.sizeMb,
  });

  factory ApkArtifact.fromJson(String abi, Map<String, dynamic> json) {
    return ApkArtifact(
      abi: abi,
      url: (json['url'] ?? '').toString().trim(),
      sha256: (json['sha256'] ?? '').toString().trim().toLowerCase(),
      sizeMb: (json['size_mb'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class AppUpdateInfo {
  final String latestVersion;
  final int latestVersionCode;
  final bool forceUpdate;
  final String releasedAt;
  final List<String> changelog;
  final Map<String, ApkArtifact> apks;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.latestVersionCode,
    required this.forceUpdate,
    required this.releasedAt,
    required this.changelog,
    required this.apks,
  });

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final rawChangelog = json['changelog'];
    final List<String> notes = rawChangelog is List
        ? rawChangelog.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : const [];

    final Map<String, ApkArtifact> apkMap = {};
    final rawApks = json['apks'];
    if (rawApks is Map) {
      rawApks.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          final artifact = ApkArtifact.fromJson(key.toString(), value);
          if (artifact.url.isNotEmpty) {
            apkMap[key.toString()] = artifact;
          }
        } else if (value is Map) {
          final artifact = ApkArtifact.fromJson(key.toString(), Map<String, dynamic>.from(value));
          if (artifact.url.isNotEmpty) {
            apkMap[key.toString()] = artifact;
          }
        }
      });
    }

    return AppUpdateInfo(
      latestVersion: (json['latest_version'] ?? '1.0.0').toString(),
      latestVersionCode: (json['latest_version_code'] as num?)?.toInt() ?? 0,
      forceUpdate: json['force_update'] as bool? ?? true,
      releasedAt: (json['released_at'] ?? '').toString(),
      changelog: notes,
      apks: apkMap,
    );
  }

  /// Pick the exact Split-per-ABI APK matching the user's device CPU architecture.
  ApkArtifact? selectArtifactForDevice(InstalledAppInfo deviceInfo) {
    for (final abi in deviceInfo.supportedAbis) {
      if (apks.containsKey(abi)) return apks[abi];
    }
    if (apks.containsKey(deviceInfo.primaryAbi)) return apks[deviceInfo.primaryAbi];
    if (apks.containsKey('arm64-v8a')) return apks['arm64-v8a'];
    if (apks.containsKey('universal')) return apks['universal'];
    return apks.values.isNotEmpty ? apks.values.first : null;
  }
}

class UpdateCheckResult {
  final InstalledAppInfo installed;
  final AppUpdateInfo? remote;
  final ApkArtifact? matchedArtifact;
  final bool hasUpdate;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.installed,
    this.remote,
    this.matchedArtifact,
    required this.hasUpdate,
    this.errorMessage,
  });
}

class AppUpdateService {
  static const MethodChannel _channel = MethodChannel('com.hishabio.app/updater');
  static const String _pendingUpdateCacheKey = 'hishabio_pending_update_json';

  /// Primary instant GitHub Raw endpoint + jsDelivr global CDN fallback (100% Free, 0 Rate Limit).
  static const List<String> _versionEndpoints = [
    'https://raw.githubusercontent.com/mdalamins20/Hishabio/main/version.json',
    'https://cdn.jsdelivr.net/gh/mdalamins20/Hishabio@main/version.json',
  ];

  /// Fetch current installed version and CPU ABI from native Android PackageManager.
  static Future<InstalledAppInfo> getInstalledAppInfo() async {
    if (kIsWeb || !Platform.isAndroid) {
      return const InstalledAppInfo(
        versionName: '2026.11.27',
        versionCode: 2,
        primaryAbi: 'arm64-v8a',
        supportedAbis: ['arm64-v8a'],
      );
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
      if (result != null) {
        final abis = (result['supportedAbis'] as List?)?.map((e) => e.toString()).toList() ?? ['arm64-v8a'];
        return InstalledAppInfo(
          versionName: (result['versionName'] ?? '1.0.0').toString(),
          versionCode: (result['versionCode'] as num?)?.toInt() ?? 1,
          primaryAbi: (result['primaryAbi'] ?? abis.first).toString(),
          supportedAbis: abis,
        );
      }
    } catch (e) {
      debugPrint('AppUpdateService.getInstalledAppInfo error: $e');
    }
    return const InstalledAppInfo(
      versionName: '2026.11.27',
      versionCode: 2,
      primaryAbi: 'arm64-v8a',
      supportedAbis: ['arm64-v8a'],
    );
  }

  /// Delete leftover downloaded APKs from cache once the app is up to date.
  static Future<void> cleanupCachedApks() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final cacheDir = await getTemporaryDirectory();
      final updatesDir = Directory('${cacheDir.path}/updates');
      if (await updatesDir.exists()) {
        await updatesDir.delete(recursive: true);
      }
    } catch (_) {}
  }

  /// Check for updates against GitHub Raw / jsDelivr CDN, with offline anti-bypass cache.
  static Future<UpdateCheckResult> checkForUpdate({bool isManual = false}) async {
    final installed = await getInstalledAppInfo();
    final prefs = await SharedPreferences.getInstance();

    if (kIsWeb || !Platform.isAndroid) {
      return UpdateCheckResult(installed: installed, hasUpdate: false);
    }

    AppUpdateInfo? remoteInfo;
    String? rawRemoteJson;
    String? lastError;

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    for (final baseUrl in _versionEndpoints) {
      try {
        final uri = Uri.parse('$baseUrl?t=$timestamp');
        final response = await http.get(
          uri,
          headers: const {'Cache-Control': 'no-cache'},
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
          final decoded = jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
          if (decoded is Map<String, dynamic>) {
            remoteInfo = AppUpdateInfo.fromJson(decoded);
            rawRemoteJson = response.body;
            break;
          }
        } else {
          lastError = 'HTTP ${response.statusCode}';
        }
      } catch (e) {
        lastError = e.toString();
      }
    }

    // If online check succeeded:
    if (remoteInfo != null) {
      final hasNewer = remoteInfo.latestVersionCode > installed.versionCode;
      final artifact = remoteInfo.selectArtifactForDevice(installed);

      if (hasNewer && artifact != null && artifact.url.isNotEmpty) {
        if (rawRemoteJson != null) {
          await prefs.setString(_pendingUpdateCacheKey, rawRemoteJson);
        }
        return UpdateCheckResult(
          installed: installed,
          remote: remoteInfo,
          matchedArtifact: artifact,
          hasUpdate: true,
        );
      } else {
        // User is up to date — clear any cached mandatory prompt & old APKs
        await prefs.remove(_pendingUpdateCacheKey);
        unawaited(cleanupCachedApks());
        return UpdateCheckResult(
          installed: installed,
          remote: remoteInfo,
          matchedArtifact: artifact,
          hasUpdate: false,
        );
      }
    }

    // Offline fallback: enforce any previously detected pending update so users cannot bypass by toggling Wi-Fi off
    final cachedJson = prefs.getString(_pendingUpdateCacheKey);
    if (cachedJson != null && cachedJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedJson);
        if (decoded is Map<String, dynamic>) {
          final cachedInfo = AppUpdateInfo.fromJson(decoded);
          final artifact = cachedInfo.selectArtifactForDevice(installed);
          if (cachedInfo.latestVersionCode > installed.versionCode && artifact != null) {
            return UpdateCheckResult(
              installed: installed,
              remote: cachedInfo,
              matchedArtifact: artifact,
              hasUpdate: true,
            );
          } else {
            await prefs.remove(_pendingUpdateCacheKey);
            unawaited(cleanupCachedApks());
          }
        }
      } catch (_) {}
    }

    return UpdateCheckResult(
      installed: installed,
      hasUpdate: false,
      errorMessage: isManual ? (lastError ?? 'Unable to reach update server') : null,
    );
  }

  /// Download the matched Split-per-ABI APK with live progress & strict SHA-256 verification.
  static Future<File> downloadAndVerifyApk({
    required ApkArtifact artifact,
    required void Function(double progress, double downloadedMb, double totalMb) onProgress,
    required void Function() onVerifying,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final updatesDir = Directory('${cacheDir.path}/updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    final targetFile = File('${updatesDir.path}/hishabio_${artifact.abi}.apk');
    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    final client = http.Client();
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(artifact.url));
      final response = await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('Download failed (HTTP ${response.statusCode})');
      }

      final totalBytes = response.contentLength ?? (artifact.sizeMb * 1024 * 1024).round();
      int receivedBytes = 0;

      sink = targetFile.openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        final double progress = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
        final double dlMb = receivedBytes / (1024 * 1024);
        final double totMb = totalBytes > 0 ? totalBytes / (1024 * 1024) : artifact.sizeMb;
        onProgress(progress, dlMb, totMb);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      // SHA-256 Integrity & Anti-Tamper Verification
      onVerifying();
      if (artifact.sha256.isNotEmpty) {
        final digest = await sha256.bind(targetFile.openRead()).first;
        final actualHash = digest.toString().toLowerCase();
        if (actualHash != artifact.sha256.toLowerCase()) {
          await targetFile.delete();
          throw Exception('Security check failed (SHA-256 mismatch). Please retry.');
        }
      }

      return targetFile;
    } catch (e) {
      await sink?.close();
      if (await targetFile.exists()) {
        try {
          await targetFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  static Future<bool> canInstallPackages() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openInstallPermissionSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('openInstallPermissionSettings');
    } catch (_) {}
  }

  static Future<void> installApk(String filePath) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await _channel.invokeMethod('installApk', {'filePath': filePath});
  }

  /// Strictly close the app when the user declines a mandatory update.
  static Future<void> exitApp() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _channel.invokeMethod('exitApp');
        return;
      } catch (_) {}
    }
    SystemNavigator.pop();
  }
}
