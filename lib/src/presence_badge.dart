import 'package:flutter/widgets.dart';

import 'presence_clock.dart';
import 'presence_dot.dart';

/// An avatar's presence badge, as a chat list shows it: a dot while they are online, a dot in [awayColor] for [justLeft]
/// after they leave, then how long ago ("5m", "3h") in a pill until [badgeFor] has gone, then nothing. The dot sits on
/// [child]'s edge; the pill's end and bottom sit where the dot's are, its extra width going inwards. [child] is cut
/// around either, so whatever is behind it shows as the ring. It keeps itself current with a [PresenceClock] that stops
/// once the pill hides.
///
/// ```dart
/// PresenceBuilder(
///   uid: uid,
///   child: Avatar(uid),
///   builder: (context, presence, avatar) =>
///       PresenceBadge(online: presence?.online ?? false, lastActive: presence?.lastActive, child: avatar!),
/// );
/// ```
class PresenceBadge extends StatelessWidget {
  /// See each field.
  const PresenceBadge({
    super.key,
    required this.child,
    required this.online,
    this.lastActive,
    this.justLeft = const Duration(minutes: 1),
    this.badgeFor = const Duration(hours: 12),
    this.label = defaultLabel,
    this.semanticsLabel,
    this.onlineColor = const Color(0xFF00FF2F),
    this.awayColor = const Color(0xFFFF9500),
    this.dotSize = const Size.square(11),
    this.dotGap = 2,
    this.childShape = const CircleBorder(),
    this.position = AlignmentDirectional.bottomEnd,
    this.textStyle = const TextStyle(color: Color(0xFF0F2500), fontSize: 11.6, fontWeight: FontWeight.w700, height: 1),
    this.pillPadding = const EdgeInsets.fromLTRB(2.6, 1.2, 2.6, 1.4),
    this.pillRadius = 4.5,
    this.pillGap = 1,
    this.textOffset = Offset.zero,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeOutBack,
    this.now,
  });

  /// What the badge sits on: an avatar.
  final Widget child;

  /// Whether they are online now.
  final bool online;

  /// When they left; null shows nothing while they are offline.
  final DateTime? lastActive;

  /// How long after they leave the dot stays, in [awayColor].
  final Duration justLeft;

  /// How long after they leave the pill shows.
  final Duration badgeFor;

  /// The pill's words for how long they have been away ([defaultLabel]: "5m", then "3h"); localise it here.
  final String Function(Duration away) label;

  /// What a screen reader says for the badge as of a time ("Active 5m ago"); null says nothing.
  final String? Function(DateTime now)? semanticsLabel;

  /// The dot while they are online.
  final Color onlineColor;

  /// The dot just after they leave, and the pill.
  final Color awayColor;

  /// The dot's size, without [dotGap].
  final Size dotSize;

  /// The see-through ring's width around the dot.
  final double dotGap;

  /// [child]'s outline, along which [position] is taken.
  final ShapeBorder childShape;

  /// Where on [childShape]'s edge the dot's middle sits (the pill follows it); follows the reading direction.
  final AlignmentGeometry position;

  /// The pill's words.
  final TextStyle textStyle;

  /// Around the pill's words.
  final EdgeInsets pillPadding;

  /// The pill's corners.
  final double pillRadius;

  /// The see-through ring's width around the pill.
  final double pillGap;

  /// A nudge to the pill's words (a script whose fallback font sits them off the middle).
  final Offset textOffset;

  /// How long the dot and the pill take to show and hide; at once with the phone's animations off.
  final Duration duration;

  /// The show and hide curve.
  final Curve curve;

  /// The time now; for tests or a server-adjusted clock.
  final DateTime Function()? now;

  /// "5m" for under an hour, else "3h".
  static String defaultLabel(Duration away) => away.inHours < 1 ? '${away.inMinutes}m' : '${away.inHours}h';

  @override
  Widget build(BuildContext context) => PresenceClock(since: online ? null : lastActive, until: badgeFor, now: now ?? DateTime.now, builder: _badge);

  Widget _badge(BuildContext context, DateTime now) {
    final last = lastActive;
    final away = online || last == null ? null : now.difference(last);
    final dot = online || (away != null && away < justLeft);
    final pill = !dot && away != null && away < badgeFor;
    final said = semanticsLabel?.call(now);
    final withDot = PresenceDot(
      show: dot,
      color: online ? onlineColor : awayColor,
      size: dotSize,
      gap: dotGap,
      childShape: childShape,
      position: position,
      semanticsLabel: said,
      duration: duration,
      curve: curve,
      child: child,
    );
    if (!pill) return withDot;
    final text = label(away);
    // The line's height holds for whichever font draws it, its box centred.
    final strut = StrutStyle.fromTextStyle(textStyle, forceStrutHeight: true);
    const behavior = TextHeightBehavior(leadingDistribution: TextLeadingDistribution.even);
    // The cut must know the pill's size before it is drawn, and its width follows its words.
    final words = TextPainter(
      text: TextSpan(text: text, style: textStyle),
      strutStyle: strut,
      textHeightBehavior: behavior,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final size = pillPadding.inflateSize(words.size);
    words.dispose();
    return PresenceDot(
      size: size,
      gap: pillGap,
      color: awayColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(pillRadius + pillGap)),
      childShape: childShape,
      position: position,
      // From the dot's middle to the pill's, so their end and bottom meet.
      offset: Offset((dotSize.width - size.width) / 2, (dotSize.height - size.height) / 2),
      semanticsLabel: said,
      duration: duration,
      curve: curve,
      dot: ExcludeSemantics(
        // Held at the measured size, so it is drawn at full size once shown and only scaled while it pops in.
        child: FittedBox(
          child: Container(
            width: size.width,
            height: size.height,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: awayColor, borderRadius: BorderRadius.circular(pillRadius)),
            child: Transform.translate(
              offset: textOffset,
              child: Padding(
                padding: pillPadding.copyWith(left: 0, right: 0),
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: textStyle,
                  strutStyle: strut,
                  textHeightBehavior: behavior,
                ),
              ),
            ),
          ),
        ),
      ),
      child: withDot,
    );
  }
}
