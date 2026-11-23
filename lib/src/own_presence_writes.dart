import 'dart:async' show Timer, TimeoutException, unawaited;

import '../error_codes/presence_errors.dart';
import 'presence_config.dart';

/// The writes of [OwnPresence] (flowcharts/presences: Go online, Heartbeat, Go offline, Write hidden), and the state
/// they share.
abstract class OwnPresenceWrites {
  /// Writes to [config]'s backend.
  OwnPresenceWrites(this.config);

  /// What the app gave.
  final PresenceConfig config;

  /// The version mark this package writes.
  static const version = 1;

  /// The signed-in uid; empty when none.
  String uid = '';

  /// This connection: the one this device last wrote; null when it has none.
  String? connection;

  /// Hidden was written since it connected.
  bool hiddenWritten = false;

  /// Connected to the backend now.
  bool connected = false;

  /// The app is on screen.
  bool onScreen = true;

  Timer? _beats;

  bool get _heartbeat => config.mode == PresenceMode.heartbeat;

  /// Active Status on and the account may use the app.
  bool get shown => config.activeStatus.value && config.mayUse.value;

  /// The connection is lost or forgotten: the next Go online writes a new one.
  void forgetConnection() {
    stopBeats();
    connection = null;
    hiddenWritten = false;
  }

  /// A new connection: its disconnect write (server mode) or the stale ones removed (heartbeat mode), then online.
  Future<void> writeOnline(String id) async {
    final remote = config.remote;
    final made = remote.newConnectionId();
    // Kept before the write, so a logout meanwhile knows what to remove.
    connection = made;
    final written = await _write(PresenceErrors.online, () async {
      if (_heartbeat) {
        await _removeStale(id);
      } else {
        await remote.leaveDisconnect(id, made);
      }
      await remote.online(id, made, heartbeat: _heartbeat, version: version);
    });
    if (connection != made) return;
    if (!written) {
      connection = null;
      return;
    }
    hiddenWritten = false;
    _beats?.cancel();
    // server mode needs no beat: its disconnect write sets the last active time.
    if (_heartbeat || config.beatWhileOnline) _beats = Timer.periodic(config.heartbeatEvery, (_) => unawaited(_beat()));
  }

  /// This connection removed; offline with the server's time. [timeout] (signing out): a write still queued counts as
  /// not written, as it won't be sent once signed out. False when this connection is still there.
  Future<bool> writeOffline(String id, {Duration? timeout}) async {
    stopBeats();
    final made = connection;
    if (made == null) return true;
    final written = await _write(PresenceErrors.offline, () => config.remote.offline(id, made, timeout: timeout), queuedCounts: timeout == null);
    if (!written) return false;
    await cancelDisconnectIfAny(id);
    if (connection == made) connection = null;
    return true;
  }

  /// This connection removed; offline, at 0, hidden. The heartbeat stops first, so no beat brings it back. As
  /// [writeOffline] for [timeout] and what it gives.
  Future<bool> writeHidden(String id, {Duration? timeout}) async {
    stopBeats();
    final made = connection;
    final written = await _write(PresenceErrors.hidden, () => config.remote.hidden(id, made, timeout: timeout), queuedCounts: timeout == null);
    if (!written) return made == null;
    hiddenWritten = true;
    await cancelDisconnectIfAny(id);
    if (connection == made) connection = null;
    return true;
  }

  /// server mode: the disconnect write left for this connection cancelled. [throws]: a failure is passed on.
  Future<void> cancelDisconnectIfAny(String id, {bool throws = false}) async {
    final made = connection;
    if (_heartbeat || made == null) return;
    try {
      await config.remote.cancelDisconnect(id, made);
    } on Object catch (error, stack) {
      if (throws) rethrow;
      if (error is! TimeoutException) config.onError?.call(error, stack, PresenceErrors.offline);
    }
  }

  /// server mode: the backend reconnected, so the server runs the disconnect write left; heartbeat mode: nothing, it
  /// goes stale.
  Future<void> reconnectIfServer() async {
    if (_heartbeat) return;
    try {
      await config.remote.reconnect();
    } on Object catch (error, stack) {
      config.onError?.call(error, stack, PresenceErrors.connection);
    }
  }

  /// The heartbeat stopped, if any.
  void stopBeats() {
    _beats?.cancel();
    _beats = null;
  }

  /// [write] done, or, [queuedCounts], kept by the backend to send once connected (a timeout). A failure is recorded
  /// at [where]; false then.
  Future<bool> _write(String where, Future<void> Function() write, {bool queuedCounts = true}) async {
    try {
      await write();
      return true;
    } on TimeoutException {
      return queuedCounts;
    } on Object catch (error, stack) {
      config.onError?.call(error, stack, where);
      return false;
    }
  }

  Future<void> _beat() async {
    final id = uid;
    final made = connection;
    if (id.isEmpty || made == null) return stopBeats();
    // Cut off: skipped; heartbeat mode, it goes stale if it stays so.
    if (!connected) return;
    try {
      if (await config.remote.beat(id, made, heartbeat: _heartbeat)) return;
      // Gone (removed, or the account deleted): nothing brought back.
      if (connection == made) connection = null;
      stopBeats();
    } on TimeoutException {
      // Tried again at the next beat.
    } on Object catch (error, stack) {
      config.onError?.call(error, stack, PresenceErrors.beat);
    }
  }

  Future<void> _removeStale(String id) async {
    try {
      await config.remote.removeStale(id, config.staleAfter);
    } on Object catch (error, stack) {
      // One not removed waits for the next time.
      if (error is! TimeoutException) config.onError?.call(error, stack, PresenceErrors.stale);
    }
  }
}
