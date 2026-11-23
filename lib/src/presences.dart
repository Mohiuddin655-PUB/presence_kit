import 'package:flutter/foundation.dart' show ValueListenable;

import 'own_presence.dart';
import 'presence_count.dart';
import 'presence_config.dart';
import 'presence_watches.dart';
import 'user_presence.dart';

/// Who is online (docs/anom/architectures/*/presences): the signed-in account's own presence, and others' while they
/// are on screen. [init] once, then [i].
class Presences {
  Presences._(PresenceConfig config) : _own = OwnPresence(config), _watches = PresenceWatches(config), count = PresenceCount(config);

  static Presences? _instance;

  /// The one started by [init].
  static Presences get i => _instance ?? (throw StateError('Presences.init has not been called'));

  /// Starts the package with the app's [config]; once, after the Flutter binding is ready.
  static void init(PresenceConfig config) {
    if (_instance != null) throw StateError('Presences.init was called twice');
    _instance = Presences._(config);
  }

  final OwnPresence _own;

  /// How many have the app open (manual; PresenceCounter does it itself): followed while anyone listens; null while
  /// there is none. Remove each listener added.
  final PresenceCount count;
  final PresenceWatches _watches;

  /// [uid] is signed in (a login, or a launch still signed in): online while on screen, and others' watches listen.
  void start(String uid) {
    _own.start(uid);
    if (_own.uid.isNotEmpty) _watches.start();
  }

  /// Logout, before the sign-out, while it may still write: offline (or hidden), nothing left online, every listener
  /// closed. [signedIn] false (signed out already, as by the server): nothing written, the backend takes the
  /// connection as gone.
  Future<void> stop({bool signedIn = true}) async {
    _watches.stop();
    await _own.stop(write: signedIn);
  }

  /// Delete Account, before the account goes: the whole presence removed; others' listeners stay until [stop], called
  /// once the account is gone (it writes nothing then). Throws when it isn't removed; [start] again then, as also when
  /// the account isn't deleted.
  Future<void> remove() => _own.remove();

  /// [uid] is on screen (manual; PresenceBuilder does it itself): their presence, changing as it changes; null while
  /// there is nothing to show. Each watch needs its [unwatch].
  ValueListenable<UserPresence?> watch(String uid) => _watches.watch(uid);

  /// [uid] left a screen; once for each [watch].
  void unwatch(String uid) => _watches.unwatch(uid);
}
