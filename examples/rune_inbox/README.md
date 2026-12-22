# Inbox

Channels hold posts as a graph. A walker counts the unseen posts of each channel for its badge.
Opening a channel starts an effect that walks it, marks its posts seen and writes a cell, so the
badges redraw. Receive delivers a post to the next channel from a handler, which redraws on its own.

`model.jac` holds the nodes, edges and walkers and has no Rune in it, so `neojac test` runs its tests
without building Rune. `main.jac` is the window. Its build steps are in the
[library README](../../libraries/rune_api/README.md#build), and
[Graphs and walks](../../libraries/rune_api/README.md#graphs-and-walks) says what an effect's walk can
and cannot do.
