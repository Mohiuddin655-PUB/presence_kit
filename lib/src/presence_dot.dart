import 'package:flutter/widgets.dart';

/// A dot on [child]'s edge (an avatar) with a see-through ring: [child] is cut around the dot, so whatever is behind
/// [child] (a row's colour, a picture) shows as the ring, whatever the theme. Shows and hides with [duration], at once
/// when the phone's animations are off.
///
/// ```dart
/// PresenceDot(show: presence?.online ?? false, child: Avatar(...));
/// ```
class PresenceDot extends StatelessWidget {
  /// See each field.
  const PresenceDot({
    super.key,
    required this.child,
    this.show = true,
    this.color = const Color(0xFF34C759),
    this.size = const Size.square(12),
    this.gap = 2,
    this.shape = const CircleBorder(),
    this.childShape = const CircleBorder(),
    this.position = AlignmentDirectional.bottomEnd,
    this.inset = 0,
    this.offset = Offset.zero,
    this.border,
    this.dot,
    this.semanticsLabel,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeOutBack,
    this.clipBehavior = Clip.antiAlias,
  });

  /// What the dot sits on: an avatar.
  final Widget child;

  /// Whether the dot (and its cut) shows.
  final bool show;

  /// The dot's fill; unused when [dot] is given.
  final Color color;

  /// The dot's size, without [gap].
  final Size size;

  /// The see-through ring's width around the dot; 0 for none.
  final double gap;

  /// The dot's shape; the cut follows it, [gap] larger.
  final OutlinedBorder shape;

  /// [child]'s own outline, along which [position] is taken (a circle for an avatar; a [RoundedRectangleBorder] for a
  /// square one).
  final ShapeBorder childShape;

  /// Where on [childShape]'s edge the dot's middle sits: the point the line from the middle towards this alignment meets
  /// the edge (`Alignment(cos(a), sin(a))` for an angle `a`). Follows the reading direction.
  final AlignmentGeometry position;

  /// How far the dot's middle moves in from the edge, towards [child]'s middle; negative moves it out.
  final double inset;

  /// A last nudge to the dot, after [position] and [inset]; its x follows the reading direction.
  final Offset offset;

  /// A line drawn around the dot inside [gap] (none by default).
  final BorderSide? border;

  /// Drawn in place of the plain dot, in its [size] (a picture, an icon).
  final Widget? dot;

  /// What a screen reader says for the dot while it shows.
  final String? semanticsLabel;

  /// How long showing and hiding takes; zero for at once.
  final Duration duration;

  /// The show and hide curve.
  final Curve curve;

  /// How smooth the cut's edge is.
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: show ? 1 : 0),
      duration: still ? Duration.zero : duration,
      curve: curve,
      child: child,
      builder: (context, t, child) {
        if (t <= 0) return child!;
        final place = _Place(this, direction, t);
        return Semantics(
          label: show ? semanticsLabel : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ClipPath(clipper: _Cut(place), clipBehavior: clipBehavior, child: child),
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _DotLayout(place),
                  child:
                      dot ??
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: color,
                          shape: border == null ? shape : shape.copyWith(side: border),
                        ),
                      ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Where the dot goes in a [child] of a given size, [t] of the way shown.
class _Place {
  const _Place(this.dot, this.direction, this.t);

  final PresenceDot dot;
  final TextDirection direction;
  final double t;

  /// The dot's box in a child of [size].
  Rect rect(Size size) {
    final box = Offset.zero & size;
    final outline = dot.childShape.getOuterPath(box, textDirection: direction);
    final middle = box.center;
    final toward = dot.position.resolve(direction).alongSize(size) - middle;
    final along = toward.distance == 0 ? const Offset(0, 1) : toward / toward.distance;
    final reach = _edge(outline, middle, along, size.longestSide);
    final nudge = Offset(direction == TextDirection.rtl ? -dot.offset.dx : dot.offset.dx, dot.offset.dy);
    final centre = middle + along * (reach - dot.inset) + nudge;
    return Rect.fromCenter(center: centre, width: dot.size.width * t, height: dot.size.height * t);
  }

  /// How far from [middle] along [along] the [outline]'s edge is, found by halving.
  static double _edge(Path outline, Offset middle, Offset along, double most) {
    var inside = 0.0;
    var outside = most;
    for (var i = 0; i < 20; i++) {
      final mid = (inside + outside) / 2;
      if (outline.contains(middle + along * mid)) {
        inside = mid;
      } else {
        outside = mid;
      }
    }
    return inside;
  }

  bool same(_Place other) =>
      t == other.t &&
      direction == other.direction &&
      dot.size == other.dot.size &&
      dot.gap == other.dot.gap &&
      dot.shape == other.dot.shape &&
      dot.childShape == other.dot.childShape &&
      dot.position == other.dot.position &&
      dot.inset == other.dot.inset &&
      dot.offset == other.dot.offset;
}

/// [child] without the dot and its gap.
class _Cut extends CustomClipper<Path> {
  const _Cut(this.place);

  final _Place place;

  @override
  Path getClip(Size size) {
    final hole = place.rect(size).inflate(place.dot.gap * place.t);
    return Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), place.dot.shape.getOuterPath(hole, textDirection: place.direction));
  }

  @override
  bool shouldReclip(_Cut old) => !place.same(old.place);
}

/// The dot at its place, which may reach past [child]'s box.
class _DotLayout extends SingleChildLayoutDelegate {
  const _DotLayout(this.place);

  final _Place place;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.tight(place.dot.size * place.t);

  @override
  Offset getPositionForChild(Size size, Size childSize) => place.rect(size).topLeft;

  @override
  bool shouldRelayout(_DotLayout old) => !place.same(old.place);
}
