/// Where a failure happened, as told to PresenceConfig.onError.
abstract final class PresenceErrors {
  /// Go online's write.
  static const online = 'presence online';

  /// Go offline's write.
  static const offline = 'presence offline';

  /// Write hidden's write.
  static const hidden = 'presence hidden';

  /// A beat.
  static const beat = 'presence beat';

  /// heartbeat mode: the stale connections' removal.
  static const stale = 'presence stale';

  /// A listener that failed without a refusal.
  static const watch = 'presence watch';

  /// The backend's connection state.
  static const connection = 'presence connection';
}
