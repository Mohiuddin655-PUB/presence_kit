/// One account's presence as the backend keeps it, read back by [PresenceRemote.watch].
class PresenceNode {
  /// See each field.
  const PresenceNode({this.state, this.at = 0, this.hidden = false, this.connections = const {}, this.version});

  /// online, offline (or idle).
  final String? state;

  /// When state last changed, or its last beat (ms, the server's clock); 0: no last active.
  final int at;

  /// Active Status off, or the account banned or suspended.
  final bool hidden;

  /// Devices track: each device open now, by its id: its last beat (ms, the server's clock) in heartbeat mode, null in
  /// server mode.
  final Map<String, int?> connections;

  /// Devices track: the version mark; null when the state track, or an older version, wrote the node.
  final int? version;
}

/// The backend refused to give someone's presence: not a contact, unmatched or blocked.
class PresenceRefused implements Exception {
  /// A refusal, with the backend's own [cause] when it has one.
  const PresenceRefused([this.cause]);

  /// What the backend said.
  final Object? cause;

  @override
  String toString() => 'PresenceRefused($cause)';
}

/// The app's backend for presence: where and how each step of the flow is written and read. Every write adds to the
/// account's node and never replaces it. [device], in each write: the devices track's own connection, null in the state
/// track.
abstract interface class PresenceRemote {
  /// True while connected to the backend, and each time that changes.
  Stream<bool> get connected;

  /// How far the phone's clock is behind the server's (server minus phone).
  Duration get clockOffset;

  /// Devices track: this device's own id, unique among the account's devices: made once and kept on the phone, the same
  /// at every Go online, so a write the phone sent late lands on it and the next offline or disconnect write removes it.
  String deviceId();

  /// server mode: when the backend loses the phone, it writes [uid] offline ([device]: removes that connection instead)
  /// and sets at to its own time, itself; on a node that is gone, it must bring nothing back.
  Future<void> leaveDisconnect(String uid, {String? device});

  /// server mode: the disconnect write left is cancelled.
  Future<void> cancelDisconnect(String uid);

  /// State online, not hidden, at the server's time; [device]: with that connection (true in server mode, the
  /// server's time in heartbeat mode) and the version mark [version].
  Future<void> online(String uid, {String? device, bool heartbeat = false, int? version});

  /// State offline, at the server's time; [device]: that connection removed too.
  Future<void> offline(String uid, {String? device, Duration? timeout});

  /// State offline, at 0, hidden; [device]: that connection removed too.
  Future<void> hidden(String uid, {String? device, Duration? timeout});

  /// One beat, only where the node ([device]: that connection) is still there: [device] in heartbeat mode, that
  /// connection's time; else at. False when it is gone.
  Future<bool> beat(String uid, {String? device, bool heartbeat = false});

  /// Devices track, heartbeat mode: [uid]'s connections not freshened within [staleAfter] removed.
  Future<void> removeStale(String uid, Duration staleAfter);

  /// The whole node removed (Delete Account).
  Future<void> remove(String uid, {Duration? timeout});

  /// server mode: the backend's connection closed and opened again, so the server runs the disconnect write left.
  Future<void> reconnect();

  /// How many have the app open, as the server last counted it; null when there is none.
  Future<int?> readCount();

  /// The same count, each time the server writes it again (only with PresenceConfig.countLive).
  Stream<int?> watchCount();

  /// [uid]'s node, each time it changes; null when there is none. Fails with [PresenceRefused] when not allowed.
  /// [devices]: the devices track, whose connections and version mark are given too. The last active time may be read
  /// only when needed, not on each beat: when they go offline, and, for PresenceConfig.beatWhileOnline, once each time
  /// it is listened to while they are online.
  Stream<PresenceNode?> watch(String uid, {bool devices = false});
}
