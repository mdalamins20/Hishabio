# ==============================================================================
# Hishabio Production ProGuard / R8 Anti-Reverse-Engineering Rules
# ==============================================================================

# Aggressive optimization & repackaging to hinder reverse engineering
-optimizationpasses 5
-allowaccessmodification
-repackageclasses 'o'
-renamesourcefileattribute SourceFile
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*

# Strip verbose/debug Android logs in release builds
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}

# Flutter Engine & MainActivity MethodChannel
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.hishabio.app.MainActivity { *; }

# AndroidX FileProvider for In-App APK Updater
-keep class androidx.core.content.FileProvider { *; }

# Google Play Core
-dontwarn com.google.android.play.core.**
-keep class com.google.android.play.core.** { *; }

# Google Sign In & Play Services
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Flutter Secure Storage & Tink Crypto
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.it_nomads.fluttersecurestorage.**
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**

# Flutter Local Notifications
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**

# General Firebase if used
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**

# Flutter Quill Native Bridge (Pigeon MethodChannel classes - prevents Note editor crashes in release!)
-keep class dev.flutterquill.** { *; }
-dontwarn dev.flutterquill.**

# Mobile Scanner & ML Kit Barcode Scanning
-keep class dev.steenbakker.mobile_scanner.** { *; }
-dontwarn dev.steenbakker.mobile_scanner.**
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
