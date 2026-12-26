# Inbox

Channels hold posts as a graph. A walker counts the unseen posts of each channel for its badge.
Opening a channel starts an effect that walks it and marks its posts seen. `watch_unseen` subscribes
to a channel's unseen count with no UI. Receive delivers a post to the next channel from a handler.

`Post.seen` and `Inbox.arrivals` are properties that read and invalidate a `Source`, so writing one
through any reference notifies what read it. Delivering guards and invalidates the channel's `Source`
for its posts. A query may only read: a write inside one, `deliver` and `mark_seen` included, is
refused before the model changes.

Each walk that writes runs in `update`, stdjac's guarded update boundary, which notifies once, after
it. These boundaries nest: `receive_next` puts the arrival count and `deliver` in one, and a caller can
put several deliveries in its own.

`model.jac` holds the nodes, edges and walkers and has no Rune in it, so `neojac test` runs its tests
without building Rune. `main.jac` is the window. Its build steps are in the
[library README](../../libraries/rune_api/README.md#build), and
[Graphs and walks](../../libraries/rune_api/README.md#graphs-and-walks) says what an effect's walk can
and cannot do.
