import 'dart:async';

import 'package:flutter/widgets.dart';

/// One step of a [PresenceClock]: while the time since they left is under [upTo], what it shows changes every [every]
/// ("5m" turns "6m" each whole minute).
@immutable
class PresenceClockStep {
  /// A step that lasts while the time away is under [upTo] and changes every [every].
  const PresenceClockStep({required this.upTo, required this.every});

  /// The time away this step lasts until.
  final Duration upTo;

  /// How often what is shown changes during this step.
  final Duration every;
}

/// Builds "Active 5m ago" (or any label of the time since someone left) again only at the moment it would read
/// differently, not on a fixed tick: by default at the next whole minute for the first hour, the next whole hour for
/// the first day, the next whole day for the first week, then never. Nothing runs while [since] is null (online or
/// unknown) or once [until] has gone; coming back to the app builds it again, as a timer can be held back meanwhile.
///
/// ```dart
/// PresenceClock(
///   since: presence.online ? null : presence.lastActive,
///   until: const Duration(hours: 12),
///   builder: (context, now) => Text(ago(now.difference(presence.lastActive!))),
/// );
/// ```
class PresenceClock extends StatefulWidget {
  /// A clock for someone who left at [since]; see the class.
  const PresenceClock({
    super.key,
    required this.since,
    required this.builder,
    this.steps = defaultSteps,
    this.until,
    this.nextChange,
    this.refreshOnResume = true,
    this.now = DateTime.now,
  });

  /// When they left; null: online or unknown, so nothing changes.
  final DateTime? since;

  /// Builds what is shown as of [now].
  final Widget Function(BuildContext context, DateTime now) builder;

  /// How often what is shown changes, step by step from the shortest [PresenceClockStep.upTo]; past the last, never.
  final List<PresenceClockStep> steps;

  /// How long after they left what is shown can still change (a badge that hides after it); null: as [steps] say.
  final Duration? until;

  /// Your own rule in place of [steps]: how long from [away] until what is shown next changes, or null for never.
  final Duration? Function(Duration away)? nextChange;

  /// Builds again on coming back to the app.
  final bool refreshOnResume;

  /// The time now; for tests or a server-adjusted clock.
  final DateTime Function() now;

  /// A minute while under an hour, an hour while under a day, a day while under a week.
  static const defaultSteps = [
    PresenceClockStep(upTo: Duration(hours: 1), every: Duration(minutes: 1)),
    PresenceClockStep(upTo: Duration(days: 1), every: Duration(hours: 1)),
    PresenceClockStep(upTo: Duration(days: 7), every: Duration(days: 1)),
  ];

  /// How long from [away] until the next whole [PresenceClockStep.every] of its step; null past the last step or
  /// [until].
  static Duration? changesIn(Duration away, {List<PresenceClockStep> steps = defaultSteps, Duration? until}) {
    if (away.isNegative) away = Duration.zero;
    if (until != null && away >= until) return null;
    for (final step in steps) {
      if (away >= step.upTo) continue;
      final every = step.every.inMicroseconds;
      if (every <= 0) return null;
      return Duration(microseconds: (away.inMicroseconds ~/ every + 1) * every) - away;
    }
    return null;
  }

  @override
  State<PresenceClock> createState() => _PresenceClockState();
}

class _PresenceClockState extends State<PresenceClock> {
  Timer? _timer;
  late final _lifecycle = AppLifecycleListener(onResume: () => widget.refreshOnResume ? _tick() : null);

  void _tick() {
    if (mounted) setState(() {});
  }

  void _schedule(DateTime now) {
    _timer?.cancel();
    _timer = null;
    final since = widget.since;
    if (since == null) return;
    final away = now.difference(since);
    final custom = widget.nextChange;
    final until = widget.until;
    final wait = until != null && away >= until
        ? null
        : custom != null
        ? custom(away)
        : PresenceClock.changesIn(away, steps: widget.steps, until: until);
    if (wait != null) _timer = Timer(wait, _tick);
  }

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now();
    _schedule(now);
    return widget.builder(context, now);
  }
}
