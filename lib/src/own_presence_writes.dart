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

  /// The version mark the devices track writes.
  static const version = 1;

  /// The signed-in uid; empty when none.
  String uid = '';

  /// Online was written since it connected.
  bool onlineWritten = false;

  /// Hidden was written since it connected.
  bool hiddenWritten = false;

  /// Connected to the backend now.
  bool connected = false;

  /// The app is on screen.
  bool onScreen = true;

  Timer? _beats;

  /// Raised each time the connection is forgotten, so a Go online that ends after it changes nothing.
  int _era = 0;

  /// Raised by each write, so an offline or hidden write that ends after a newer one leaves that one's state alone.
  int _turn = 0;

  bool get _heartbeat => config.mode == PresenceMode.heartbeat;

  /// Devices track: this device's own connection; null in the state track.
  String? get _device => config.track == PresenceTrack.devices ? config.remote.deviceId() : null;

  /// Active Status on and the account may use the app.
  bool get shown => config.activeStatus.value && config.mayUse.value;

  /// The connection is lost or forgotten: the next Go online writes online again.
  void forgetConnection() {
    stopBeats();
    _era++;
    onlineWritten = false;
    hiddenWritten = false;
  }

  /// Its disconnect write (server mode) or the stale connections removed (devices track, heartbeat mode), then online.
  Future<void> writeOnline(String id) async {
    final remote = config.remote;
    final device = _device;
    final era = _era;
    _turn++;
    final written = await _write(PresenceErrors.online, () async {
      if (!_heartbeat) {
        await remote.leaveDisconnect(id, device: device);
      } else if (device != null) {
        await _removeStale(id);
      }
      await remote.online(id, device: device, heartbeat: _heartbeat, version: device == null ? null : version);
    });
    if (era != _era || !written) return;
    onlineWritten = true;
    hiddenWritten = false;
    _beats?.cancel();
    // server mode needs no beat: its disconnect write sets the last active time.
    if (_heartbeat || config.beatWhileOnline) _beats = Timer.periodic(config.heartbeatEvery, (_) => unawaited(_beat()));
  }

  /// Offline with the server's time (devices track: this connection removed too). [timeout] (signing out): a write
  /// still queued counts as not written, as it won't be sent once signed out. False when not written.
  Future<bool> writeOffline(String id, {Duration? timeout}) async {
    stopBeats();
    final turn = ++_turn;
    final written = await _write(
      PresenceErrors.offline,
      () => config.remote.offline(id, device: _device, timeout: timeout),
      queuedCounts: timeout == null,
    );
    if (!written) return false;
    // Back online meanwhile (the app came back at once): its disconnect write and state are kept.
    if (turn != _turn) return true;
    await cancelDisconnectIfAny(id);
    onlineWritten = false;
    return true;
  }

  /// Offline, at 0, hidden (devices track: this connection removed too). The heartbeat stops first, so no beat sets a
  /// time. As [writeOffline] for [timeout] and what it gives.
  Future<bool> writeHidden(String id, {Duration? timeout}) async {
    stopBeats();
    final turn = ++_turn;
    final written = await _write(
      PresenceErrors.hidden,
      () => config.remote.hidden(id, device: _device, timeout: timeout),
      queuedCounts: timeout == null,
    );
    if (!written) return false;
    if (turn != _turn) return true;
    hiddenWritten = true;
    onlineWritten = false;
    await cancelDisconnectIfAny(id);
    return true;
  }

  /// server mode: the disconnect write left cancelled. [throws]: a failure is passed on.
  Future<void> cancelDisconnectIfAny(String id, {bool throws = false}) async {
    if (_heartbeat) return;
    try {
      await config.remote.cancelDisconnect(id);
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
    if (id.isEmpty || !onlineWritten) return stopBeats();
    // Cut off: skipped; heartbeat mode, it goes stale if it stays so.
    if (!connected) return;
    try {
      if (await config.remote.beat(id, device: _device, heartbeat: _heartbeat)) return;
      // Gone (removed, or the account deleted): nothing brought back.
      onlineWritten = false;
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
