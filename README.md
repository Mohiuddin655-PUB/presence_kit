# presence_kit

Who is online, as on Messenger, for any app and any backend. No external package.

- Online while the app is open; offline as soon as it leaves the screen (`offlineGrace`, zero by default, as Android may freeze an app within seconds and its connection still looks open to the server).
- `PresenceTrack.state` (default): one `state` for the account, shared by its devices: the last device to write wins.
  `PresenceTrack.devices`: one connection for each device (`PresenceRemote.deviceId()`, kept on the phone), so the
  account is online while any one of them is open.
- Hidden (offline, no last active) while Active Status is off or the account may not use the app.
- One shared listener for each person on screen; closed `unwatchGrace` after the last screen leaves. A refused or failed one is listened to again after `rewatchAfter` (then twice as long, up to 16 times it), and at once when the net comes back, so a screen never stays on an old value.
- `PresenceMode.server`: the backend writes a lost phone offline (devices track: removes its connection) itself.
  `PresenceMode.heartbeat`: an online device keeps its time fresh, and one older than `staleAfter` is gone.
  With `beatWhileOnline` in server mode, someone online whose last active time is older than `staleAfter` shows
  offline too (a frozen app whose disconnect write never ran); the time is read only when they go online or offline, and
  again when it would go stale.

```dart
Presences.init(PresenceConfig(remote: myRemote, activeStatus: ..., mayUse: ..., phoneOnline: ...));
Presences.i.start(uid);          // signed in
await Presences.i.stop();        // logout, before the sign-out
await Presences.i.remove();      // Delete Account, before the account goes

PresenceBuilder(uid: uid, builder: (context, presence, child) => ...);   // auto
final p = Presences.i.watch(uid); /* ... */ Presences.i.unwatch(uid);      // manual
```


## Online dot

`PresenceDot` puts a dot on an avatar's edge and cuts the avatar around it, so the ring is see-through: whatever is
behind the avatar shows, in any theme. Every part can be set: colour, size, gap (the ring), the dot's and the avatar's
shapes, where on the edge (an alignment, following the reading direction), inset, offset, a border, your own widget
for the dot, the screen reader's label, and the show and hide animation (instant with the phone's animations off).

```dart
PresenceBuilder(
  uid: uid,
  child: Avatar(uid),
  builder: (context, presence, avatar) => PresenceDot(show: presence?.online ?? false, size: const Size.square(12), gap: 2, child: avatar!),
);
```

## Chat list badge

`PresenceBadge` is the whole badge a chat list puts on an avatar: a dot while they are online, an orange dot just
after they leave, then how long ago ("5m", "3h") in a pill for 12 hours, then nothing. The dot sits on the avatar's
edge; the pill's end and bottom sit where the dot's are, its extra width going inwards; the avatar is cut around
either, so the row shows through as the ring. It keeps itself current (a `PresenceClock` that stops once the pill
hides). The times, the pill's words (localise them with `label`), the screen reader's label, the colours, the dot's
size and ring, the place on the edge, the pill's text style, padding, corners and ring, a nudge to its words, the
animation and the clock can all be set.

```dart
PresenceBuilder(
  uid: uid,
  child: Avatar(uid),
  builder: (context, presence, avatar) => PresenceBadge(
    online: presence?.online ?? false,
    lastActive: presence?.lastActive,
    label: (away) => away.inHours < 1 ? l10n.minutes(away.inMinutes) : l10n.hours(away.inHours),
    child: avatar!,
  ),
);
```

## Last active, kept current

`PresenceClock` builds "Active 5m ago" again only at the moment it would read differently, not on a fixed tick: at the
next whole minute for the first hour, the next whole hour for the first day, the next whole day for the first week,
then never. Nothing runs while the person is online, or once `until` has gone (a badge that hides after 12 hours), and
it builds again on coming back to the app. The steps, the limit, your own rule (`nextChange`), the refresh on resume
and the clock itself can all be set.

```dart
PresenceBuilder(
  uid: uid,
  builder: (context, presence, _) => PresenceClock(
    since: presence == null || presence.online ? null : presence.lastActive,
    until: const Duration(hours: 12),
    builder: (context, now) => Text(ago(now.difference(presence!.lastActive!))),
  ),
);
```

## Online count

How many people have the app open right now, for a "People online" line. The package **reads and shares** the
number; **counting is the server's job**, because only the server sees everyone. So it works with any backend that
can run something on a timer.

### What each side does

| Who | Does |
|---|---|
| Your server | Every few minutes, counts the presence nodes that are online and writes the number somewhere your app can read. |
| `PresenceRemote.readCount()` / `watchCount()` | Your delegate reads that number once, or listens to it live. Return `null` when there is none. |
| `presence_kit` | Follows it once for the whole app and shares it with every listener: listens to every change with `countLive` (the default), or, with it off, reads again each `countRefresh`. Skips while the phone is offline, never runs two reads at once, and stops when no one listens. |
| Your UI | Decides what to show: the number, a fallback, or nothing. |

### Counting on the server (what "online" means)

Count a node when it is not `hidden`, and:
- state track: its `state` is `online` (a lost phone's disconnect write sets it offline);
- devices track: it has the version mark (`v`) and at least one open connection, or no version mark and its `state`
  is `online`. Don't count a node with `v` and no connection: a crash left its `state` as online. Setting its `state`
  to offline in a transaction (only while it still has no connection) keeps the next count's query small.

In heartbeat mode, a node (devices track: a connection) counts only while its beat is newer than `staleAfter`.

### Using it

```dart
// 1. The delegate reads the number your server wrote.
class MyRemote implements PresenceRemote {
  @override
  Future<int?> readCount() async => /* e.g. read stats/online/count once */;
  @override
  Stream<int?> watchCount() => /* the same, listened (only with countLive) */;
  // ...
}

// 2. Live by default (watchCount); or countLive: false to read it again each countRefresh while someone listens.
Presences.init(PresenceConfig(remote: MyRemote(), countLive: false, countRefresh: const Duration(minutes: 1), /* ... */));

// 3a. Auto: a widget that follows the count while it is on screen.
PresenceCounter(builder: (context, count, child) => Text(count == null ? '' : '$count online'));

// 3b. Manual: listen yourself, and stop when done.
final count = Presences.i.count;          // ValueListenable<int?>
count.addListener(onCount);
count.removeListener(onCount);
```

### Cost

The package's reads are, by default (`countLive`), one listener that hears each new count (once per server count); with it off, one small read per `countRefresh` while someone listens. The server's count reads every
online node each run, so choose its timer by your size; the more often it counts, the more it costs.

In this repo, the server side is `firebase/functions/src/presence/count_online.ts` (`countOnline`, every 5 minutes,
writing `v2/stats/online/count`).
