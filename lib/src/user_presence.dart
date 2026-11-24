import 'presence_remote.dart';

/// Someone's presence, as data only: how it looks is the app's to decide.
class UserPresence {
  /// See each field.
  const UserPresence({required this.online, this.lastActive});

  /// The offline state with no last active (hidden, or never shared).
  static const hidden = UserPresence(online: false);

  /// They have the app open now.
  final bool online;

  /// When they were last active, when not [online] and they share it; null otherwise.
  final DateTime? lastActive;

  /// What [node] gives (flowcharts/presences, Their presence, as given to the UI), the phone online. [devices]: the
  /// app is on the devices track. [serverNow] and [staleAfter]: heartbeat mode only, a beat fresher than [staleAfter]
  /// counts as online.
  static UserPresence? of(PresenceNode? node, {bool devices = false, DateTime? serverNow, Duration? staleAfter}) {
    if (node == null) return null;
    if (node.hidden) return hidden;
    if (devices && node.version != null) {
      // A crash leaves its state online: its connections say it.
      if (_anyOpen(node, serverNow, staleAfter)) return const UserPresence(online: true);
    } else if (node.state == 'online' && _fresh(node.at, serverNow, staleAfter)) {
      return const UserPresence(online: true);
    }
    final last = _lastActive(node, devices, staleAfter);
    return UserPresence(online: false, lastActive: last > 0 ? DateTime.fromMillisecondsSinceEpoch(last) : null);
  }

  /// When [node] stops counting as online (heartbeat mode); null when it isn't online.
  static DateTime? staleAt(PresenceNode? node, Duration staleAfter, {bool devices = false}) {
    if (node == null) return null;
    final newest = devices && node.version != null ? _newestBeat(node) : (node.state == 'online' ? node.at : null);
    return newest == null ? null : DateTime.fromMillisecondsSinceEpoch(newest).add(staleAfter);
  }

  static bool _fresh(int time, DateTime? serverNow, Duration? staleAfter) {
    if (staleAfter == null || serverNow == null) return true;
    return time > serverNow.subtract(staleAfter).millisecondsSinceEpoch;
  }

  static bool _anyOpen(PresenceNode node, DateTime? serverNow, Duration? staleAfter) {
    if (node.connections.isEmpty) return false;
    if (staleAfter == null || serverNow == null) return true;
    return node.connections.values.any((beat) => beat != null && _fresh(beat, serverNow, staleAfter));
  }

  /// at, or, heartbeat mode on the devices track, a stale connection's time when newer.
  static int _lastActive(PresenceNode node, bool devices, Duration? staleAfter) {
    final newest = devices && staleAfter != null ? _newestBeat(node) : null;
    return newest != null && newest > node.at ? newest : node.at;
  }

  static int? _newestBeat(PresenceNode node) {
    final beats = node.connections.values.whereType<int>();
    if (beats.isEmpty) return null;
    return beats.reduce((a, b) => a > b ? a : b);
  }

  @override
  bool operator ==(Object other) => other is UserPresence && other.online == online && other.lastActive == lastActive;

  @override
  int get hashCode => Object.hash(online, lastActive);
}
