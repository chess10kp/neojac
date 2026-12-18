---
description: Find shared Jac projects, remix a version with attribution, offer changes and browse published apps.
keywords: neojac explore, clone, lineage, share, projects, apps, download, saved, remix, Git
---
# Sharing and discovery

A project on neojac.dev is source with Git history. A release on neojac.app is something people
can play, open or download. You can [publish](publish.md) without sharing your source.

## Start with a project

You can browse public projects and clone one without signing in. Substitute a creator and
listing name from the search results.

```sh
neojac explore "multiplayer"
neojac explore --creator river --order remixes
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
`origin`. That remote identifies the source of a remix. Keep it when you make your own commits.
Review downloaded code before building or running it.

## Share your work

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
Use the same name to share a new version. Use `--offer` on a public remix to tell the original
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
