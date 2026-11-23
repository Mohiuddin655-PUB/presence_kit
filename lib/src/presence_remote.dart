/// One account's presence as the backend keeps it, read back by [PresenceRemote.watch].
class PresenceNode {
  /// See each field.
  const PresenceNode({this.connections = const {}, this.at = 0, this.hidden = false, this.state, this.version});

  /// Each device open now, by its connection id: its last beat (ms, the server's clock) in heartbeat mode, null in
  /// server mode.
  final Map<String, int?> connections;

  /// When the last connection went, or its last beat (ms, the server's clock); 0: no last active.
  final int at;

  /// Active Status off, or the account banned or suspended.
  final bool hidden;

  /// online, offline (or idle): what older app versions wrote and read.
  final String? state;

  /// The version mark; null when an older app version wrote the node.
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
/// account's node and never replaces it, so another device's connection stays.
abstract interface class PresenceRemote {
  /// True while connected to the backend, and each time that changes.
  Stream<bool> get connected;

  /// How far the phone's clock is behind the server's (server minus phone).
  Duration get clockOffset;

  /// A new id for this device's connection, unique among the account's devices.
  String newConnectionId();

  /// server mode: when the backend loses the phone, it removes [uid]'s connection [id] and sets at to its own time,
  /// itself; on a node that is gone, it must bring nothing back.
  Future<void> leaveDisconnect(String uid, String id);

  /// server mode: the disconnect write left for [id] is cancelled.
  Future<void> cancelDisconnect(String uid, String id);

  /// Connection [id] written (true in server mode, the server's time in heartbeat mode), with state online, not
  /// hidden, at the server's time and the version mark [version].
  Future<void> online(String uid, String id, {required bool heartbeat, required int version});

  /// Connection [id] removed, with state offline and at the server's time.
  Future<void> offline(String uid, String id, {Duration? timeout});

  /// Connection [id] removed (when given), with state offline, at 0 and hidden.
  Future<void> hidden(String uid, String? id, {Duration? timeout});

  /// One beat, only where connection [id] is still there: heartbeat mode, its time; server mode, at. False when the
  /// connection is gone.
  Future<bool> beat(String uid, String id, {required bool heartbeat});

  /// heartbeat mode: [uid]'s connections not freshened within [staleAfter] removed.
  Future<void> removeStale(String uid, Duration staleAfter);

  /// The whole node removed (Delete Account).
  Future<void> remove(String uid, {Duration? timeout});

  /// server mode: the backend's connection closed and opened again, so the server runs the disconnect writes left.
  Future<void> reconnect();

  /// How many have the app open, as the server last counted it; null when there is none.
  Future<int?> readCount();

  /// The same count, each time the server writes it again (only with PresenceConfig.countLive).
  Stream<int?> watchCount();

  /// [uid]'s node, each time it changes; null when there is none. Fails with [PresenceRefused] when not allowed.
  Stream<PresenceNode?> watch(String uid);
}
