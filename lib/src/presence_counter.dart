import 'package:flutter/widgets.dart';

import 'presences.dart';

/// Builds with how many have the app open (auto): follows the count while it is in the tree, and rebuilds only itself
/// when it changes. [count] is null while there is none; what to show then is the app's.
class PresenceCounter extends StatelessWidget {
  /// See each field.
  const PresenceCounter({super.key, required this.builder, this.child});

  /// What it builds; [child] is passed through, built once.
  final Widget Function(BuildContext context, int? count, Widget? child) builder;

  /// A part that doesn't depend on the count.
  final Widget? child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: Presences.i.count, builder: builder, child: child);
}
