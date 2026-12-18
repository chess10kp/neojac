---
description: neojac git, git's command line inside neojac - every project a git repository, the commands it has with git's own options, output and exit statuses, what it refuses, how it signs in to a server, the name git it gives the programs it starts, and where it differs from git.
keywords: git, neojac git, repository, version control, branch, merge, rebase, clone, push, pull, fetch, stash, worktree, submodule, bundle, hooks, libgit2, W2083, GIT_CEILING_DIRECTORIES, .gitignore, no git installed
---
# git

neojac carries git. `neojac git` is git's command line, answered by the libgit2 inside neojac: a
machine with neojac needs no git installed, and a project's history is kept the same way on every
machine that has neojac.

```sh
neojac git init                       # make this directory a repository
neojac git add -A
neojac git commit -m "First version"
neojac git log --oneline
neojac git push -u origin main
```

A repository `neojac git` makes is a git repository: git, an editor and a hosting service read it
as they read any other, and `neojac git` reads the ones they make.

## Every project is a repository

A project is kept in a git repository. neojac's own commands read it:

| Command | What it reads or keeps there |
|---|---|
| [`neojac arch --diff`](arch.md) | What the project changed since a revision |
| [`neojac code`](code.md) and [`neojac turns`](turns.md) | A checkpoint of the files after each turn of a session, under `refs/neojac/turns/`, and the files Undo puts back |
| [`neojac precommit`](lint.md) | The files staged for a commit, and the repository's hooks |
| [`neojac absorb`](packages.md) | Which files the repository tracks and which it ignores |
| [`neojac share` and `neojac clone`](community.md) | The current branch, its history and credit for the project it came from |

So a project starts as one:

```sh
neojac create shelf
```

- **[`neojac create`](projects.md#making-a-project-neojac-create) makes the repository** with the
  project, and the project's files are its first commit. Where git has no name and email for
  whoever runs it, it asks for them on a terminal and keeps them as
  `neojac git config --global` does.
- **`neojac absorb` makes the repository** when the directory it adopts is in none, and ignores
  `.jac/` there. It says so in what it wrote: `wrote jac.toml, archwire.jac, .gitignore, .git`.
- **A project in no repository is warned of it.** Every command that loads the project reports
  [W2083](../reference/diagnostics/w00-w20.md#w2083) at `jac.toml`, and goes on: the warning fails
  nothing. `neojac git init` at the project's root ends it. Fixture projects and the runtime
  that neojac carries are exempt.
- **`.jac/` is ignored.** It holds what neojac makes (build records, what of the store a build holds, a virtual environment), and
  none of it is the project's source. `.gitignore` says `.jac/`.

## The commands it has

Each takes git's own options, prints what git prints and ends with git's exit status, so a script
or an agent written for git runs on it. `neojac git <command> -h` is not among them: this page and
git's own documentation say what an option does.

| Work | Commands |
|---|---|
| A repository | `init`, `clone`, `config`, `version` |
| What changed | `status`, `diff`, `log`, `show`, `blame`, `describe`, `reflog` |
| The index and the work tree | `add`, `rm`, `mv`, `restore`, `reset`, `clean`, `stash` |
| Commits | `commit`, `cherry-pick`, `revert`, `tag` |
| Branches | `branch`, `switch`, `checkout`, `merge`, `rebase` |
| Other repositories | `remote`, `fetch`, `pull`, `push`, `ls-remote`, `submodule`, `bundle` |
| More than one work tree | `worktree` |
| For scripts | `rev-parse`, `rev-list`, `cat-file`, `hash-object`, `ls-files`, `ls-tree`, `for-each-ref`, `show-ref`, `update-ref`, `symbolic-ref`, `merge-base`, `commit-tree`, `write-tree`, `read-tree`, `check-ignore` |

Before the command come git's own leading options: `-C <directory>`, `-c <name>=<value>`,
`--git-dir`, `--work-tree`, `--no-pager`. `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`,
`GIT_CEILING_DIRECTORIES`, `GIT_EDITOR`, `GIT_AUTHOR_*` and `GIT_COMMITTER_*` mean what they mean
to git.

It reads git's configuration where git keeps it (the repository's `.git/config`, `~/.gitconfig`,
the system's), so `user.name`, `user.email`, `init.defaultBranch`, `pull.rebase`, `core.editor`,
`core.hooksPath` and the rest are set once, for both. A repository's hooks run as git runs them.

## What it refuses

A command or an option `neojac git` does not have is refused by name, with a non-zero status. It
never takes one to mean something else, and never does part of what was asked.

| Not there | What to do |
|---|---|
| `bisect`, `am`, `format-patch`, `apply`, `grep`, `gc`, `fsck`, `archive`, `notes`, `filter-branch`, `sparse-checkout`, `lfs` | Use git for these |
| `rebase -i`, and `add -p`, `stash -p`, `checkout -p`, `reset -p` | The whole-commit and whole-file forms: `rebase`, `cherry-pick`, `revert`, `restore <file>` |
| `remote show`, `remote prune`, `remote update`, `remote set-branches` | `remote -v`, `fetch --prune`, `fetch --all` |
| `log --graph` | `log --oneline --first-parent`, or `log --format='%h %p %s'` |
| A merge of more than two branches at once | Merge them one at a time |
| A signed commit or tag (`-S`, `commit.gpgsign`) | It is refused, not made unsigned: sign with git |
| `fetch --depth` and `clone --depth` from a repository named by a path | `file://` URLs and servers take a depth; a path does not |
| A bundle of less than every ref | `bundle create <file> --all` |

## Signing in to a server

| Address | How neojac says who it is |
|---|---|
| `https://` | The sign-in [`neojac code`](code.md#signing-in-to-the-host) keeps for that host, where it has one; then the credential helpers git's configuration names (`credential.helper`), in git's order; then the program `GIT_ASKPASS` or `core.askPass` names; then, on a terminal, it asks. A helper is told when the server took what it was given, so the next transfer does not ask |
| `ssh://`, `git@host:path` | The SSH agent (`SSH_AUTH_SOCK`), then `~/.ssh/id_ed25519`, `id_ecdsa` and `id_rsa` |
| A path, `file://` | Nothing to say |

`http.proxy`, `http.extraHeader` and `url.<base>.insteadOf` are read as git reads them. `~/.ssh/config`
is not read: a host's alias, port or key named there is written in the address or loaded into the
agent.

## The name `git`

A program neojac starts finds `git` on its `PATH`, first, and that `git` is neojac:

- a repository's hooks,
- an npm script, `pip`, `cargo` and a crate's build script, run by `neojac npm`, `neojac install`
  and `neojac cargo`,
- an agent working in a session of [`neojac code`](code.md).

So `git rev-parse HEAD` in a hook or a script answers on a machine with no git, and answers the
same on one that has it. neojac keeps the name in its store, as it keeps `rustc` and `node`; it is
not put on your own shell's `PATH`.

## Where it differs from git

- **Its version** is `git version 2.52.0.neojac`.
- **No pager and no colour**: what it prints goes to its output as it is. `--color` is taken and
  changes nothing.
- **A merge commit's diff** in `log -p` and `show` names the paths the merge resolved and prints no
  combined diff.
- **`reset --hard` during a rebase** ends the rebase.
- **Leaving a detached HEAD** does not list the commits left behind.
- **A hint** names the setting that turns it off the way git 2.52 does:
  `git config set advice.<name> false`.
