import 'presence_remote.dart';

/// Someone's presence, as data only: how it looks is the app's to decide.
class UserPresence {
  /// See each field.
  const UserPresence({required this.online, this.lastActive});

  /// The offline state with no last active (hidden, or never shared).
  static const hidden = UserPresence(online: false);

  /// Any one of their devices has the app open now.
  final bool online;

  /// When they were last active, when not [online] and they share it; null otherwise.
  final DateTime? lastActive;

  /// What [node] gives (flowcharts/presences, Their presence, as given to the UI), the phone online. [serverNow] and
  /// [staleAfter]: heartbeat mode only, a connection fresher than [staleAfter] counts as open.
  static UserPresence? of(PresenceNode? node, {DateTime? serverNow, Duration? staleAfter}) {
    if (node == null) return null;
    if (node.hidden) return hidden;
    if (node.version != null) {
      if (_anyOpen(node, serverNow, staleAfter)) return const UserPresence(online: true);
    } else if (node.state == 'online') {
      // An older version wrote it: its state is all there is.
      return const UserPresence(online: true);
    }
    final last = _lastActive(node, staleAfter);
    return UserPresence(online: false, lastActive: last > 0 ? DateTime.fromMillisecondsSinceEpoch(last) : null);
  }

  /// When [node]'s freshest connection goes stale (heartbeat mode); null when none is open.
  static DateTime? staleAt(PresenceNode? node, Duration staleAfter) {
    final newest = _newestBeat(node);
    return newest == null ? null : DateTime.fromMillisecondsSinceEpoch(newest).add(staleAfter);
  }

  static bool _anyOpen(PresenceNode node, DateTime? serverNow, Duration? staleAfter) {
    if (node.connections.isEmpty) return false;
    if (staleAfter == null || serverNow == null) return true;
    final fresh = serverNow.subtract(staleAfter).millisecondsSinceEpoch;
    return node.connections.values.any((beat) => beat != null && beat > fresh);
  }

  /// at, or, heartbeat mode, a stale connection's time when newer.
  static int _lastActive(PresenceNode node, Duration? staleAfter) {
    final newest = staleAfter == null ? null : _newestBeat(node);
    return newest != null && newest > node.at ? newest : node.at;
  }

  static int? _newestBeat(PresenceNode? node) {
    final beats = node?.connections.values.whereType<int>();
    if (beats == null || beats.isEmpty) return null;
    return beats.reduce((a, b) => a > b ? a : b);
  }

  @override
  bool operator ==(Object other) => other is UserPresence && other.online == online && other.lastActive == lastActive;

  @override
  int get hashCode => Object.hash(online, lastActive);
}
