import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import '../error_codes/presence_errors.dart';
import 'presence_config.dart';
import 'presence_remote.dart';
import 'user_presence.dart';

/// Someone on screen, as [PresenceWatches] follows them.
class _Watch {
  _Watch(this.uid);

  final String uid;
  final value = ValueNotifier<UserPresence?>(null);
  PresenceNode? node;
  StreamSubscription<PresenceNode?>? updates;
  int screens = 0;
  Timer? closing;
  Timer? stale;

  /// Listening again after a refusal or a failure, and how many in a row.
  Timer? again;
  int failures = 0;

  void close() {
    closing?.cancel();
    stale?.cancel();
    again?.cancel();
    again = null;
    unawaited(updates?.cancel());
    updates = null;
  }
}

/// Others' presence (flowcharts/presences, from watch to what the UI is given): one listener for each person in the
/// whole app, shared by every screen that shows them, live while any of them is on screen.
class PresenceWatches {
  /// Gives again each time this phone's net changes.
  PresenceWatches(this._config) {
    _config.phoneOnline.addListener(_netChanged);
  }

  final PresenceConfig _config;
  final _watched = <String, _Watch>{};

  /// A uid is kept: watches listen; until then they wait.
  bool _started = false;

  /// [uid] is on screen: their presence, changing as it changes; null while there is nothing to show. Each watch
  /// needs its [unwatch].
  ValueListenable<UserPresence?> watch(String uid) {
    if (uid.isEmpty) return ValueNotifier(null);
    var watched = _watched[uid];
    if (watched == null) {
      watched = _Watch(uid);
      _watched[uid] = watched;
      if (_started) _listen(uid, watched);
    }
    watched.closing?.cancel();
    watched.closing = null;
    watched.screens++;
    return watched.value;
  }

  /// [uid] left a screen: their listener closes unwatchGrace after the last one.
  void unwatch(String uid) {
    final watched = _watched[uid];
    if (watched == null || watched.screens == 0) return;
    watched.screens--;
    if (watched.screens > 0) return;
    watched.closing = Timer(_config.unwatchGrace, () => _drop(uid, watched));
  }

  /// Signed in: every watch kept waiting listens.
  void start() {
    _started = true;
    for (final MapEntry(key: uid, value: watched) in _watched.entries) {
      if (watched.updates == null) _listen(uid, watched);
    }
  }

  /// Signed out or deleted: every listener closed, every watch forgotten.
  void stop() {
    _started = false;
    for (final watched in _watched.values) {
      watched.close();
      watched.value.value = null;
    }
    _watched.clear();
  }

  /// Not used any more (tests, a reset).
  void dispose() {
    stop();
    _config.phoneOnline.removeListener(_netChanged);
  }

  void _listen(String uid, _Watch watched) {
    watched.again?.cancel();
    watched.again = null;
    watched.updates = _config.remote
        .watch(uid, devices: _config.track == PresenceTrack.devices)
        .listen(
          (node) {
            watched.node = node;
            watched.failures = 0;
            _give(watched);
          },
          onError: (Object error, StackTrace stack) {
            // Refused (not allowed, or not yet) is expected; anything else is worth a report.
            if (error is! PresenceRefused) _config.onError?.call(error, stack, PresenceErrors.watch);
            _failed(uid, watched);
          },
        );
  }

  /// The listener ended with an error: nothing shown meanwhile, but the watch is kept (each screen holds its value) and
  /// listens again later, as a refusal or a failure may not last.
  void _failed(String uid, _Watch watched) {
    if (watched.screens == 0) return _drop(uid, watched);
    // Shown on a screen, so no closing is waiting.
    watched.close();
    // What it heard may be old now: nothing is shown until it hears again.
    watched.node = null;
    watched.value.value = null;
    final wait = _config.rewatchAfter * (1 << (watched.failures < 4 ? watched.failures : 4));
    watched.failures++;
    watched.again = Timer(wait, () => _relisten(uid, watched));
  }

  /// [watched] listened to again, while it is still wanted and has no listener.
  void _relisten(String uid, _Watch watched) {
    if (_started && _watched[uid] == watched && watched.updates == null) _listen(uid, watched);
  }

  void _drop(String uid, _Watch watched) {
    if (_watched[uid] == watched) _watched.remove(uid);
    watched.close();
    watched.value.value = null;
  }

  void _netChanged() {
    final online = _config.phoneOnline.value;
    for (final MapEntry<String, _Watch>(key: uid, value: watched) in _watched.entries.toList()) {
      // Back online: one waiting after a failure listens again now.
      if (online && watched.updates == null && watched.again != null) {
        _relisten(uid, watched);
      } else {
        _give(watched);
      }
    }
  }

  /// What the UI is given now; heartbeat mode: given again when it goes stale; server mode with beatWhileOnline: see
  /// [_giveServer].
  void _give(_Watch watched) {
    watched.stale?.cancel();
    watched.stale = null;
    if (!_config.phoneOnline.value) {
      // It may be old.
      watched.value.value = null;
      return;
    }
    final devices = _config.track == PresenceTrack.devices;
    final staleAfter = _config.staleAfter;
    final serverNow = DateTime.now().add(_config.remote.clockOffset);
    if (_config.mode == PresenceMode.server) return _giveServer(watched, devices, serverNow, staleAfter);
    watched.value.value = UserPresence.of(watched.node, devices: devices, serverNow: serverNow, staleAfter: staleAfter);
    final staleAt = UserPresence.staleAt(watched.node, staleAfter, devices: devices);
    if (staleAt == null || !staleAt.isAfter(serverNow)) return;
    watched.stale = Timer(staleAt.difference(serverNow), () => _give(watched));
  }

  /// server mode. Online by its state (or connections); with beatWhileOnline, while its last active time, read once
  /// when listened to, is fresher than staleAfter: a frozen app's connection looks open, so its disconnect write never
  /// runs. When it would go stale it is listened to again, which reads the time again; still stale, it shows offline
  /// with that time and is checked again each staleAfter while on screen.
  void _giveServer(_Watch watched, bool devices, DateTime serverNow, Duration staleAfter) {
    final node = watched.node;
    final given = UserPresence.of(node, devices: devices);
    if (node == null || given == null || !given.online || !_config.beatWhileOnline || node.at <= 0) {
      watched.value.value = given;
      return;
    }
    final staleAt = DateTime.fromMillisecondsSinceEpoch(node.at).add(staleAfter);
    final fresh = staleAt.isAfter(serverNow);
    watched.value.value = fresh ? given : UserPresence(online: false, lastActive: DateTime.fromMillisecondsSinceEpoch(node.at));
    watched.stale = Timer(fresh ? staleAt.difference(serverNow) : staleAfter, () => _reread(watched));
  }

  /// [watched] listened to again, so its last active time is read again; what it shows stays until then.
  void _reread(_Watch watched) {
    watched.stale = null;
    if (!_started || _watched[watched.uid] != watched || watched.updates == null) return;
    unawaited(watched.updates?.cancel());
    watched.updates = null;
    _listen(watched.uid, watched);
  }
}
