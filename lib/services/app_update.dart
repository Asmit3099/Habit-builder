import 'package:flutter/foundation.dart';

import 'native_bridge.dart';

/// How Google Play's update page was closed.
enum UpdateResult { done, cancelled, failed }

/// Makes updates from Google Play mandatory. Play finds, shows and installs
/// them, so the app itself stays offline.
///
/// Nobody is locked out by something they can't fix: when Play can't be asked
/// (no connection, not installed from Play) or the update fails, the app opens.
class AppUpdate extends ChangeNotifier {
  AppUpdate({
    required this.isBusy,
    this.isWaiting = NativeBridge.updateWaiting,
    this.showPlay = NativeBridge.startUpdate,
  });

  /// True while updating would cut something off, such as a focus session.
  final bool Function() isBusy;
  final Future<bool> Function() isWaiting;
  final Future<UpdateResult> Function() showPlay;

  /// The user closed Play's page without updating: the app stays covered.
  bool get blocked => _blocked;
  bool _blocked = false;

  bool _working = false;

  /// An update failed. Don't ask again until the app is started anew.
  bool _failed = false;

  /// Call on start and whenever the app comes back to the front.
  Future<void> check() async {
    if (_working || _failed || isBusy()) return;
    _working = true;
    final waiting = await isWaiting();
    _working = false;
    if (!waiting) {
      _setBlocked(false);
    } else if (!_blocked && !isBusy()) {
      await start();
    }
  }

  /// Opens Google Play's full-screen update page.
  Future<void> start() async {
    if (_working) return;
    _working = true;
    final result = await showPlay();
    _working = false;
    _failed = result == UpdateResult.failed;
    _setBlocked(result == UpdateResult.cancelled);
  }

  void _setBlocked(bool v) {
    if (_blocked == v) return;
    _blocked = v;
    notifyListeners();
  }
}
