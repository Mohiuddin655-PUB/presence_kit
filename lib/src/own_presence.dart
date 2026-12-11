import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import '../error_codes/presence_errors.dart';
import 'own_presence_writes.dart';

/// The signed-in account's own presence (flowcharts/presences, from start to Delete Account): when it goes online,
/// offline or hidden. The writes themselves are in [OwnPresenceWrites].
class OwnPresence extends OwnPresenceWrites {
  /// Follows the app's lifecycle, Active Status and moderation from now on.
  OwnPresence(super.config) {
    final state = WidgetsBinding.instance.lifecycleState;
    onScreen = state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    _lifecycle = AppLifecycleListener(onShow: _show, onHide: _hide);
    _lastShown = shown;
    config.activeStatus.addListener(_switched);
    config.mayUse.addListener(_switched);
  }

  late final AppLifecycleListener _lifecycle;
  StreamSubscription<bool>? _links;
  Timer? _grace;
  Future<void>? _goingOnline;

  /// When the app last left the screen, to tell a grace that never ran (the phone froze the app) from a quick switch.
  DateTime? _hiddenAt;

  /// Active Status and may-use as last applied, so only a real change writes.
  late bool _lastShown;

  /// [id] is signed in (a login, or a launch still signed in).
  void start(String id) {
    if (id.isEmpty || id == uid) return;
    uid = id;
    unawaited(_links?.cancel());
    forgetConnection();
    _links = config.remote.connected.listen(
      _connectionChanged,
      onError: (Object error, StackTrace stack) => config.onError?.call(error, stack, PresenceErrors.connection),
    );
  }

  /// Logout: offline (or hidden) within signOutTimeout, and nothing left online. [write] false: signed out already.
  Future<void> stop({bool write = true}) async {
    final id = _forget();
    if (!write || id.isEmpty || !connected) return forgetConnection();
    final timeout = config.signOutTimeout;
    final written = await (shown ? writeOffline(id, timeout: timeout) : writeHidden(id, timeout: timeout));
    if (!written) await reconnectIfServer();
    forgetConnection();
  }

  /// Delete Account: the whole node removed within signOutTimeout. Throws when it isn't; start again then.
  Future<void> remove() async {
    final id = _forget();
    if (id.isEmpty) return;
    await cancelDisconnectIfAny(id, throws: true);
    await config.remote.remove(id, timeout: config.signOutTimeout);
    forgetConnection();
  }

  /// Not used any more (tests, a reset).
  void dispose() {
    _forget();
    _lifecycle.dispose();
    config.activeStatus.removeListener(_switched);
    config.mayUse.removeListener(_switched);
  }

  /// No grace, no uid, no connection listener, no heartbeat: the uid that was kept.
  String _forget() {
    _grace?.cancel();
    _grace = null;
    stopBeats();
    final id = uid;
    uid = '';
    unawaited(_links?.cancel());
    _links = null;
    return id;
  }

  void _connectionChanged(bool now) {
    connected = now;
    // A lost connection leaves this device none: the backend takes it as gone.
    if (!now) return forgetConnection();
    unawaited(goOnline());
  }

  /// Go online: only signed in, on screen and connected; hidden instead while it mustn't show.
  Future<void> goOnline() {
    if (uid.isEmpty || !onScreen || !connected) return Future.value();
    if (!shown) return hiddenWritten ? Future.value() : writeHidden(uid);
    if (onlineWritten) return Future.value();
    // Not a finally: the same call must be what a second caller waits for.
    return _goingOnline ??= writeOnline(uid).whenComplete(() => _goingOnline = null);
  }

  void _show() {
    onScreen = true;
    _grace?.cancel();
    _grace = null;
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    // Away for the grace: set offline (maybe still on its way), or never, as the phone froze the app and the server may
    // have set it offline meanwhile; either way online is written again.
    if (hiddenAt != null && onlineWritten && DateTime.now().difference(hiddenAt) >= config.offlineGrace) {
      stopBeats();
      onlineWritten = false;
    }
    unawaited(goOnline());
  }

  void _hide() {
    onScreen = false;
    _hiddenAt = DateTime.now();
    _grace?.cancel();
    _grace = null;
    // At once, before the phone may freeze the app.
    if (config.offlineGrace == Duration.zero) return _leftScreen();
    _grace = Timer(config.offlineGrace, _leftScreen);
  }

  void _leftScreen() {
    _grace = null;
    // Hidden already, or the backend takes a lost connection as gone.
    if (uid.isEmpty || !shown || !connected) return;
    unawaited(writeOffline(uid));
  }

  void _switched() {
    if (shown == _lastShown) return;
    _lastShown = shown;
    if (uid.isEmpty) return;
    unawaited(shown ? goOnline() : writeHidden(uid));
  }
}
