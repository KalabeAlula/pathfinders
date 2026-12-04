import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tracks whether the app is currently serving cached data because a network
/// sync failed.
class OfflineStatus extends ChangeNotifier {
  bool _isOffline = false;

  bool get isOffline => _isOffline;

  void markOffline() {
    if (_isOffline) return;
    _isOffline = true;
    notifyListeners();
  }

  void markOnline() {
    if (!_isOffline) return;
    _isOffline = false;
    notifyListeners();
  }
}

final offlineStatusProvider = Provider<OfflineStatus>((ref) {
  final status = OfflineStatus();
  ref.onDispose(status.dispose);
  return status;
});
