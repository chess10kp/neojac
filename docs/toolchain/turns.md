---
description: Building a tool on neojac - the commands an editor, an agent or a viewer of your own is made on; and neojac turns, the JSON-RPC protocol of sessions of work with coding agents, several at a time, with its methods, its events and its version.
keywords: turns, protocol, json-rpc, ide, extension, tooling, events, sessions, parallel
---
# turns: building a tool on neojac

[`neojac code`](code.md) is one tool made on neojac, and everything it is made on is a command
another tool can use. An editor, a viewer of your own or an agent host starts the commands below
and speaks a protocol to each; none of them needs `neojac code` running.

| To | Start | It speaks |
|---|---|---|
| Know what a name is, where it is used, what a file declares | [`neojac lsp`](lsp.md) | The Language Server Protocol |
| Give an agent the project's architecture, checks, port previews and documentation | [`neojac mcp`](code.md#neojacs-tools-for-an-agent) | The Model Context Protocol |
| Run turns of a coding agent, with their checkpoints | `neojac turns` | The protocol on this page |
| Draw the architecture, or read it as data | [`neojac arch --json`](arch.md#what-it-takes), with `--diff`, `--base`, `--at` | JSON, once |
| List the steps of the project's history | `neojac arch --steps --json` | JSON, once |
| List the agents, or the registry | [`neojac agent --json`](code.md#working-with-an-agent), `neojac agent registry --json` | JSON, once |
| Run an app while it is worked on | [`neojac dev <app>`](../apps/building.md) | The app's own address |

## The protocol

`neojac turns`, started in a project (or with `--project <directory>`), speaks JSON-RPC 2.0 on its
standard input and output: one message a line, as the Agent Client Protocol and the Model Context
Protocol do. A directory with no `archwire.jac` is served as it is, as
[`neojac code` opens one](code.md#what-it-opens): its sessions work, and its picture is empty until
one is written. The client sends requests; the server answers each, and sends a `session/event`
notification for each thing that happens, with the session it happened in.

```text
> {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":11}}
< {"jsonrpc":"2.0","id":1,"result":{"protocolVersion":11,"role":"drive","reads":[...],"server":{...},"project":{...},"sessions":[],...}}
> {"jsonrpc":"2.0","id":2,"method":"session/prompt","params":{"text":"Add a Clear done button"}}
< {"jsonrpc":"2.0","id":2,"result":{"session":"20260301-101500","turn":1}}
< {"jsonrpc":"2.0","method":"session/event","params":{"session":"20260301-101500","event":{"n":2,"kind":"turn","turn":1,...}}}
< {"jsonrpc":"2.0","method":"session/event","params":{"session":"20260301-101500","event":{"n":3,"kind":"message","turn":1,"id":"m1","text":"On it."}}}
< {"jsonrpc":"2.0","method":"session/event","params":{"session":"20260301-101500","event":{"n":5,"kind":"request","turn":1,"id":"ask5",...}}}
> {"jsonrpc":"2.0","id":3,"method":"session/answer","params":{"session":"20260301-101500","request":"ask5","option":"yes"}}
```

- **The protocol has a version,** now 11, which `initialize` answers with. `neojac turns --schema`
  prints the version, each method with its `params` and whether a watcher may call it (`watch`),
  and each event with its fields, as JSON; a name ending in `?` may be left out. Its `eventsSince`
  is the oldest version whose events are the ones this version declares ([below](#sessions)).
- **An error is JSON-RPC's:** `-32601` for a method there is none of, `-32602` for a parameter
  that is missing, `-32000`, with the reason as its message, for what is refused (`a turn is
  running`, `no agent is added`, `there is no session 'x'`), and `-32001` for what a watcher may
  not call.
- **A caller drives or watches.** One who drives may call every method; one who watches may call
  those that only read, which the table below marks, and is refused the rest. `initialize` says
  which the caller is (`role`, `drive` or `watch`) and names the methods a watcher may call
  (`reads`). A client of `neojac turns` drives; a caller of
  [`neojac code` hosted](code.md#hosted-for-someone-elses-browser) is what its token says.
- **`neojac code`'s page speaks the same protocol** to its own server, a message at a time through
  the function `turns` ([What the page asks](code.md#what-the-page-asks)), and asks for what it
  has not seen in place of being sent notifications. What the page can do, a client of
  `neojac turns` can. A method a watcher may call is also asked as a read (`reads` true), which
  changes nothing, not even which sessions are open; everything else is asked without it.

### Sessions

A session is one conversation with an agent: its turns, the agent's own process and context, and
its log. A project has as many as are begun, and any number of them work at the same time.

- **`session/prompt` and `session/prepare` can begin a session.** Leave out `session` to
  start a new one and receive its id. `session/join` returns an id for a conversation selected from the agent.
  Other `session/` methods require the local id. Each
  `session/event` identifies its session, which counts its turns and events from 1.
- **`sessions/list` says what each is doing:** its `session` id, its `title` (initially the first
  line of its first prompt), whether it is `open`, its `state` (`idle`, `starting`, `working`), the
  `agent` of its last turn, its `turn`, when it last did something (`at`), the numbers of its
  `last` event and of the one that `ended` its last turn, how many requests wait for an answer
  (`asks`) and how many prompts wait for a turn (`waiting`), and under `doing` the tool calls it
  is in now, each with the `path` of its box in the picture, its `tool` kind and its `title`.
- **A session is kept in the project,** as its log, `.jac/arch/<session>.jsonl`. A server started
  again lists every one, and holds open the one worked in last. Another is opened by the first
  call that names it, posted by one who drives: its log is read, and an agent is started for it
  at its next turn. A watcher reads a session without opening it. `session/close` puts an idle
  one away again, and `session/remove` deletes its log and the images kept with it.
- **An agent started again takes up its own session where it can.** An agent keeps a session of
  its own, with all it was told and all it did, and the log says which one a session's agent was
  in (its `agent` events). At the first turn after the agent was stopped (the server was started
  again, the session was put away, the agent stopped by itself), the agent is asked for that
  session again: by ACP's `session/resume` where it says it resumes one, by `session/load` where
  it says it loads one, and what it says again as it loads makes no events. It then goes on
  knowing what it knew, and is sent what is asked and nothing more. Where it does neither, or
  refuses the session, or the turn is asked of another agent than the one that kept it, the agent
  begins a new session and is told what was said, in short. The turn's `agent` event says which
  it was.
- **A session's events are read in runs of 64:** `session/events` answers the events numbered
  after `since` up to the end of the run `since` falls in (events 1 to 64, 65 to 128, ...), with
  `next`, the `since` to ask with next, and `whole`, true once every event of the run is made. A
  whole run's answer never changes; a client reads on from `next` while `whole` is true. The
  session's state is `session/state`'s, and `sessions/list` gives it too, for the session named.
- **A log outlives the version that wrote it while its events are the same.** A session's first
  event says the version it was kept under, and a server reads one from `eventsSince` up to its
  own. Any other is listed with `reads` false, is refused by every method but `session/remove`,
  and is left as it is. An event keeps the fields its version gave it: the `end` of a turn kept
  under a version before 5 has no counts. A session kept under a version before 8 has no `agent`
  event, so its agent begins a new session of its own and is told what was said.
- **Sessions share the project's files.** There is one working tree, and each agent is told when
  another is at work in it. So a turn's checkpoints, its `changed` events and what
  `project/changes` counts between them are what changed in the project in that time, whoever
  changed it. A turn that begins while another session's runs says so in its checkpoint, which
  `project/steps` gives as a step of the kind `beside`.
- **`session/undo` puts the whole project back,** as it stood before that turn, so what any
  session changed since then is put back with it. It is refused while a turn runs in any session.
  Every open session that worked after that time is sent a `restored` event that names the session
  the undo was asked in (`by`) and the turn (`of`), and its agent is told at its next turn. The
  agent of the session the undo was asked in knows a turn that is no longer so: it is stopped,
  and at the next turn begins a new session of its own, told what was said and what was undone.

### Resuming a conversation

For a session already running on this server, select its id from `sessions/list`.
Read `session/events` from the last event you received. The same turn continues and
pending requests keep their ids. A client joining for the first time starts at zero.

To find work from another client, call `sessions/discover` with no parameters. The
selected agent must advertise ACP session listing and either loading or resuming.
Only conversations whose working directory resolves to this project appear.

1. Keep the returned `search` id. While `pending` is true, poll `sessions/discover` with
   that id. The result gives the agent name, `history` indicating support for text
   replay, and a page of `sessions` with `remote`, `title` and `updated`.
2. If `more` is true, pass `more: true` once with the search id for the next page.
   To abandon the search, pass `cancel: true`. An unused results page expires after
   five minutes.
3. Call `session/join` with `search` and one of the returned `remote` ids. If the
   result is pending, poll `sessions/discover` as before. Use the resulting local
   `session` id for events and future prompts. A failed join returns an error.

When available, ACP `session/load` supplies earlier user and agent text. Otherwise
`session/resume` continues the agent's context without replay. The agent decides
whether another client can join a conversation and whether work is still active.

### Methods

A watcher may call a method marked yes; a caller who drives may call them all.

| Method | Parameters | Watcher | Does |
|---|---|---|---|
| `initialize` | `protocolVersion`, `clientInfo?` | yes | Answers with the server's version of the protocol, the caller's `role` and the methods a watcher may call (`reads`), the `project` (its `name` and its `top`), and what `sessions/list` answers. A `neojac code` that shows [the welcome](code.md#the-welcome-no-project) has no project: its `project` is `null`, and it answers `initialize` and the `agents/` methods and refuses the rest (`-32000`, `no project is open here`) |
| `sessions/list` | `session?` | yes | Every session the project has kept, as [above](#sessions), with the agent `chosen` for a new turn, its `check` without account identity or logout controls (`null` until one is made) and the project's `stamp`, which moves when a file the picture reads has changed; with `session`, that session's `state` too, as `session/state` answers |
| `session/state` | `session` | yes | The session's state: its `title`, its `state` (`idle`, `starting`, `working`), its `turn`, how many seconds that turn has run (`ran`) and how many its agent has sent nothing (`quiet`), both 0 when no turn runs, the `agent`, the agent's `modes` and `options`, the revision the project `stands` at, the number of the `last` event, and the project's `stamp` |
| `session/events` | `session`, `since?` | yes | The session's events numbered after `since`, to the end of the run of 64 that `since` falls in, with the `next` to ask from and whether the run is `whole` ([above](#sessions)): for a client that polls, and to replay a session |
| `sessions/discover` | `search?`, `more?`, `cancel?` | no | Starts or polls a search for conversations the selected agent keeps in this project. See [Resuming a conversation](#resuming-a-conversation) |
| `session/join` | `search`, `remote` | no | Reuses a matching local session or asks the agent to open the selected conversation. No prompt is sent |
| `session/prepare` | `session?` | no | Connects the selected agent to a new or idle session so the caller can choose a model before the first prompt. Returns the session id without starting a turn |
| `session/prompt` | `text`, `session?`, `scope?`, `plan?`, `agent?`, `images?`, `submission?` | no | The caller can supply a `submission` string to identify the resulting `turn` or `queued` event. Starts a turn in the session, or with no `session` in a new one, and answers with the `session` and its `turn`. While a turn runs in that session, what is asked waits instead and the answer is its `queued` id. An agent that takes a prompt while a turn runs is handed it at once ([below](#what-is-asked-while-a-turn-runs)); otherwise what waits is asked as the next turn when this one ends, several plain messages of one agent as one. `scope` is ids of the picture's boxes (`layer:core`, `module:core.clock`) sent with what is asked; `plan` asks for the change as architecture first; `agent` names one in place of the one in use; `images` are sent with what is asked, each its `mime` (`image/png`, `image/jpeg`, `image/gif`, `image/webp`) and its `data` in base64, eight at most and 8 MB each, and are refused for an agent that takes none |
| `session/image` | `session`, `turn`, `index`, `tool?` | yes | An image a turn was asked with, counted from 0: its `mime` and its `data` in base64. With `tool`, the id of a tool call of that turn, an image that call's result holds |
| `session/build` | `session`, `turn` | no | Starts the turn that builds what a plan turn proposed |
| `session/answer` | `session`, `request`, `option?` | no | Answers what the agent asked, with the id of one of the options it offered; with no option, refuses |
| `session/withdraw` | `session`, `id` | no | Takes back what waits by that id, so that it is not asked. What an agent has been handed is not taken back |
| `session/cancel` | `session` | no | Stops the turn that is running in it; what waits there is then the next turn |
| `session/undo` | `session`, `turn` | no | Puts the project's files back as they stood before that turn of the session, whatever changed them since |
| `session/page` | `session`, `method`, `given` | no | Requests `observe`, `discover`, `act`, `wait` or `ask` in an active turn. Returns a session-local `ticket`. Pass the [tool arguments](code.md#neojacs-tools-for-an-agent) in `given` |
| `session/claim` | `session`, `ticket` | no | Claims one pending viewer command from the state's `tickets`, returning its method and arguments once. Questions go to the conversation instead |
| `session/reply` | `session`, `ticket`, `reply` | no | Reports the viewer's result for a claimed command. The viewer has 30 seconds from the request |
| `session/result` | `session`, `ticket`, `withdraw?` | no | Returns `waiting` or consumes the `reply`. Set `withdraw` to discard the request. Ending a turn retires its tickets |
| `session/preview` | `session`, `app` | no | Offers the app on the App card as a `shown` event |
| `session/setMode` | `session`, `mode` | no | Sets the agent's own mode of asking, by its id |
| `session/setOption` | `session`, `id`, `value` | no | Sets one of the agent's own options |
| `session/rename` | `session`, `title` | no | Saves and returns the new `title`. After trimming whitespace, it must be a single line of 1 to 120 characters |
| `session/close` | `session` | no | Puts an idle session away: its agent is stopped, and its log is kept and listed |
| `session/remove` | `session` | no | Deletes an idle session's log and the images kept with it. Its checkpoints stay in git |
| `project/picture` | `focus?`, `view?`, `profile?`, `diff?`, `base?`, `at?` | yes | The architecture as [`--json`](arch.md#what-it-takes) prints it, as it stands or `at` a revision, marked with what changed since `base` when `diff` is true; and `wired`, false where the project has no `archwire.jac` and so nothing is drawn |
| `project/changes` | `base?`, `at?` | yes | What changed from `base` to `at`, or to the project as it stands: the files, lines, modules and layers, and each file with its module |
| `project/steps` | | yes | The steps of the project's history, as `neojac arch --steps --json` prints them |
| `agents/list` | | yes | The agents added, and the one in use; a variable by its name, never its value; an agent's `icon`, the SVG the registry gives it, as text, where one is kept. `adding` lists each agent an `agents/add` is at work on, for a client that asks while it waits for that call: its `name`, the `step` it is at (`fetching`, `unpacking`, `installing`) and how far (`done` of `of`: bytes of the archive's size while a build is fetched, 0 where the size is not known, and what npm has fetched while a package is installed) |
| `agents/registry` | `word?` | no | What the ACP registry has, and how each is run on this machine. The agents a client leads with come first and say `major`, each with its `icon`, the registry's SVG as text, empty where it could not be fetched |
| `agents/add` | `name`, `command?` | no | Adds an agent from the registry by its name, or a command of your own. One from the registry is fetched, or installed by npm, before the call answers |
| `agents/use` | `name` | no | Makes it the one in use |
| `agents/check` | `name` | no | Starts the agent and returns `agents/list` with its latest `check`. The check includes `version`, `ready`, `why`, `auth` and the available sign-in `ways`. Only `auth: "authenticated"` confirms sign-in. See [Agent accounts](#agent-accounts). |
| `agents/signout` | `name` | no | After user confirmation, rechecks the authenticated account and asks the agent to log out if it still matches and supports logout. Returns the updated agent list. Check `auth` again before offering sign-in. |
| `agents/apiKey` | `name`, `way`, `value` | no | Sends a key to the agent for the advertised `api_key` method with ID `way`. Returns the updated agent list. The key is neither returned nor saved in neojac's variables. |
| `agents/remove` | `name` | no | Removes it |
| `agents/setVariable` | `name`, `key`, `value?` | no | Sets a variable of the agent's environment, or with no value forgets it |

### Agent accounts

The check in `agents/list` reflects the latest check or account update from the agent.
A refusal for lack of sign-in changes `auth` to `unauthenticated`. An agent may also
report `authenticated`, `not_required` or `unknown`. Opening a session can establish
`ready` even when the agent cannot report an account.

For a confirmed sign-in, a driving client receives `account` with the active account's
`label` and `identity` (email or name, empty when unavailable), and `canLogout`. Watchers
and `sessions/list` receive the status alone.

Each sign-in method has an `id`, `name`, description in `about` and a `kind`. The agent
can run a `terminal` command, handle an `agent` request itself, accept a direct `api_key`
or use `env` variables. An environment method lists its `vars` with `name`, `label`,
`optional` and `set`, and may include a `link` for obtaining a key.

### Events

Every event has its number `n`, counted from 1 in a session, its `kind`, the `turn` it belongs
to, and the time it was made `at`, in seconds since 1970. A session's log, `.jac/arch/<session>.jsonl` in the project, is its events as they
were sent, one a line, the first of them `opened`.

| Kind | Fields | Says |
|---|---|---|
| `opened` | `protocol`, `session`, `title?` | A session began, by this id, its events those of this version of the protocol |
| `turn` | `text`, `scope`, `before`, `agent`, `how`, `images`, `queued?`, `submission?` | A turn began: what was asked, the revision the project stood at, and `how` (`""`, `plan`, or `build:<turn>`). Each of its `images` is its `mime` and the `file` it is kept in, under `.jac/arch/<session>/`; [`session/image`](#methods) gives one back. `queued` is the ids of what had waited and is asked with it |
| `history` | `role`, `text` | Earlier text returned by the agent during an explicit load, with role `User` or `Agent`. These entries have no local checkpoints or actions |
| `agent` | `name`, `id`, `how` | The session of its own that the agent is in for the turns from this one on: the agent's `name`, the `id` the agent knows that session by, and `how` it came to be in it. `new`: it began with this session. `resumed` and `loaded`: it is the one the agent was in before it was stopped, taken up again with all it knew, by ACP's `session/resume` or its `session/load`. `retold`: it is a new one, in which the agent was told what was said, the earlier one being one it could not take up. `lost`, with an empty `id`: the agent stopped as it took the earlier one up, so the turn failed, and that one is not asked for again |
| `queued` | `id`, `text`, `scope`, `how`, `images`, `submission?` | What was asked while a turn ran, waiting by its `id`; its `images` are their `mime`s |
| `handed` | `id` | What waited by that id was given to the agent, which takes it up when it can; it can no longer be taken back |
| `withdrawn` | `id` | What waited by that id was taken back, or was left waiting when its server stopped |
| `child` | `id`, `parent`, `title`, `state`, `text`, `tool`, `status`, `call` | An update from a subagent. Group its output by `id` under its `parent`. Message updates carry `text`. Tool updates carry the tool title, status and call ID. |
| `message` | `id`, `text` | A piece of what the agent says; pieces with one `id` are one message |
| `thought` | `id`, `text` | A piece of the agent's reasoning, where it shares it |
| `tool` | `id`, `title`, `tool`, `status`, `files`, `input`, `said`, `diffs`, `images` | A tool call as it now stands, sent again each time it changes: its kind (`read`, `edit`, `execute`, ...), its status (`pending`, `in_progress`, `completed`, `failed`, `cancelled`), and the files it names, each with its box in the picture. `input` is what the agent called the tool with, as the agent names it (a command is its `command`); `said` is what the tool gave back, as Markdown. When a command ends, `said` includes any terminal output the agent sent, in a fenced code block, and the exit code or signal if reported. Each of `diffs` is a change to one `file`: whether the file is `made` by it, the lines `added` and `removed`, and its `lines` as a unified diff's, with the number `left` out of a long one. A long text is cut in its middle, and says so there. Each of `images` is an image the tool's result holds (a picture the agent read), its `mime` and the `file` it is kept in beside the turn's; [`session/image`](#methods) gives one back by the call's id. One that is no PNG, JPEG, GIF or WebP, or is larger than 8 MB, is not kept, and `said` says so |
| `plan` | `entries` | The agent's own list of steps, each with its status |
| `request` | `id`, `call`, `options`, `child?` | The agent asks for permission and waits for a response. When a subagent made the request, `child` gives its title. neojac's own tool `repo` asks the same way before it acts on a repository's host ([neojac's tools for an agent](code.md#neojacs-tools-for-an-agent)): its `call` has what is to be done as its `title` and the words to be sent as `said`, and its options are `allow` and `refuse` |
| `question` | `id`, `question`, `choices` | The agent waits for a text answer. Use `session/answer` with the id as `request` and the text as `option`, empty to skip. The agent receives `answer` and `skipped`. Only a person can answer through the viewer |
| `answer` | `id`, `option` | A permission decision or the text answering a question. An empty value refuses or skips it |
| `changed` | `files` | Files of the project were seen to differ from where the turn began, whatever changed them; each with its box in the picture |
| `shown` | `focus`, `view`, `file`, `line`, `app?`, `tool?`, `command?`, `args?`, `status?` | A viewer command and its arguments with status `applied` or `paused`, or the app offered for preview. Clicking the row repeats the command. Reading the log never executes a command |
| `usage` | `used`, `size`, `cost`, `currency` | What the agent says of its context and its cost |
| `end` | `stop`, `before`, `rev`, `how`, `files?`, `added?`, `removed?`, `outside?`, `plan?`, `drift?` | A turn ended: why, and the revisions it began and ended at. Where it has both, it says what changed in the project between them: how many `files`, and the lines `added` and `removed`. A plan turn names the files it changed `outside` the plan; a build names the `plan` it built and, as `drift`, the wiring it changed after it |
| `error` | `text`, `mends?` | Something failed: the agent stopped, or refused. `mends` names what would mend it where a client can offer that: `sign-in`, when the agent is not signed in, whether it refused the session or what was asked in it |
| `restored` | `rev`, `by?`, `of?` | The project's files were put back as they stood before the turn. In another session that worked since, `by` is the session the undo was asked in and `of` its turn |
| `configured` | | The agent's modes or options changed: ask `session/state` |

The revisions an event names are commits under `refs/neojac/turns/<session>/`, which any git
command reads: `neojac git diff <before> <rev>` is what changed in the project while a turn ran. Each
says when it was made, to the millisecond, in a `Neojac-At` trailer, which is what orders the
steps of sessions that worked at the same time.

### What is asked while a turn runs

What is asked while a turn runs waits, by an id (`queued`). What happens to it next is the
agent's to say:

- **An agent that takes a prompt while a turn runs is handed it at once** (`handed`). It says so
  when it starts, as `agentCapabilities._meta.claudeCode.promptQueueing`, which the Claude
  adapter does. The agent takes the message up when it can, between two steps of its work. Where
  it does, the turn that was running ends, and what was handed begins the next turn (`turn`, with
  the id in its `queued`): so the events after it are that turn's, and a client shows the message
  where the agent took it up.
- **What has been handed cannot be taken back.** `session/withdraw` refuses it.
- **Any other agent is asked when the turn ends:** what waits is the next turn, several plain
  messages of one agent as one. A plan, a build and a message for another agent wait so with
  every agent.
- **`session/cancel` stops the running turn, and what waits is then asked.** An agent drops what
  it was handed and had not taken up, and it is asked again as the next turn.
