import 'dart:async' show StreamController;

import 'presence_remote.dart';

/// A backend kept in memory, for demos and debug builds: every account's node, the disconnect writes left, and who
/// may not be read.
class MemoryPresenceRemote implements PresenceRemote {
  final _nodes = <String, PresenceNode>{};
  final _changes = StreamController<String>.broadcast();
  final _links = StreamController<bool>.broadcast();
  final _counts = StreamController<int?>.broadcast();
  int? _count;

  /// The disconnect write left, by uid: the device's connection to remove, or null to write offline.
  final _disconnects = <String, String?>{};
  bool _connected = true;
  static int _devices = 0;

  /// This instance's device: one id for its whole life.
  final _device = 'memory-${_devices++}';

  /// Uids whose presence is refused (not a contact).
  final refused = <String>{};

  /// Sets [uid]'s node as another device would; null removes it.
  void put(String uid, PresenceNode? node) {
    if (node == null) {
      _nodes.remove(uid);
    } else {
      _nodes[uid] = node;
    }
    _changes.add(uid);
  }

  /// Sets the online count as a server would.
  void putCount(int? count) {
    _count = count;
    _counts.add(count);
  }

  /// The phone connects or loses the backend; lost, the disconnect writes left run.
  void setConnected(bool connected) {
    _connected = connected;
    if (!connected) _runDisconnects();
    _links.add(connected);
  }

  /// Not used any more.
  Future<void> dispose() async {
    await _changes.close();
    await _links.close();
    await _counts.close();
  }

  @override
  Stream<bool> get connected async* {
    yield _connected;
    yield* _links.stream;
  }

  @override
  Duration get clockOffset => Duration.zero;

  @override
  String deviceId() => _device;

  @override
  Future<void> leaveDisconnect(String uid, {String? device}) async => _disconnects[uid] = device;

  @override
  Future<void> cancelDisconnect(String uid) async => _disconnects.remove(uid);

  @override
  Future<void> online(String uid, {String? device, bool heartbeat = false, int? version}) async {
    final node = _nodes[uid];
    final now = _now;
    final connections = {...?node?.connections, ?device: heartbeat ? now : null};
    _edit(uid, connections, at: now, state: 'online', version: version);
  }

  @override
  Future<void> offline(String uid, {String? device, Duration? timeout}) async {
    final node = _nodes[uid];
    _edit(uid, {...?node?.connections}..remove(device), at: _now, state: 'offline', hidden: node?.hidden ?? false);
  }

  @override
  Future<void> hidden(String uid, {String? device, Duration? timeout}) async {
    final node = _nodes[uid];
    _edit(uid, {...?node?.connections}..remove(device), at: 0, state: 'offline', hidden: true);
  }

  @override
  Future<bool> beat(String uid, {String? device, bool heartbeat = false}) async {
    final node = _nodes[uid];
    if (node == null || (device != null && !node.connections.containsKey(device))) return false;
    final now = _now;
    final own = device != null && heartbeat;
    final connections = own ? {...node.connections, device: now} : node.connections;
    _edit(uid, connections, at: own ? node.at : now, state: node.state, hidden: node.hidden);
    return true;
  }

  @override
  Future<void> removeStale(String uid, Duration staleAfter) async {
    final node = _nodes[uid];
    if (node == null) return;
    final fresh = _now - staleAfter.inMilliseconds;
    final kept = {
      for (final MapEntry(:key, :value) in node.connections.entries)
        if (value == null || value > fresh) key: value,
    };
    _edit(uid, kept, at: node.at, state: node.state, hidden: node.hidden);
  }

  @override
  Future<void> remove(String uid, {Duration? timeout}) async => put(uid, null);

  @override
  Future<void> reconnect() async => _runDisconnects();

  @override
  Future<int?> readCount() async => _count;

  @override
  Stream<int?> watchCount() async* {
    yield _count;
    yield* _counts.stream;
  }

  @override
  Stream<PresenceNode?> watch(String uid, {bool devices = false}) async* {
    if (refused.contains(uid)) throw PresenceRefused(uid);
    yield _nodes[uid];
    yield* _changes.stream.where((changed) => changed == uid).map((_) => _nodes[uid]);
  }

  int get _now => DateTime.now().millisecondsSinceEpoch;

  /// Writes offline (devices track: removes the connection) and sets at, as the real one does: nothing comes back to a
  /// node that is gone.
  void _runDisconnects() {
    for (final MapEntry(key: uid, value: device) in _disconnects.entries.toList()) {
      final node = _nodes[uid];
      if (node == null) continue;
      if (device == null) {
        _edit(uid, node.connections, at: _now, state: 'offline', hidden: node.hidden);
      } else if (node.connections.containsKey(device)) {
        _edit(uid, {...node.connections}..remove(device), at: _now, state: node.state, hidden: node.hidden);
      }
    }
    _disconnects.clear();
  }

  void _edit(String uid, Map<String, int?> connections, {required int at, String? state, bool hidden = false, int? version}) {
    put(uid, PresenceNode(connections: connections, at: at, hidden: hidden, state: state, version: version ?? _nodes[uid]?.version));
  }
}
