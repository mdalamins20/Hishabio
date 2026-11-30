import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

enum BreadcrumbType {
  tap,
  navigation,
  provider,
  network,
  info,
  warning,
  error,
}

class Breadcrumb {
  final DateTime timestamp;
  final BreadcrumbType type;
  final String message;
  final Map<String, dynamic>? metadata;

  Breadcrumb({
    required this.type,
    required this.message,
    this.metadata,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  String get timeFormatted {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  String get icon {
    switch (type) {
      case BreadcrumbType.tap:
        return '👆 TAP';
      case BreadcrumbType.navigation:
        return '🧭 NAV';
      case BreadcrumbType.provider:
        return '⚡ STATE';
      case BreadcrumbType.network:
        return '🌐 NET';
      case BreadcrumbType.warning:
        return '⚠️ WARN';
      case BreadcrumbType.error:
        return '💥 ERR';
      case BreadcrumbType.info:
        return 'ℹ️ INFO';
    }
  }

  @override
  String toString() {
    return '[$timeFormatted] $icon: $message';
  }
}

class AppLogger {
  static final Queue<Breadcrumb> _breadcrumbs = Queue<Breadcrumb>();
  static const int _maxBreadcrumbs = 80;
  static String currentRouteName = 'Splash';
  static File? _logFile;
  static bool _isInitialized = false;
  static Future<void> _writeChain = Future<void>.value();

  /// Initialize file logger and diagnostic storage
  static Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        _logFile = File('${dir.path}/hishabio_runtime.log');
        
        // Rotate if file is larger than 2MB
        if (await _logFile!.exists()) {
          final size = await _logFile!.length();
          if (size > 2 * 1024 * 1024) {
            final backup = File('${dir.path}/hishabio_runtime.log.old');
            if (await backup.exists()) await backup.delete();
            await _logFile!.rename(backup.path);
            _logFile = File('${dir.path}/hishabio_runtime.log');
          }
        }
      }
      _isInitialized = true;
      logInfo('🚀 Hishabio Diagnostic Logger Initialized.');
    } catch (e) {
      debugPrint('[HISHABIO_LOGGER_INIT_ERR] $e');
    }
  }

  /// Add a breadcrumb to rolling in-memory buffer (zero disk I/O for 60/120 FPS performance)
  static void addBreadcrumb(BreadcrumbType type, String message, {Map<String, dynamic>? metadata}) {
    final bc = Breadcrumb(type: type, message: message, metadata: metadata);
    if (_breadcrumbs.length >= _maxBreadcrumbs) {
      _breadcrumbs.removeFirst();
    }
    _breadcrumbs.add(bc);
  }

  /// Log every screen touch or button click
  static void logTap({
    required Offset position,
    String? targetWidget,
    String? screenName,
  }) {
    final screen = screenName ?? currentRouteName;
    final widgetLabel = targetWidget != null ? '[$targetWidget]' : '[Screen]';
    final msg = '$widgetLabel at (${position.dx.toStringAsFixed(1)}, ${position.dy.toStringAsFixed(1)}) | Screen: "$screen"';
    
    addBreadcrumb(BreadcrumbType.tap, msg);
    debugPrint('[HISHABIO_TAP] 👆 $msg');
  }

  /// Log navigation events
  static void logNavigation(String action, String? routeName, {String? previousRoute}) {
    final current = routeName ?? 'UnknownScreen';
    currentRouteName = current;
    final prev = previousRoute != null ? ' (from "$previousRoute")' : '';
    final msg = '$action "$current"$prev';

    addBreadcrumb(BreadcrumbType.navigation, msg);
    debugPrint('[HISHABIO_NAV] 🧭 $msg');
  }

  /// Log state or Riverpod provider changes
  static void logProviderUpdate(String providerName, dynamic previousValue, dynamic newValue) {
    // Only log if values are meaningful and different
    if (previousValue != newValue) {
      final msg = '$providerName -> ${_formatValueSnippet(newValue)}';
      addBreadcrumb(BreadcrumbType.provider, msg);
      // Keep terminal concise for state changes
      if (kDebugMode) {
        debugPrint('[HISHABIO_STATE] ⚡ $msg');
      }
    }
  }

  /// Log general information
  static void logInfo(String message) {
    addBreadcrumb(BreadcrumbType.info, message);
    debugPrint('[HISHABIO_INFO] ℹ️ $message');
  }

  /// Log warnings
  static void logWarning(String message) {
    addBreadcrumb(BreadcrumbType.warning, message);
    debugPrint('[HISHABIO_WARN] ⚠️ $message');
  }

  /// Log Riverpod Provider failure
  static void logProviderFailure(String providerName, Object error, StackTrace stackTrace) {
    _handleCrashReport(
      error: error,
      stackTrace: stackTrace,
      contextTitle: 'Riverpod Provider Failure ($providerName)',
    );
  }

  /// Log Flutter Framework errors
  static void logFlutterError(FlutterErrorDetails details) {
    _handleCrashReport(
      error: details.exception,
      stackTrace: details.stack,
      contextTitle: 'Flutter Framework Error (${details.library ?? 'UI'})',
      extraContext: details.context?.toString(),
    );
  }

  /// Log unhandled async crashes
  static void logCrash(dynamic error, StackTrace? stackTrace, {String? context}) {
    _handleCrashReport(
      error: error,
      stackTrace: stackTrace,
      contextTitle: context ?? 'Unhandled Async Crash',
    );
  }

  /// Unified rich crash report generator with intelligent root cause analysis
  static void _handleCrashReport({
    required dynamic error,
    required StackTrace? stackTrace,
    required String contextTitle,
    String? extraContext,
  }) {
    final errorString = error.toString();
    addBreadcrumb(BreadcrumbType.error, '$contextTitle: $errorString');

    // Run AI diagnostic pattern matching
    final diagnosis = analyzeError(error, stackTrace);
    final breadcrumbList = _breadcrumbs.toList();
    final recentCrumbs = breadcrumbList.length > 15
        ? breadcrumbList.sublist(breadcrumbList.length - 15)
        : breadcrumbList;

    final banner = StringBuffer();
    banner.writeln('');
    banner.writeln('╔══════════════════════════════════════════════════════════════════════════════╗');
    banner.writeln('║ 🚨 [HISHABIO ERROR & CRASH DIAGNOSTIC REPORT]                                 ║');
    banner.writeln('╠══════════════════════════════════════════════════════════════════════════════╣');
    banner.writeln('║ 📍 Context:       $contextTitle');
    banner.writeln('║ 📱 Active Screen: "$currentRouteName"');
    banner.writeln('║ 💥 Error Type:    ${error.runtimeType}');
    banner.writeln('║ 📜 Details:       $errorString');
    if (extraContext != null && extraContext.isNotEmpty) {
      banner.writeln('║ ℹ️  Extra Info:    $extraContext');
    }
    banner.writeln('╠──────────────────────────────────────────────────────────────────────────────╢');
    banner.writeln('║ 🔍 ROOT CAUSE ANALYSIS (সমস্যার মূল কারণ):');
    banner.writeln('║    ${diagnosis['cause']}');
    banner.writeln('╠──────────────────────────────────────────────────────────────────────────────╢');
    banner.writeln('║ 💡 ACTIONABLE SOLUTION (সমাধানের উপায়):');
    banner.writeln('║    ${diagnosis['solution']}');
    banner.writeln('╠──────────────────────────────────────────────────────────────────────────────╢');
    banner.writeln('║ 👣 RECENT USER ACTIONS (দুর্ঘটনার পূর্ব মুহূর্তের কার্যকলাপ):');
    for (int i = 0; i < recentCrumbs.length; i++) {
      banner.writeln('║    ${(i + 1).toString().padLeft(2, ' ')}. ${recentCrumbs[i]}');
    }
    banner.writeln('╠──────────────────────────────────────────────────────────────────────────────╢');
    banner.writeln('║ 📑 STACK TRACE (First 6 lines):');
    if (stackTrace != null) {
      final lines = stackTrace.toString().split('\n').where((l) => l.trim().isNotEmpty).take(6);
      for (var l in lines) {
        banner.writeln('║    $l');
      }
    } else {
      banner.writeln('║    No stack trace available.');
    }
    banner.writeln('╚══════════════════════════════════════════════════════════════════════════════╝');
    banner.writeln('');

    final report = banner.toString();
    debugPrint(report);
    _appendToFile(report);
  }

  /// Automatically categorize errors and formulate root cause and solutions
  static Map<String, String> analyzeError(dynamic error, StackTrace? stack) {
    final str = error.toString().toLowerCase();

    if (str.contains('hiveerror') || str.contains('unknown type') || str.contains('adapter')) {
      return {
        'cause': 'Hive Database adapter missing or object saved as class instance instead of Map.',
        'solution': 'Register the required Hive TypeAdapter in main.dart or convert the object using .toMap() before saving to Hive.',
      };
    } else if (str.contains('null check operator used on a null value') || str.contains('null assertion')) {
      return {
        'cause': 'Null Assertion Operator (!) used on a variable or property that evaluated to null.',
        'solution': 'Use safe navigation (?.) or provide a fallback value with (??) instead of forcing null assertion (!).',
      };
    } else if (str.contains('renderflex overflowed') || str.contains('unbounded height') || str.contains('unbounded width')) {
      return {
        'cause': 'Layout constraint issue (RenderFlex overflow). Widget exceeded available screen space.',
        'solution': 'Wrap widget in Expanded/Flexible, SingleChildScrollView, or specify bounded height/width.',
      };
    } else if (str.contains('socketexception') || str.contains('handshakeexception') || str.contains('connection refused') || str.contains('network is unreachable')) {
      return {
        'cause': 'Network connection failed or host is unreachable.',
        'solution': 'Check device internet connection, verify API endpoint URLs, and handle offline state gracefully.',
      };
    } else if (str.contains('platformexception')) {
      return {
        'cause': 'Native Android/iOS platform channel exception.',
        'solution': 'Verify device permissions (Storage, Notifications, SMS) and native configuration files.',
      };
    } else if (str.contains('type') && str.contains('is not a subtype of type')) {
      return {
        'cause': 'Type casting mismatch (e.g. dynamic/num to double, or Map<dynamic, dynamic> to Map<String, dynamic>).',
        'solution': 'Use type-safe coercion such as (val as num?)?.toDouble() or Map<String, dynamic>.from(map).',
      };
    } else if (str.contains('rangeerror') || str.contains('index out of range')) {
      return {
        'cause': 'List index out of range access.',
        'solution': 'Ensure list is not empty before indexing and check index < list.length.',
      };
    }

    return {
      'cause': 'Runtime exception in widget tree or asynchronous business logic.',
      'solution': 'Review the top frames in the stack trace and check recent breadcrumb actions above.',
    };
  }

  static String _formatValueSnippet(dynamic value) {
    if (value == null) return 'null';
    if (value is List) return 'List(${value.length} items)';
    if (value is Map) return 'Map(${value.length} keys)';
    final s = value.toString().replaceAll('\n', ' ');
    return s.length > 40 ? '${s.substring(0, 40)}...' : s;
  }

  static Future<void> _appendToFile(String text) {
    _writeChain = _writeChain.then((_) async {
      try {
        if (_logFile != null) {
          final bytes = utf8.encode('$text\n');
          await _logFile!.writeAsBytes(bytes, mode: FileMode.append, flush: true);
        }
      } catch (_) {}
    });
    return _writeChain;
  }

  /// Retrieve current logs (memory buffer + persistent crash logs)
  static Future<String> getRecentLogs() async {
    final memoryLogs = _breadcrumbs.map((b) => b.toString()).join('\n');
    try {
      if (_logFile != null && await _logFile!.exists()) {
        final rawBytes = await _logFile!.readAsBytes();
        if (rawBytes.isNotEmpty) {
          String content;
          bool hadMalformedBytes = false;
          try {
            content = utf8.decode(rawBytes);
          } on FormatException {
            hadMalformedBytes = true;
            content = utf8.decode(rawBytes, allowMalformed: true);
          }

          // Auto-heal any previously corrupted UTF-8 bytes in the log file
          if (hadMalformedBytes) {
            _writeChain = _writeChain.then((_) async {
              try {
                await _logFile!.writeAsBytes(utf8.encode(content), flush: true);
              } catch (_) {}
            });
          }

          if (content.trim().isNotEmpty) {
            return '$content\n--- RECENT IN-MEMORY EVENTS ---\n$memoryLogs';
          }
        }
      }
    } catch (e) {
      return 'Error reading logs: $e\n$memoryLogs';
    }
    return memoryLogs.isNotEmpty ? memoryLogs : 'No logs recorded yet.';
  }

  /// Clear log file and breadcrumbs
  static Future<void> clearLogs() async {
    _breadcrumbs.clear();
    _writeChain = _writeChain.then((_) async {
      try {
        if (_logFile != null && await _logFile!.exists()) {
          await _logFile!.writeAsBytes(const [], flush: true);
        }
      } catch (_) {}
    });
    await _writeChain;
    logInfo('🧹 Logs cleared.');
  }
}

/// NavigatorObserver that monitors and logs all screen route transitions
class AppNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    final name = _getRouteName(route);
    final prev = previousRoute != null ? _getRouteName(previousRoute) : null;
    AppLogger.logNavigation('PUSH', name, previousRoute: prev);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    final name = _getRouteName(route);
    final prev = previousRoute != null ? _getRouteName(previousRoute) : null;
    AppLogger.logNavigation('POP', prev ?? 'PreviousScreen', previousRoute: name);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    final name = newRoute != null ? _getRouteName(newRoute) : 'Unknown';
    final prev = oldRoute != null ? _getRouteName(oldRoute) : null;
    AppLogger.logNavigation('REPLACE', name, previousRoute: prev);
  }

  String _getRouteName(Route<dynamic> route) {
    if (route.settings.name != null && route.settings.name!.isNotEmpty) {
      return route.settings.name!;
    }
    return route.runtimeType.toString();
  }
}

/// Riverpod ProviderObserver that logs state changes and catches provider errors
class AppProviderObserver extends ProviderObserver {
  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    super.didUpdateProvider(provider, previousValue, newValue, container);
    final name = provider.name ?? provider.runtimeType.toString();
    AppLogger.logProviderUpdate(name, previousValue, newValue);
  }

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    super.providerDidFail(provider, error, stackTrace, container);
    final name = provider.name ?? provider.runtimeType.toString();
    AppLogger.logProviderFailure(name, error, stackTrace);
  }
}

/// Lightweight transparent root listener that tracks taps with zero frame drops or ANR
class AppTouchTracker extends StatelessWidget {
  final Widget child;

  const AppTouchTracker({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent event) {
        AppLogger.logTap(
          position: event.position,
          screenName: AppLogger.currentRouteName,
        );
      },
      child: child,
    );
  }
}
