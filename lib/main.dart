import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'services/app_logger.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:uuid/uuid.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'models/expense_model.dart';
import 'models/transaction.dart';
import 'models/savings_goal.dart';
import 'models/subscription.dart';
import 'models/note_model.dart';
import 'models/category_model.dart';
import 'models/budget_model.dart';
import 'core/theme/app_theme.dart';
import 'providers/theme_provider.dart';
import 'features/splash/splash_screen.dart';
import 'core/localization/app_localizations.dart';
import 'providers/language_provider.dart';
import 'providers/user_provider.dart';
import 'services/hive_helper.dart';
import 'providers/profile_manager.dart';
import 'providers/font_provider.dart';
import 'providers/transactions_provider.dart';
import 'providers/categories_provider.dart';
import 'providers/accounts_provider.dart';

import 'features/dashboard/main_layout.dart';
import 'features/transactions/add_transaction_screen.dart';
import 'features/statistics/statistics_screen.dart';
import 'features/notebook/add_note_screen.dart';

import 'features/onboarding/welcome_options_screen.dart';

import 'package:workmanager/workmanager.dart';
// Removed Google deps
import 'package:quick_actions/quick_actions.dart';
import 'services/notification_service.dart';
import 'services/sms_sync_service.dart';

import 'services/security_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// Provider to handle initial splash initialization
final initialSplashProvider = FutureProvider<void>((ref) async {
  // Allow a short delay so the splash animation is visible smoothly
  await Future.delayed(const Duration(milliseconds: 1200));
});

@pragma('vm:entry-point')
void onBackgroundNotificationResponse(NotificationResponse response) async {
  if (response.notificationResponseType == NotificationResponseType.selectedNotification && response.payload != null) {
    try {
      final data = jsonDecode(response.payload!);
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => const AddTransactionScreen(),
          settings: RouteSettings(arguments: data),
        ),
      );
    } catch (_) {}
    return;
  }
  if (response.actionId == 'quick_entry_send' && response.input != null) {
    final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();
    
    // Stop the spinner immediately by updating the notification with the SAME ID (9999) and NO actions
    const androidDetails = AndroidNotificationDetails(
      'quick_entry_channel_v3',
      'Quick Expense Entry',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      ongoing: true,
      playSound: false,
      enableVibration: false,
      category: AndroidNotificationCategory.service,
    );
    
    try {
      final input = response.input!.trim();
      if (input.isEmpty) {
        await plugin.show(9999, 'Quick Add', 'Input was empty. Try again.', const NotificationDetails(android: androidDetails));
        return;
      }

      WidgetsFlutterBinding.ensureInitialized();
      await Hive.initFlutter();
      final queueBox = await Hive.openBox('quick_entry_queue');

      double amount = 0.0;
      String title = '';
      
      final words = input.split(' ');
      for (var i = 0; i < words.length; i++) {
        final parsed = double.tryParse(words[i].replaceAll(',', ''));
        if (parsed != null && parsed > 0) {
          amount = parsed;
          words.removeAt(i);
          break;
        }
      }
      
      if (amount == 0) {
        await plugin.show(9999, 'Quick Add', 'Amount not found. Try e.g. "cha 20"', const NotificationDetails(android: androidDetails));
        return;
      }
      
      title = words.join(' ').trim();
      if (title.isEmpty) title = 'Quick Expense';

      String categoryName = 'Notification';

      final entry = {
        'id': const Uuid().v4(),
        'title': title,
        'amount': amount,
        'date': DateTime.now().toIso8601String(),
        'category': categoryName,
      };
      
      await queueBox.add(entry);
      
      // Update with success message
      await plugin.show(9999, 'Quick Add', 'Saved: $title ৳$amount', const NotificationDetails(android: androidDetails));
    } catch (e) {
      // Update with error message
      await plugin.show(9999, 'Quick Add', 'Error saving. Please open app.', const NotificationDetails(android: androidDetails));
    }
  }
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      // Background Task Initialization
      WidgetsFlutterBinding.ensureInitialized();
      

      
      await Hive.initFlutter();
      // Open essential boxes for background logic
      await Hive.openBox('settings');
      await Hive.openBox('notifications');
      
      // Initialize notification service for background alerts
      await NotificationService.initialize(
        onForegroundNotificationResponse: onBackgroundNotificationResponse,
        onBackgroundNotificationResponse: onBackgroundNotificationResponse,
      );
      return true;
    } catch (e) {
      debugPrint("Background Task Failed: $e");
      return false;
    }
  });
}
// Main application entry point
void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await AppLogger.initialize();

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      AppLogger.logFlutterError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      AppLogger.logCrash(error, stack, context: 'PlatformDispatcher Uncaught Error');
      return true;
    };

    // Initialize Hive
    await Hive.initFlutter();
  
  // Register Adapters
  if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(ExpenseModelAdapter());
  if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(TransactionAdapter());
  if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(TransactionTypeAdapter());
  if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(SavingsGoalAdapter());
  if (!Hive.isAdapterRegistered(6)) Hive.registerAdapter(SubscriptionAdapter());
  if (!Hive.isAdapterRegistered(7)) Hive.registerAdapter(NoteModelAdapter());
  if (!Hive.isAdapterRegistered(8)) Hive.registerAdapter(CategoryModelAdapter());
  if (!Hive.isAdapterRegistered(9)) Hive.registerAdapter(BudgetModelAdapter());
  
  // Open Boxes with Encryption
  try {
    final encryptionCipher = await SecurityService.getEncryptionCipher();
    
    // Global boxes
    await Hive.openBox(profileBox, encryptionCipher: encryptionCipher);
    await Hive.openBox('notifications', encryptionCipher: encryptionCipher);
    await Hive.openBox('settings', encryptionCipher: encryptionCipher);
    await Hive.openBox('sync_queue', encryptionCipher: encryptionCipher);
    await Hive.openBox('sync_logs', encryptionCipher: encryptionCipher);
    
    // Profile Management box
    final appProfiles = await Hive.openBox(appProfilesBox);
    final activeProfileId = appProfiles.get(currentProfileKey, defaultValue: 'default');
    
    // Open profile-specific boxes
    await HiveHelper.openProfileBoxes(activeProfileId);
    
    // Process Quick Entry Queue
    final queueBox = await Hive.openBox('quick_entry_queue');
    if (queueBox.isNotEmpty) {
      final txBox = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', activeProfileId));
      for (var key in queueBox.keys) {
        final entry = queueBox.get(key) as Map;
        final newTx = Transaction(
          id: entry['id'],
          title: entry['title'],
          amount: entry['amount'],
          date: DateTime.parse(entry['date']),
          category: entry['category'],
          type: TransactionType.expense,
          note: 'Added via Quick Entry',
        );
        await txBox.put(newTx.id, newTx);
      }
      await queueBox.clear();
    }

  } catch (e) {
    debugPrint('Hive Box opening failed: $e');
  }
  
  // Initialize Notification Service (with try-catch to prevent hanging)
  if (!kIsWeb) {
    try {
      await NotificationService.initialize(
        onForegroundNotificationResponse: onBackgroundNotificationResponse,
        onBackgroundNotificationResponse: onBackgroundNotificationResponse,
      );
      // Show quick entry notification
      await NotificationService.showQuickEntryNotification();
    } catch (e) {
      debugPrint("Notification initialization failed: $e");
    }
  }

  // Initialize SMS Sync (Mobile only)
  if (!kIsWeb) {
    SMSSyncService.initialize();
  }

  // Initialize Workmanager (Mobile only)
  if (!kIsWeb) {
    try {
      await Workmanager().initialize(callbackDispatcher);
    } catch (e) {
      debugPrint("Workmanager initialization failed: $e");
    }
  }
  
    runApp(
      ProviderScope(
        observers: [AppProviderObserver()],
        child: const HishabioApp(),
      ),
    );
  }, (error, stack) {
    AppLogger.logCrash(error, stack, context: 'runZonedGuarded Uncaught Zone Error');
  });
}

class HishabioApp extends ConsumerStatefulWidget {
  const HishabioApp({super.key});

  @override
  ConsumerState<HishabioApp> createState() => _HishabioAppState();
}

class _HishabioAppState extends ConsumerState<HishabioApp> with WidgetsBindingObserver {
  final QuickActions quickActions = const QuickActions();
  String? _pendingQuickAction;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb) {
      _setupQuickActions();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _processQuickEntryQueue();
    }
  }

  Future<void> _processQuickEntryQueue() async {
    try {
      final queueBox = await Hive.openBox('quick_entry_queue');
      if (queueBox.isNotEmpty) {
        final profileState = ref.read(profileManagerProvider);
        final activeProfileId = profileState.activeProfileId;
        final txBox = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', activeProfileId));
        
        for (var key in queueBox.keys) {
          final entry = queueBox.get(key) as Map;
          final newTx = Transaction(
            id: entry['id'],
            title: entry['title'],
            amount: entry['amount'],
            date: DateTime.parse(entry['date']),
            category: entry['category'],
            type: TransactionType.expense,
            note: 'Added via Quick Entry',
          );
          await txBox.put(newTx.id, newTx);
        }
        await queueBox.clear();
        
        // Refresh UI
        ref.invalidate(analyticsTransactionsProvider);
        ref.invalidate(transactionsStreamProvider);
        
        // Ensure categories exist
        await ref.read(categoriesProvider.notifier).batchProcessCategories(txBox.values.toList());
        await ref.read(accountsProvider.notifier).batchProcessTransactions(txBox.values.toList());
      }
    } catch (e) {
      debugPrint('Error processing queue on resume: $e');
    }
  }

  void _setupQuickActions() {
    quickActions.setShortcutItems(<ShortcutItem>[
      const ShortcutItem(type: 'action_add_expense', localizedTitle: 'Add Expense', icon: 'icon_expense'),
      const ShortcutItem(type: 'action_add_income', localizedTitle: 'Add Income', icon: 'icon_income'),
      const ShortcutItem(type: 'action_view_stats', localizedTitle: 'Analytics', icon: 'icon_stats'),
      const ShortcutItem(type: 'action_add_note', localizedTitle: 'Add Note', icon: 'icon_note'),
    ]);

    quickActions.initialize((shortcutType) {
      if (navigatorKey.currentState == null) {
        _pendingQuickAction = shortcutType;
      } else {
        _handleQuickAction(shortcutType);
      }
    });
  }

  void _handleQuickAction(String shortcutType) {
    if (shortcutType == 'action_add_expense') {
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => const AddTransactionScreen(),
          settings: const RouteSettings(arguments: 'Expense'),
        ),
      );
    } else if (shortcutType == 'action_add_income') {
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => const AddTransactionScreen(),
          settings: const RouteSettings(arguments: 'Income'),
        ),
      );
    } else if (shortcutType == 'action_view_stats') {
      navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => const StatisticsScreen()),
      );
    } else if (shortcutType == 'action_add_note') {
      navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => const AddNoteScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(languageProvider);
    final splashFinished = ref.watch(initialSplashProvider);
    final fontFamily = ref.watch(fontProvider);

    return MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [
        AppNavigatorObserver(),
      ],
      builder: (context, child) {
        return AppTouchTracker(child: child ?? const SizedBox());
      },
      title: 'Hishabio',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(context, Brightness.light, locale, fontFamily),
      themeMode: themeMode,
      themeAnimationDuration: Duration.zero,
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en', ''), 
        Locale('bn', ''),
        Locale('es', ''),
        Locale('hi', ''),
        Locale('ar', ''),
      ],
      home: splashFinished.when(
        data: (_) {
          // If there's a pending quick action, execute it after the frame
          if (_pendingQuickAction != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _handleQuickAction(_pendingQuickAction!);
              _pendingQuickAction = null;
            });
          }

          final profileState = ref.watch(profileManagerProvider);
          if (profileState.profiles.isEmpty) {
            return const WelcomeOptionsScreen();
          }

          // Always return MainLayout (No Login required)
          return const MainLayout();
        },
        loading: () => const SplashScreen(),
        error: (err, stack) => const MainLayout(),
      ),
    );
  }

  ThemeData _buildTheme(BuildContext context, Brightness brightness, Locale locale, String fontFamily) {
    final baseTheme = brightness == Brightness.light ? AppTheme.lightTheme : AppTheme.darkTheme;
    
    // If user chose default 'Inter', use GoogleFonts logic or just fallback to baseTheme
    if (fontFamily == 'Inter') {
      final textTheme = locale.languageCode == 'bn'
          ? GoogleFonts.hindSiliguriTextTheme(baseTheme.textTheme)
          : GoogleFonts.outfitTextTheme(baseTheme.textTheme);
      return baseTheme.copyWith(textTheme: textTheme);
    } else {
      // Use the custom font from assets
      return baseTheme.copyWith(
        textTheme: baseTheme.textTheme.apply(fontFamily: fontFamily),
      );
    }
  }
}
