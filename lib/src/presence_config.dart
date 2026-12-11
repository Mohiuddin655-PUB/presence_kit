import 'package:flutter/foundation.dart' show ValueListenable;

import 'presence_remote.dart';

/// How the backend learns that a phone is gone.
enum PresenceMode {
  /// The backend runs a disconnect write itself when it loses the phone (Firebase Realtime Database, Supabase, a
  /// socket server).
  server,

  /// The backend can't: each connection keeps its own time fresh, and one not freshened within
  /// [PresenceConfig.staleAfter] is taken as gone (Firestore, plain HTTP).
  heartbeat,
}

/// What the account's node keeps.
enum PresenceTrack {
  /// One state for the account, shared by its devices: the last device to write wins.
  state,

  /// One connection for each device ([PresenceRemote.deviceId]): online while any one of them is open.
  devices,
}

/// Something the package couldn't do, for the app to record: [where] is one of PresenceErrors.
typedef PresenceErrorReporter = void Function(Object error, StackTrace stack, String where);

/// What the app gives [Presences.init]: its backend, the account's switches, and every time the flow waits.
class PresenceConfig {
  /// Throws an [ArgumentError] when [staleAfter] is under twice [heartbeatEvery]: one late beat would show someone
  /// offline.
  PresenceConfig({
    required this.remote,
    required this.activeStatus,
    required this.mayUse,
    required this.phoneOnline,
    this.mode = PresenceMode.server,
    this.track = PresenceTrack.state,
    this.offlineGrace = Duration.zero,
    this.unwatchGrace = const Duration(seconds: 8),
    this.rewatchAfter = const Duration(minutes: 1),
    this.heartbeatEvery = const Duration(seconds: 60),
    this.staleAfter = const Duration(minutes: 2),
    this.signOutTimeout = const Duration(seconds: 3),
    this.beatWhileOnline = false,
    this.countRefresh = const Duration(minutes: 1),
    this.countLive = true,
    this.onError,
  }) {
    if (staleAfter < heartbeatEvery * 2) {
      throw ArgumentError.value(staleAfter, 'staleAfter', 'must be at least twice heartbeatEvery');
    }
  }

  /// The backend: where and how presence is written and read.
  final PresenceRemote remote;

  /// The account's Active Status: false hides the account (offline, no last active).
  final ValueListenable<bool> activeStatus;

  /// The account may use the app: false (banned, suspended) hides it as Active Status off does.
  final ValueListenable<bool> mayUse;

  /// This phone can reach the internet: while false, nobody's presence is given, as it may be old.
  final ValueListenable<bool> phoneOnline;

  /// How the backend learns that a phone is gone.
  final PresenceMode mode;

  /// What the account's node keeps: one state, or one connection for each device.
  final PresenceTrack track;

  /// The app left the screen: offline only after this. Zero (the default) writes it at once: Android may freeze an app
  /// within seconds of leaving the screen, before a timer runs, and a frozen app's connection still looks open to the
  /// server, so it would stay online.
  final Duration offlineGrace;

  /// No screen shows someone: their listener closes only after this.
  final Duration unwatchGrace;

  /// Someone's listener was refused (not allowed, or not yet) or failed while a screen still shows them: listened to again
  /// after this, then twice as long each time up to 16 times it, and at once when the phone's net comes back.
  final Duration rewatchAfter;

  /// A beat while online: heartbeat mode refreshes the connection's own time; server mode, only with [beatWhileOnline],
  /// the last active time.
  final Duration heartbeatEvery;

  /// heartbeat mode: a connection not freshened within this is gone. server mode with [beatWhileOnline]: someone online
  /// whose last active time is older than this is shown offline (a frozen app whose disconnect write never ran); its
  /// watch must give that time on each beat.
  final Duration staleAfter;

  /// server mode: beat while online too, refreshing the last active time, for a backend whose disconnect write can't
  /// set a time. heartbeat mode always beats.
  final bool beatWhileOnline;

  /// With [countLive] off, the online count is read again this often while anyone listens.
  final Duration countRefresh;

  /// The online count is listened to live ([PresenceRemote.watchCount]), the default: one download per server count.
  /// Off, it is read every [countRefresh] instead.
  final bool countLive;

  /// The longest [Presences.stop] and [Presences.remove] wait for their write.
  final Duration signOutTimeout;

  /// Told of each failure the flow carries on from.
  final PresenceErrorReporter? onError;
}
