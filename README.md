# presence_kit

Who is online, as on Messenger, for any app and any backend. No external package.

- Online while the app is open; offline after `offlineGrace` once it leaves the screen.
- `PresenceTrack.state` (default): one `state` for the account, shared by its devices: the last device to write wins.
  `PresenceTrack.devices`: one connection for each device (`PresenceRemote.deviceId()`, kept on the phone), so the
  account is online while any one of them is open.
- Hidden (offline, no last active) while Active Status is off or the account may not use the app.
- One shared listener for each person on screen; closed `unwatchGrace` after the last screen leaves.
- `PresenceMode.server`: the backend writes a lost phone offline (devices track: removes its connection) itself.
  `PresenceMode.heartbeat`: an online device keeps its time fresh, and one older than `staleAfter` is gone.

```dart
Presences.init(PresenceConfig(remote: myRemote, activeStatus: ..., mayUse: ..., phoneOnline: ...));
Presences.i.start(uid);          // signed in
await Presences.i.stop();        // logout, before the sign-out
await Presences.i.remove();      // Delete Account, before the account goes

PresenceBuilder(uid: uid, builder: (context, presence, child) => ...);   // auto
final p = Presences.i.watch(uid); /* ... */ Presences.i.unwatch(uid);      // manual
```

The flow: docs/anom/architectures/{flowcharts,algorithms,diagrams,schemas}/presences.

## Online count

How many people have the app open right now, for a "People online" line. The package **reads and shares** the
number; **counting is the server's job**, because only the server sees everyone. So it works with any backend that
can run something on a timer.

### What each side does

| Who | Does |
|---|---|
| Your server | Every few minutes, counts the presence nodes that are online and writes the number somewhere your app can read. |
| `PresenceRemote.readCount()` / `watchCount()` | Your delegate reads that number once, or listens to it live. Return `null` when there is none. |
| `presence_kit` | Follows it once for the whole app and shares it with every listener: reads again each `countRefresh` (the default), or, with `countLive`, listens to every change. Skips while the phone is offline, never runs two reads at once, and stops when no one listens. |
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

// 2. How often to read it again while someone listens; or countLive: true to follow every change (watchCount).
Presences.init(PresenceConfig(remote: MyRemote(), countRefresh: const Duration(minutes: 1), countLive: false, /* ... */));

// 3a. Auto: a widget that follows the count while it is on screen.
PresenceCounter(builder: (context, count, child) => Text(count == null ? '' : '$count online'));

// 3b. Manual: listen yourself, and stop when done.
final count = Presences.i.count;          // ValueListenable<int?>
count.addListener(onCount);
count.removeListener(onCount);
```

### Cost

The package's reads are one small read per `countRefresh` while someone listens; with `countLive`, one listener that hears each new count (once per server count). The server's count reads every
online node each run, so choose its timer by your size; the more often it counts, the more it costs.

In this repo, the server side is `firebase/functions/src/presence/count_online.ts` (`countOnline`, every 5 minutes,
writing `v2/stats/online/count`); see `docs/anom/architectures/*/online_count`.
