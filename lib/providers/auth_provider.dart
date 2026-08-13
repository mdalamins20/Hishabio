import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/auth_service.dart';
// Provider for the AuthService instance
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

// StreamProvider to listen to authentication state changes
final authStateProvider = StreamProvider<dynamic>((ref) {
  final authService = ref.watch(authServiceProvider);
  return authService.authStateChanges;
});
