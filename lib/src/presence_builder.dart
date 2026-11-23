import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'presences.dart';
import 'user_presence.dart';

/// Builds with [uid]'s presence (auto): watches them while it is in the tree, and rebuilds only itself when it
/// changes. [presence] is null while there is nothing to show.
class PresenceBuilder extends StatefulWidget {
  /// See each field.
  const PresenceBuilder({super.key, required this.uid, required this.builder, this.child});

  /// Whose presence.
  final String uid;

  /// What it builds; [child] is passed through, built once.
  final Widget Function(BuildContext context, UserPresence? presence, Widget? child) builder;

  /// A part that doesn't depend on the presence.
  final Widget? child;

  @override
  State<PresenceBuilder> createState() => _PresenceBuilderState();
}

class _PresenceBuilderState extends State<PresenceBuilder> {
  late ValueListenable<UserPresence?> _presence = Presences.i.watch(widget.uid);

  @override
  void didUpdateWidget(PresenceBuilder old) {
    super.didUpdateWidget(old);
    if (old.uid == widget.uid) return;
    Presences.i.unwatch(old.uid);
    _presence = Presences.i.watch(widget.uid);
  }

  @override
  void dispose() {
    Presences.i.unwatch(widget.uid);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder(valueListenable: _presence, builder: widget.builder, child: widget.child);
}
