/// Who is online, as on Messenger, for any app and any backend: [Presences] (the own presence and others' while on
/// screen), [PresenceBuilder] (auto), [PresenceDot] (a dot on an avatar with a see-through ring), [PresenceClock] ("Active 5m ago" kept current), [PresenceBadge] (a chat list's dot, then "5m" pill), [PresenceConfig] (the mode and every time), and the backend behind
/// [PresenceRemote]. See README.md.
library;

export 'error_codes/presence_errors.dart';
export 'src/memory_presence_remote.dart';
export 'src/presence_badge.dart';
export 'src/presence_builder.dart';
export 'src/presence_clock.dart';
export 'src/presence_config.dart';
export 'src/presence_count.dart';
export 'src/presence_counter.dart';
export 'src/presence_dot.dart';
export 'src/presence_remote.dart';
export 'src/presences.dart';
export 'src/user_presence.dart';
