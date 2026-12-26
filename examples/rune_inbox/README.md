# Inbox

Channels hold posts as a graph. A walker counts the unseen posts of each channel for its badge.
Opening a channel starts an effect that walks it and marks its posts seen. The model reads and
invalidates a `Source` where posts are listed, delivered and marked, and batches each walk, so the
badges redraw without a revision cell. `watch_unseen` subscribes to a channel's unseen count with no
UI. Receive delivers a post to the next channel from a handler.

`model.jac` holds the nodes, edges and walkers and has no Rune in it, so `neojac test` runs its tests
without building Rune. `main.jac` is the window. Its build steps are in the
[library README](../../libraries/rune_api/README.md#build), and
[Graphs and walks](../../libraries/rune_api/README.md#graphs-and-walks) says what an effect's walk can
and cannot do.
