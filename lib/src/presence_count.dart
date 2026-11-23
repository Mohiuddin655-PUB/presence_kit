import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show VoidCallback, ValueNotifier;

import '../error_codes/presence_errors.dart';
import 'presence_config.dart';

/// How many have the app open, as the server last counted it (docs/anom/architectures/*/online_count, presence_kit):
/// one for the whole app, followed only while anyone listens; null while there is none. The counting is the server's;
/// this only reads it, every [PresenceConfig.countRefresh], or live with [PresenceConfig.countLive].
class PresenceCount extends ValueNotifier<int?> {
  /// Reads again when this phone is back online.
  PresenceCount(this._config) : super(null) {
    _config.phoneOnline.addListener(_netChanged);
  }

  final PresenceConfig _config;
  int _listeners = 0;
  Timer? _timer;
  StreamSubscription<int?>? _live;
  Future<void>? _reading;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_listeners++ == 0) _follow();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_listeners == 0) return;
    // No one listens: the timer or the live listener stops; the count stays for the next one.
    if (--_listeners == 0) _stop();
  }

  @override
  void dispose() {
    _stop();
    _config.phoneOnline.removeListener(_netChanged);
    super.dispose();
  }

  void _follow() {
    if (_config.countLive) {
      _live = _config.remote.watchCount().listen(
        (count) => value = count,
        onError: (Object error, StackTrace stack) => _config.onError?.call(error, stack, PresenceErrors.count),
      );
      return;
    }
    unawaited(_read());
    _timer = Timer.periodic(_config.countRefresh, (_) => unawaited(_read()));
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    unawaited(_live?.cancel());
    _live = null;
  }

  /// Offline: skipped, read once back. A read already running is the one waited for.
  Future<void> _read() {
    if (!_config.phoneOnline.value) return Future.value();
    // Not a finally: the same read must be what a second caller waits for.
    return _reading ??= _readNow().whenComplete(() => _reading = null);
  }

  Future<void> _readNow() async {
    try {
      value = await _config.remote.readCount();
    } on Object catch (error, stack) {
      // Kept as it was; read again at the next countRefresh.
      _config.onError?.call(error, stack, PresenceErrors.count);
    }
  }

  void _netChanged() {
    if (_listeners > 0 && !_config.countLive) unawaited(_read());
  }
}
