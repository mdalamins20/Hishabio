import 'dart:async';

// Mock AuthService for offline-only mode
class AuthService {
  final StreamController<dynamic> _authStateController = StreamController<dynamic>.broadcast();

  AuthService() {
    _authStateController.add(null);
  }

  Stream<dynamic> get authStateChanges => _authStateController.stream;

  dynamic get currentUser => null;

  bool get isAuthenticatedLocally => false;

  Future<dynamic> signInWithGoogle() async {
    return null;
  }

  Future<dynamic> signInWithApple() async {
    return null;
  }

  Future<void> signOut() async {
    // No-op
  }
  
  Future<void> initializeProfile(String uid, String name, String email, [String? photoUrl]) async {
    // No-op
  }

  Future<bool> syncProfileWithGoogle() async {
    return false;
  }

  Future<void> deleteUserCloudData() async {
    // No-op
  }
}
