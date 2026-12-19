---
description: Find shared Jac projects, fork a version with attribution, offer changes and browse published apps.
keywords: neojac explore, neojac clone, lineage, share, projects, neojac apps, download, saved, fork, Git
---
# Sharing and discovery

A project on neojac.dev is source with Git history. A release on neojac.app is something people
can play, open or download. You can [publish](publish.md) without sharing your source.

## Save a repository

Run `neojac login`, then open a project with a committed `jac.toml` at the Git root.
In Desktop, choose **Repo → Project → Save to Neojac**. To work in the terminal, use
the repository commands from that folder.

```sh
neojac repo connect neojac --as arena
neojac repo
neojac repo push
neojac repo pull
neojac repo list
neojac repo clone arena ../arena-copy --branch main
```

**Developer account** in Desktop also lists your repositories and lets you clone a
branch to a new folder. Each Neojac branch stores a complete Git history up to 64 MiB.
Only committed changes sync. Pull fast-forwards your local branch. If the histories
diverge, review and merge the fetched `neojac/<branch>` before pushing again.

To keep the repository on GitHub, connect your GitHub remote in Repo, check the destination
and run `neojac repo connect github`. The branch is pushed to that remote with your own Git
access. Its visibility follows GitHub's settings. Neojac records the project ID, remote
and synced revision. To move an already connected project, sync its single stored branch
first, then use `--move` with the new provider. Moving to GitHub replaces the stored
Neojac branch. Moving away from GitHub leaves your GitHub repository in place.

A separate **Share** action posts a version with its Git history. A shared version
remains tied to its original commit when you push new work or change storage providers.

## Explore a shared version

Open a public project and scroll to **Explore code**. You can read it without signing in.
From a published app, **Make your own** opens the linked project version when the creator
has shared one.

- Choose **Layers** to open a layer or module. Select a wire to see what connects the modules.
- Choose **Spaces** to trace an app to the spaces it uses, then pick a module to read its code.
- Choose a version beside **Explore code** to inspect a different release of the project.
- Use **Files** to browse the tree. Press `/` to search for a file, module or declared symbol.
  Move through results with the arrow keys and press Enter to open one.
  The menu above the code switches between a module's declaration and implementation.
- Drag the diagram to pan. **Expand** gives the reader the whole window. Press Escape to
  close an open panel or leave the expanded view.
- **Compare** lists file changes since the previous shared version and highlights affected
  parts of the current diagram. Select a changed file to read its current contents.

Use **Code only** to read long lines, then **Show diagram** to return to the split view.
Select a line number or focus the code and use the up and down arrows to select a line.
Choose **Copy link** to share that place in that version.
**Open in Neojac** opens a local copy at the selected line after you choose a folder.

When you share a version, Neojac builds its diagrams locally from the committed project.
The public reader uses those diagrams and reads the committed files. It does not need a
running workspace or a session recording. Review the files and Git history before sharing.
Versions shared without diagrams still have **Files**. Share a new version with an
`archwire.jac` to include its architecture.

## Start with a project

Choose **Open in Neojac** on a project page to review that version and choose a local
folder. If your browser has no registered Neojac handler, open **Clone options, history
and license** and choose **Copy project ID**. Paste it in **Explore projects** in Desktop.

You can browse public projects and clone one without signing in. Substitute a creator and
listing name from the search results.

```sh
neojac explore "multiplayer"
neojac explore --creator river --order forks
neojac projects info river/arena
neojac projects source river/arena@3
neojac projects source river/arena@3 jac.toml
neojac clone river/arena@3 my-game
cd my-game
neojac projects lineage
```

A reference is a listing ID or an exact `creator/name`. Add `@3` for version 3 or leave the
version off for the latest. For a link-only listing, use the ID. Project and app names are
separate. A creator can use the same name for a project and an app.

Clone checks the commit against the selected version and keeps the versioned Git URL as
`origin`. Desktop keeps this source URL when you connect GitHub, naming the new remote
`github` and pushing your branch there. Neojac also records the source version in the
local repository so that a private clone retains attribution.
Review downloaded code before building or running it.

## Share your work

In Desktop, open **Repo → Share project**. The next share updates the same listing.
Use a different listing slug only to start a separate project. Set your public name in
the developer dashboard. **Manage** lets you list a release publicly or make it unlisted
without creating a version. Unlisted releases remain available to anyone with the link.

[Sign in](publish.md#signing-in), review your Git history for private data, and choose a license
that permits your use. Only committed work on the current branch is shared. The platform
records the original version and verifies that its commit is in your history.

```sh
neojac git status
neojac share --as my-game --license MIT
neojac share --as my-game --license MIT --agree
neojac projects
```

The first share command stops with the terms link. Use `--agree` after reviewing it.
Use the same name to share a new version. Use `--offer` on a public fork to tell the original
creator about it. Incoming offers appear in `neojac projects`.

Use `--private` to keep the project in your account or `--unlisted` to let anyone with the ID
access it. Download the latest Git bundle you own with
`neojac projects download me/my-game --output my-game.bundle`. To take a project out of
circulation, use `neojac projects withdraw me/my-game --yes`. Withdrawal affects the whole
listing. Anyone who already cloned it keeps their copy.

## Find an app

```sh
neojac apps
neojac apps search "puzzle" --access free --format game
neojac apps info river/arena
neojac apps open river/arena
neojac apps download river/arena@3 --format desktop --platform linux-x86_64
```

App details include available versions, downloads and the address of any published API schema.
If several files match, specify `--file` with a name from the listing. Downloads check
the file size and SHA-256 before creating the destination. Use `--output` to choose another
filename. Downloading a file leaves it for you to inspect and install.

Use `neojac apps save river/arena`, `neojac apps saved` and `neojac apps unsave river/arena`
to manage bookmarks for this CLI profile and platform. The saved list shows the details at
the time you saved the app. Browser bookmarks stay in that browser.

Use `neojac apps mine` for your own releases and `neojac apps withdraw me/my-game --yes`
to withdraw one. To send a problem to the platform operator, use
`neojac apps report river/arena "Describe the issue"` or `neojac projects report` with the
same arguments.
