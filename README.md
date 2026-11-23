# presence_kit

Who is online, as on Messenger, for any app and any backend. No external package.

- Online while any one of the account's devices has the app open; offline after `offlineGrace` once it leaves the screen.
- Hidden (offline, no last active) while Active Status is off or the account may not use the app.
- One shared listener for each person on screen; closed `unwatchGrace` after the last screen leaves.
- `PresenceMode.server`: the backend removes a lost phone's connection itself. `PresenceMode.heartbeat`: each
  connection keeps its time fresh, and one older than `staleAfter` is gone.

```dart
Presences.init(PresenceConfig(remote: myRemote, activeStatus: ..., mayUse: ..., phoneOnline: ...));
Presences.i.start(uid);          // signed in
await Presences.i.stop();        // logout, before the sign-out
await Presences.i.remove();      // Delete Account, before the account goes

PresenceBuilder(uid: uid, builder: (context, presence, child) => ...);   // auto
final p = Presences.i.watch(uid); /* ... */ Presences.i.unwatch(uid);      // manual
```

The flow: docs/anom/architectures/{flowcharts,algorithms,diagrams,schemas}/presences.
