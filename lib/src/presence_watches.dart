import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import '../error_codes/presence_errors.dart';
import 'presence_config.dart';
import 'presence_remote.dart';
import 'user_presence.dart';

/// Someone on screen, as [PresenceWatches] follows them.
class _Watch {
  final value = ValueNotifier<UserPresence?>(null);
  PresenceNode? node;
  StreamSubscription<PresenceNode?>? updates;
  int screens = 0;
  Timer? closing;
  Timer? stale;

  void close() {
    closing?.cancel();
    stale?.cancel();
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
      watched = _Watch();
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
    watched.updates = _config.remote
        .watch(uid, devices: _config.track == PresenceTrack.devices)
        .listen(
          (node) {
            watched.node = node;
            _give(watched);
          },
          onError: (Object error, StackTrace stack) {
            // Refused (not a contact, unmatched, blocked): the next watch listens again.
            if (error is! PresenceRefused) _config.onError?.call(error, stack, PresenceErrors.watch);
            _drop(uid, watched);
          },
        );
  }

  void _drop(String uid, _Watch watched) {
    if (_watched[uid] == watched) _watched.remove(uid);
    watched.close();
    watched.value.value = null;
  }

  void _netChanged() {
    for (final watched in _watched.values) {
      _give(watched);
    }
  }

  /// What the UI is given now; heartbeat mode: given again when it goes stale.
  void _give(_Watch watched) {
    watched.stale?.cancel();
    watched.stale = null;
    if (!_config.phoneOnline.value) {
      // It may be old.
      watched.value.value = null;
      return;
    }
    final devices = _config.track == PresenceTrack.devices;
    if (_config.mode == PresenceMode.server) {
      watched.value.value = UserPresence.of(watched.node, devices: devices);
      return;
    }
    final staleAfter = _config.staleAfter;
    final serverNow = DateTime.now().add(_config.remote.clockOffset);
    watched.value.value = UserPresence.of(watched.node, devices: devices, serverNow: serverNow, staleAfter: staleAfter);
    final staleAt = UserPresence.staleAt(watched.node, staleAfter, devices: devices);
    if (staleAt == null || !staleAt.isAfter(serverNow)) return;
    watched.stale = Timer(staleAt.difference(serverNow), () => _give(watched));
  }
}
