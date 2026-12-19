---
description: A native or cpython space as a server - its endpoints over HTTP, stream endpoints, the calls it answers at once, functions at paths of their own (@restspec), signing in and the accounts plugin, limits (@limit), scheduled functions (@schedule), jobs (@job, flow and wait) and the server's limits.
keywords#environment-variables: JAC_<APP>_LISTEN
keywords#scheduled-functions-schedule: JAC_TICKS_OFF, @schedule
keywords#a-path-with-parts-that-vary: a path that varies
keywords#the-request-and-a-whole-reply: a whole reply, redirect, cookie
keywords#the-accounts-plugin: accounts
keywords#signing-in: sign-in
keywords#who-is-calling: session
keywords#streams: stream endpoint, event stream
keywords#a-path-of-its-own-restspec: @restspec
keywords#jobs-job: @job
keywords#limits-limit: @limit
---
# Serving a space

An app whose spaces have no `entry` is a server, and so is one whose program calls `serve()`
([An app's program](hosts.md#an-apps-program)). It listens on one address and serves:

- each endpoint of the spaces it runs, at a URL made from its space, module and name;
- the functions given paths of their own with `@restspec`;
- signing in and out, as the project's auth plugin has it;
- the bytes of the files it keeps, and those a caller sends it ([Files](files.md#the-apps-__jacfiles));
- the pages of the browser spaces it serves ([Pages](pages.md));
- and its scheduled functions, when they are due.

Nothing here is generated per project. What a module says of its functions is read by `stdjac`,
library code compiled into the app, and what carries each thing out is a
[plugin](plugins.md) the project may replace without changing a module:

| What a module says | The abstraction | Its standard plugin |
|---|---|---|
| A call from outside, and a call to another app | `transport` | `http`: HTTP, with JSON |
| `:prot`, the caller's `root` | `auth` | `accounts`: usernames and passwords |
| `@limit`, `consume_limit` | `limits` | `memory_limits`: counts in the program's memory |
| `@schedule` | `schedule` | `loop_schedule`: the thread that listens runs each when it is due |
| `@job`, `flow`, `wait` | `jobs` | `process_jobs`: a copy of the program for each |
| `File`, `@accepts` | `files` | `local_files`: a directory of the app's data ([Files](files.md)) |

This page describes a server with the standard plugins. A `native` space and a `cpython` space
serve identically; a `node` space serves a subset ([Hosts](hosts.md)).

The HTTP server runs calls on a pool of workers so that another worker can answer while one waits
([Calls at once](#calls-at-once)).

## The shortest server

`archwire.jac`:

<!-- example: not checked: an archwire is one file of a project -->
```jac
graph spaces {
    space api: native { notes; }

    app api { run api; }
}
```

`notes.jac`:

```jac
"""The notes callers add, a greeting, and a signed-in caller's own notes."""

node Note {
    has text: str;
}

def:pub greet(name: str, punct: str = "!") -> str {
    return "hello " + name + punct;
}

walker:pub AddNote {
    has text: str;

    can add with Root entry {
        here ++> Note(text=self.text);
        report [n.text for n in [here --> [?:Note]]];
    }
}

walker:prot MyNotes {
    can show with Root entry {
        report [n.text for n in [here --> [?:Note]]];
    }
}
```

```sh
neojac run api
```

```text
listening on http://127.0.0.1:8000/
```

The address is `127.0.0.1:8000` unless `JAC_<APP>_LISTEN` says otherwise
(`JAC_API_LISTEN=0.0.0.0:8080`; port `0` lets the system choose, and the line printed says which).
An address it can't listen on is said in one line, with the system's reason, and the app stops
with status 1 before it opens its data: one another program listens on, a port this user may not
take, an address that is not this machine's, a host name that doesn't resolve, a value that is not
a host and a port.

```text
api can't listen on 127.0.0.1:8000: Address already in use. To listen elsewhere, start it with JAC_API_LISTEN=<host>:<port>.
```

## Endpoints

Which functions and walkers are endpoints, and who may call each, is decided by access tags:
[Crossings](crossings.md) has the rules. Each endpoint is a `POST`:

| Endpoint | URL | Body |
|---|---|---|
| A function | `/__jac/call/<space>/<module>/<name>` | `{"args": {<parameter>: <value>, ...}}` |
| A walker | `/__jac/spawn/<space>/<module>/<name>` | `{"fields": {<field>: <value>, ...}}` |

`<module>` is the module's dotted name (`core.orders`). An empty body means no arguments.

```sh
curl -X POST http://127.0.0.1:8000/__jac/call/api/notes/greet -d '{"args": {"name": "jac"}}'
```

```text
{"ok": true, "data": "hello jac!"}
```

```sh
curl -X POST http://127.0.0.1:8000/__jac/spawn/api/notes/AddNote -d '{"fields": {"text": "milk"}}'
```

```text
{"ok": true, "data": {"fields": {"text": "milk"}, "reports": [["milk"]]}}
```

A spawn runs the walker on the caller's root and answers with the walker as the walk left it: its
fields and its reports.

### Arguments

Arguments are given by name and decoded as their parameters' types
([what crosses](crossings.md)):

- one left out takes its default;
- `null` is `None` for a parameter whose type admits `None` (`n: int | None`), and refused for
  any other (`plain: .n: expected an int, got None`);
- a missing one, an unknown one or one of the wrong type is refused, never coerced or dropped;
- `args` that is not a JSON object is refused (`the arguments are not a JSON object of them by
  name`).

### Replies

Every reply but a [stream](#streams)'s is JSON: `{"ok": true, "data": ...}` or
`{"ok": false, "kind": ..., "detail": ...}`.
A function that returns nothing (`-> None`) answers `{"ok": true, "data": null}`. Scheduling a
function ([below](#scheduled-functions-schedule)) does not stop it being an endpoint: it is called as
any other.

| Status | `kind` | When |
|---|---|---|
| 200 | | The call returned |
| 400 | `rejected` | The body is not JSON, or the arguments do not fit: `greet: no parameter 'nam'`, `greet: .name: expected a str, got 3`, `greet: missing field 'name'` |
| 401 | `rejected` | A `:prot` endpoint, and no signed-in caller |
| 403 | `rejected` | An untagged endpoint, and no deployment key: `an internal endpoint` |
| 404 | `failed` | No such endpoint |
| 409 | `conflict` | What the call changed in the graph, other instances of the app changed first, each of the 4 times it ran ([An app's data](data.md#several-instances-on-one-store)) |
| 500 | `failed` | The endpoint raised. The reply says only `<name> failed`; the exception is printed on the server's output, followed by the calls it passed through, outermost first, each a file, a line and a function (`  svc.jac:12, in greet`). |

A request that is not a `POST` to an endpoint, a `restspec` route, a file's bytes or a served
page's file is `404 not found`. The server never serves files from the directory it runs in.

### Streams

A function endpoint whose result type is `Iterator[T]` or `Generator[...]`, or an `async def`
endpoint whose result type is `AsyncIterator[T]` or `AsyncGenerator[...]`, is a **stream**: the
server sends each item as the function makes it, in the reply to the one request.

```jac
import time;

obj Step {
    has n: int,
        text: str;
}

def:pub steps(count: int) -> Iterator[Step] {
    for n in range(1, count + 1) {
        time.sleep(0.5);
        yield Step(n=n, text=f"step {n} of {count}");
    }
}
```

```sh
curl -N -X POST http://127.0.0.1:8000/__jac/call/api/work/steps -d '{"args": {"count": 3}}'
```

```text
data: {"n": 1, "text": "step 1 of 3"}

data: {"n": 2, "text": "step 2 of 3"}

data: {"n": 3, "text": "step 3 of 3"}

event: end
data: {}

```

The request is the one every function endpoint takes. The reply is 200 with
`Content-Type: text/event-stream` and no `Content-Length`: events, each ended by a blank line,
until the server closes the connection.

| Event | Sent |
|---|---|
| `data: <JSON>` | For each item, as the function yields it: the item as JSON, by its type ([what crosses](crossings.md#what-crosses-and-in-what-form)) |
| `event: end` and `data: {}` | After the last item |
| `event: error` and `data: {"ok": false, "kind": ..., "detail": ...}` | Where the function raised, in place of the items it did not make. `kind` and `detail` are a failed call's: `failed` and `steps failed`, the exception printed on the server's output |
| `: still here` | After 15 seconds in which the stream sent nothing. It is a comment, which a reader passes over |

- **A call refused before the stream starts** is answered as any call is, with the JSON reply and
  its status: 401 or 403 by the endpoint's access tag, 400 for arguments that do not decode
  (`steps: .count: expected an int, got 'x'`).
- **Each item's type is sendable**, as a result's is: E1308 names the item's type.
- **What a stream changed in the graph is written when it ends**, and where it calls `commit()`
  ([An app's data](data.md#when-the-graph-is-written)). A stream that raises writes nothing of its
  own.
- **A stream whose client has gone is closed where it paused.** The server finds out when it next
  sends the client an event, and closes the endpoint's generator: `GeneratorExit` is raised at
  its `yield`, so its `finally` blocks and its `with` statements run
  ([Generators](../language/generators.md#closing-a-generator)), and what it changed in the
  graph is written, as a call's that returned is. The code after that `yield` does not run.
- **A stream has no reply to give a `restspec` route**: a request for a route whose function is a
  stream is answered 400 (`ticks: ticks is a stream: its items are read as they come`).
- **How another space reads a stream** is on [Crossings](crossings.md#calling-a-stream): a native
  or cpython caller with `for`, a page with `async for`.

A `node` space, and a `cpython` space that a native app runs in its own process, have stream
endpoints too ([Hosts](hosts.md)).

### Who is calling

A request carries its caller in two headers:

| Header | Carries |
|---|---|
| `Authorization: Bearer <token>` | A session's token: the caller is that account |
| `x-jac-key: <key>` | The deployment's key (`JAC_DEPLOY_KEY`): the caller is one of the project's own programs |

Inside an endpoint, `root` is the caller's own root. With no signed-in caller, reading `root` raises
and the call fails; `root.shared` is the root for data that belongs to no one caller
([An app's data](data.md)).

`caller()`, imported from `stdjac`, is who the call is from, as the app's `auth` plugin named them
when they signed in: the same name in the endpoint, in a walker it spawns, at a [path of its
own](#a-path-of-its-own-restspec), in every function it calls, and in a stream from its first item
to its last, and in a call it makes of a space the app runs in its own process. It is `""` for a
call that carries no session's token (a `:pub` endpoint called with none, or one of the project's
own programs calling with the deployment's key alone), and outside a call: in a
[scheduled function](#scheduled-functions-schedule), and in the entry's code. A space of a native
or a cpython host has it; another host's module that imports it is E5090.

An endpoint turns a caller away by raising `RemoteRejected`, also imported from `stdjac`, with the
reason as its `detail`. The call is answered 401, `rejected`, with that reason, and the caller's
call raises `RemoteRejected` with it, in a page as in a program:

```jac
import from stdjac { RemoteRejected, caller }

glob authors: dict[str, str] = {};

def:prot remove_post(id: str) -> str {
    if authors.get(id, "") != caller() {
        raise RemoteRejected(detail="only the post's author removes it");
    }
    del authors[id];
    return "removed";
}
```

## Calls at once

The listener reads incoming requests, runs timers and sends keepalives.
Each HTTP call uses one worker until the reply finishes, including the last event of a stream.
The worker can then take another request.

- **At most 256 calls run at once.** Further calls wait for a worker. Once 512
  calls are running or queued, the server responds to new requests with HTTP 503.
- **Calls can run concurrently.** A handler can overlap another call during a wait
  or while computing on independent data. Follow the
  [sharing rules](../library/threading.md#how-threads-share-data) for state that
  more than one call uses.
- **`root` and the caller are the call's thread's.** Calls answered at once each have their own
  caller, and a thread a call starts (`threading.Thread`, and in a native space its
  [tasks](../language/async.md#tasks-flow-and-wait) and the threads of its
  [`flow for`](../language/flow-for.md) loops) works for the caller of the call that started
  it: `root` there is the same root.
- **Calls can reach the same graph and globals.** Use a shared handle for mutable
  data. In this example the availability check and decrement happen under the
  same guard, so two buyers cannot both take the last item.

```jac
import from threading { Shared }

obj Stock {
    has remaining: int = 3;
}

glob stock: Shared[Stock] = Shared[Stock](Stock());

def:pub sell -> bool {
    with stock as items {
        if items.remaining == 0 {
            return False;
        }
        items.remaining -= 1;
        return True;
    }
}
```

- **The graph's store and the accounts file are used by one thread at a time.** A program needs no
  lock of its own for them.
- **A write that another instance's got ahead of stops the calls that would start** until every
  call in flight has ended, and then runs those in flight again, each on what the other wrote
  ([Several instances on one store](data.md#several-instances-on-one-store)). A call that waits
  long holds them long; a call that calls its own server over HTTP meanwhile waits for its
  request's timeout. A call made from within a call (through a space the app runs in its process,
  or by a thread the call started) is part of that call, and never waits for it.
- **The loop** is the thread the program started on. It takes connections, reads each request and
  hands it to its call's thread, and runs [scheduled functions](#scheduled-functions-schedule) between
  requests. While a scheduled function runs, the calls already being answered go on, and no new
  request is read. It never waits for a refused write to be put back: a scheduled function due
  meanwhile runs at its next turn.

## Signing in

Who a caller is, and how one signs in, is the project's `auth` plugin's to say
([Plugins](plugins.md)). A module says only `:prot` and `root`, and a page only `sign_in()`
([Pages](pages.md#signing-in)). Whatever the plugin, the app serves:

| Request | Reply's `data` |
|---|---|
| `GET /__jac/auth/` | What signing in takes: the `fields` to give and the `actions` they are given to, or a place to go (`redirect`), or the `session` of a caller the plugin knows already |
| `POST /__jac/auth/<action>`, a JSON object of what the action needs | `{"user": ..., "token": ..., "name": ...}`: the caller is signed in. `name` is what they are called where that is not who they are, as the name another service knows them by, and `""` otherwise |
| `GET /__jac/auth/me` | `{"user": ..., "checked": ..., "mails": ...}`, or 401 for a caller no one knows: whether the plugin checked their address, and whether it checks addresses at all ([below](#checked-addresses-and-new-passwords)) |
| `POST /__jac/auth/logout` | `null`; the caller's session is ended |
| `GET /__jac/auth/<action>?...` | Not JSON: the page a caller comes back to from the place an action sent them, below ([The sign-in pages](#the-sign-in-pages)) |
| `POST /__jac/auth/device`, `{}` | A program that shows no page begins to be signed in: the `code` it shows, the `secret` it collects with, the `page` to send the person to, and `lasts` and `every`, in seconds ([below](#a-program-that-shows-no-page)) |
| `GET /__jac/auth/device` | Not JSON: the page at which someone signs such a program in ([The sign-in pages](#the-sign-in-pages)) |
| `POST /__jac/auth/device/allow`, `POST /__jac/auth/device/refuse`, `{"code": ...}` from a signed-in caller | `null`; the program showing the code is the caller's, or is turned away |
| `POST /__jac/auth/device/session`, `{"secret": ...}` | The program's session, once; `null` while no one has answered |
| `POST /__jac/auth/check/mail`, `{}` or `{"address": ...}` from a signed-in caller | `null`; a link that checks their address is mailed to it ([below](#checked-addresses-and-new-passwords)) |
| `GET /__jac/auth/check`, `GET /__jac/auth/reset` | Not JSON: the page a mailed link opens ([The sign-in pages](#the-sign-in-pages)) |
| `POST /__jac/auth/check`, `{"token": ...}` | `null`; the address the link was mailed to is checked |
| `POST /__jac/auth/forgot`, `{"name": ...}` | `null`; a link that sets a new password is mailed to the address of the account the name names |
| `POST /__jac/auth/reset`, `{"token": ..., "password": ...}` | `{"user": ..., "token": ..., "name": ...}`: the password is set, and the caller signed in |

A sign-in the plugin refuses is 400 `rejected` with its reason, and 429 with a `Retry-After`
header for one made too often. `me`, `logout`, `device`, `check`, `forgot` and `reset` are the
app's own: a plugin names no action so.

An action done elsewhere has a `redirect`, the place to go, and may have `keeps`: values the page
that leaves keeps in its tab. The other service sends the caller back to
`GET /__jac/auth/<action>` with what it gave them. The page served there posts that, with what
was kept, to `POST /__jac/auth/<action>`, keeps the session, and goes back to the page the caller
left from. So a plugin can tell the caller who left from one who was only handed the way back:
the second kept nothing.

### A program that shows no page

A command in a terminal, or any program of the app's that has no page to show a form on, is
signed in by someone at a page of the app. The app serves all of it: there is no code of the
project's, and the form is the plugin's, as a page's `sign_in()` shows it.

1. **The program begins,** with `POST /__jac/auth/device`. It is answered a code, a secret, and a
   page:

   ```text
   {"ok": true, "data": {"code": "WRQB-NRZQ", "secret": "<64 hex digits>",
                         "page": "/__jac/auth/device?code=WRQB-NRZQ", "lasts": 600, "every": 2}}
   ```

2. **It sends the person to the page,** at the app's address, and shows them the code. The page
   signs them in, by whatever the plugin takes (an account made there, where the app makes
   accounts), shows the code, and asks whether the program is theirs: `Sign it in` or
   `Turn it away`.
3. **It asks for its session** every `every` seconds, with
   `POST /__jac/auth/device/session` and its secret: `null` until the person has answered, then
   `{"user": ..., "token": ..., "name": ...}`, once. One turned away is 400 `rejected`
   (`this sign-in was turned away`), and so is one that waited longer than `lasts` seconds
   (`this sign-in waited too long, or was never begun: begin again`).

The session is the program's own: ending the page's session leaves it, and ending it leaves the
page's. The secret never leaves the program, and the code alone signs no one in: it names the
program to a caller who is signed in already. So the page says what the answer means, and a
person sent to it by someone else turns the program away.

The page is sent with headers that keep it out of another site's frame and load nothing but the
app's own script and style ([The sign-in pages](#the-sign-in-pages)).

A plugin that signs no such program in refuses each step (`rejected`, with its reason).

### Checked addresses and new passwords

A plugin that keeps its accounts' addresses checks each by a link mailed to it, and sets a
forgotten password again by another, where the app sends mail ([The mail an app
sends](#the-mail-an-app-sends)). Neither is offered where it does not: the routes above refuse
(`this app mails no links`), and a page's `sign_in()` shows no way to ask for a password.

What an unchecked account may not do is the app's to say. An endpoint asks
`address_checked()`, imported from `stdjac`:

```jac
import from stdjac { address_checked }

def:prot publish(text: str) -> str {
    if not address_checked() {
        return "check your address first: follow the link mailed to it";
    }
    return "published";
}
```

- **It is true** where the caller's address was checked, where another service vouches for them
  (an account made through GitHub or Google), and also **where the app checks no addresses**, since
  there is nothing an account could do about it there. So it says whether the app may ask more of
  the caller, never that someone checked an address. It is false for a call no one signed in
  made.
- **`GET /__jac/auth/me` tells the two apart:** `checked` is what the plugin says of the address,
  and `mails` whether it checks addresses at all. A page or a command says "check your address"
  only where `mails` is true.

**A link** is the app's address, a path, and a token in its fragment:
`https://example.org/__jac/auth/check#<64 hex digits>`, or `.../reset#...`. A request never
carries a fragment, so the token reaches no server's log and no other site. The page the link
opens is the app's, the same for every plugin:

- **At `/__jac/auth/check`** it says what the link is for and has one button, `Check my address`.
  The address is checked by that click and never as the page opens, so a program that opens the
  links in mail to look at them checks no one's address.
- **At `/__jac/auth/reset`** it asks for a new password and sets it. The person is then signed in
  there, and every other session of the account has ended.
- **Both are sent with the device page's headers**: never in another site's frame, loading
  nothing but the app's own script and style, and kept by no cache
  ([The sign-in pages](#the-sign-in-pages)).

**An account with no address** (one made before the app mailed) gives itself one with
`POST /__jac/auth/check/mail` and `{"address": ...}`, which is mailed a link like any other.

### The sign-in pages

The pages at `/__jac/auth/` (the device page, the two a mailed link opens, and the one a caller
comes back to from another service) are stdjac's browser space `signing`, written in Jac on the
`dom` `ui` plugin ([A package's browser spaces](archwire.md#a-packages-browser-spaces)). Every
app whose program serves builds it and carries it inside its program, and serves it at
`/__jac/auth/` as it serves a space of its own: the auth routes above answer first, and a `GET` of
any other path under `/__jac/auth/` is the space's, its document for each of its routes
(`/device`, `/check`, `/reset`, and `/<action>`, the way back) and 404 for any other path. The
pages sign in by the runtime's session functions ([Pages](pages.md#signing-in)), as any page
may; none holds a token itself.

Each file of the space is sent with:

| Header | Value |
|---|---|
| `Content-Security-Policy` | `default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'` |
| `X-Frame-Options` | `DENY` |
| `Referrer-Policy` | `no-referrer` |
| `Cache-Control` | `no-store` |
| `X-Content-Type-Options` | `nosniff` |

No script or style is written into the pages' markup, so the policy allows only the app's own
files; none is ever in another site's frame; the address of the way back, which carries another
service's `code` and `state`, is sent to no other site and kept by no cache; and a mailed link's
token, in the address's fragment, is read by the page alone and reaches no server. After signing in
the page goes back only to a path of the app's own origin.

### The accounts plugin

`accounts`, the standard plugin, keeps accounts of a username and a password. Its actions are
`register` and `login`:

```sh
curl -X POST http://127.0.0.1:8000/__jac/auth/register \
    -d '{"username": "amy", "email": "amy@example.com", "password": "longenough"}'
```

```text
{"ok": true, "data": {"user": "amy", "token": "<64 hex digits>"}}
```

```sh
curl -X POST http://127.0.0.1:8000/__jac/spawn/api/notes/MyNotes -H "Authorization: Bearer <token>"
```

- **A username** is 3 to 32 of `a-z`, `0-9`, `.`, `_` and `-`, starting with a letter or a digit,
  compared lowercased, unless the project's `username` says otherwise. Whatever it says, a
  username is never empty and never holds `@` or `:`, so it is never an email address, which
  `login` also takes, nor the name of an account another service vouches for (`github:<id>`).
- **A password** has at least 8 characters. It is kept as a salted PBKDF2-HMAC-SHA256 hash.
- **A token** is 32 random bytes in hex. The plugin keeps only its SHA-256.
- **An email**, when given, must be an email address (`that isn't an email address`).
- **A refusal** says what is wrong: `that username or email is taken`,
  `incorrect username or password` (the same for a wrong password and an unknown account).
- **Attempts are limited** in each 15 minutes, by the project's limits: 5 sign-ins for one
  username from one client address, 30 sign-ins from one client address, 10 registrations from
  one client address. Each number, and the 15 minutes, is a setting, below.
- **Where the app mails,** an account is made only with an address, and a link that checks it is
  mailed as it is made. A check link lasts a day, and a link that sets a password an hour; each
  is followed once, and the plugin keeps only its token's SHA-256. Following a reset link ends
  every session the account had and drops its other links, and checks its address too.
- **What is mailed is limited too:** 3 links to one account in each 15 minutes (a password's link
  past that is not mailed, and the caller is told the same), 10 asks for a password's link from
  one client address, and 30 links followed from one client address. A name no account has is
  answered as one that has an account is, though registering says which addresses are taken.
- **A program that shows no page** waits ten minutes to be signed in, and asks every two seconds.
  Its code is eight letters in two halves (`WRQB-NRZQ`), of twenty that are not taken for one
  another, and is given in either case, with or without the hyphen. 30 programs may begin from
  one client address in each 15 minutes, and one account may answer 10 codes
  (`too many attempts: try again later`). The plugin keeps the SHA-256 of a program's secret.

Its settings are `auth`'s, which every `auth` plugin is given and a project writes in `[auth]`,
and its own, in `[auth.accounts]`
([An abstraction's settings](plugins.md#an-abstractions-settings)):

```toml
[auth]
registration = false
email_required = true

[auth.accounts]
rounds = 1200000
username = "[a-z0-9_]{3,20}"
username_rule = "a username is 3 to 20 letters, digits or '_'"
login_per_user = 20
```

| Setting | Type | Default | Meaning |
|---|---|---|---|
| `path` | `str` | `accounts.db` in the app's data directory | The plugin's: the SQLite file |
| `rounds` | `int` | `600000` | The plugin's: the rounds of a password's hash, for a password set from now on |
| `username` | `str` | `"[a-z0-9][a-z0-9._-]{2,31}"` | The plugin's: the regular expression a new username matches whole, after it is lowercased, so an uppercase letter in it matches nothing. An empty name, and one with `@` or `:`, is refused whatever it says. One that is not a regular expression, or that matches an empty name, stops the program as it starts |
| `username_rule` | `str` | `"a username is 3 to 32 letters, digits, '.', '_' or '-', starting with a letter or a digit"` | The plugin's: the refusal a name `username` does not match is given. An empty one stops the program as it starts |
| `login_per_user` | `int` | `5` | The plugin's: sign-ins for one username from one client address in each `limit_seconds` |
| `login_per_client` | `int` | `30` | The plugin's: sign-ins from one client address in each `limit_seconds`, counted apart for each way: by password, through GitHub, through Google |
| `register_per_client` | `int` | `10` | The plugin's: registrations from one client address in each `limit_seconds` |
| `limit_seconds` | `int` | `900` | The plugin's: the window the three limits above count over. The limits on a program's sign-in by code and on mailed links keep their 15 minutes. A limit or window below 1 stops the program as it starts |

`auth`'s, `auth.contract.AuthSettings`:

| Setting | Type | Default | Meaning |
|---|---|---|---|
| `session_seconds` | `float` | `604800.0`, a week | How long a session lasts |
| `local_users` | `bool` | `false` | An app in a window of its own takes the people at its machine as its users, by a name each gives and no password ([Hosts](hosts.md#local-users)) |
| `email_required` | `bool` | `false` | An account is made only with an email address (`an account needs an email address`), as it is wherever the app mails |
| `registration` | `bool` | `true` | One the app does not know may make themselves an account, by registering or by signing in through GitHub or Google for the first time. With `false` the sign-in form offers no `register`, and each is refused (`this app makes no new accounts: ask whoever runs it for one`): the accounts are the ones there are |
| `github_id`, `github_secret` | `Secret` | The variables `SSO_GITHUB_CLIENT_ID` and `SSO_GITHUB_CLIENT_SECRET` | A GitHub OAuth app's client ID and secret, below |
| `github`, `github_api` | `str` | `https://github.com`, `https://api.github.com` | Where GitHub is, and its API: others for GitHub Enterprise |
| `google_id`, `google_secret` | `Secret` | The variables `SSO_GOOGLE_CLIENT_ID` and `SSO_GOOGLE_CLIENT_SECRET` | A Google OAuth client's ID and secret, below |
| `google`, `google_api` | `str` | `https://accounts.google.com`, `https://oauth2.googleapis.com` | Where Google signs a caller in, and where its tokens are had |
| `origin` | `str` | `""` | Where callers reach the app (`https://example.org`): what another service sends them back to, and what a mailed link names. Without it, nothing is mailed and Google is not offered |

Accounts are one server's: the file is, and so is the key that signs a sign-in through GitHub or
Google.
All of the above but the file is the library `accountbook`'s, which a plugin that keeps accounts
where several servers reach them is built on
([Plugins](plugins.md#what-a-plugin-imports)): such a plugin is given `auth`'s settings as this one
is, and has `rounds`, `username`, `username_rule` and the limits too.

#### Signing in through GitHub

Where the program runs with a GitHub OAuth app's client ID and secret, the plugin offers a third
action, `github`, and a page's `sign_in()` shows it as `Continue with GitHub`. There is no code of
the project's:

```sh
SSO_GITHUB_CLIENT_ID=<id> SSO_GITHUB_CLIENT_SECRET=<secret> dist/api-linux-x86_64
```

- **The OAuth app's callback** is `<the app's address>/__jac/auth/github`. With `origin` set, the
  plugin names that address to GitHub itself, which an OAuth app registered at the site's root
  allows. Without it, GitHub sends callers to the callback the OAuth app registers.
- **The account** is GitHub's user: its user ID is `github:<GitHub's ID for the user>`, which
  does not change when they rename themselves, and the session's `name` is their login there.
  It is not the account of a username that happens to be the same.
- **The caller who left is the one signed in.** The page keeps a verifier, GitHub is given its
  hash as the caller leaves and the verifier when they are back (PKCE), and the `state` they
  carry is signed over it and lasts 10 minutes. A link to the way back, opened in another
  browser, signs no one in (`this sign-in was not begun here: try again`).
- **Attempts are limited** to 30 in each 15 minutes from one client address, by the settings
  that limit sign-ins by password (`login_per_client`, `limit_seconds`).
- Neither value is written in `jac.toml` or kept in the program
  ([Plugins](plugins.md#secrets)). `JAC_AUTH_GITHUB_ID` and `JAC_AUTH_GITHUB_SECRET`, when set,
  are read in their place.

#### Signing in through Google

Where the program runs with a Google OAuth client's ID and secret, and `origin` says where the app
is reached, the plugin offers the action `google`, which `sign_in()` shows as
`Continue with Google`:

```sh
SSO_GOOGLE_CLIENT_ID=<id> SSO_GOOGLE_CLIENT_SECRET=<secret> JAC_AUTH_ORIGIN=https://example.org \
    dist/api-linux-x86_64
```

- **The client's redirect URI** is `<origin>/__jac/auth/google`, which Google is told and holds to
  the ones the client registers. Google has no callback of its own to fall back on, so with no
  `origin` it is not offered.
- **The account** is the Google account: its user ID is `google:<Google's ID for the person>`,
  which stays when they change their address, and the session's `name` is their address. It is
  not the account of a username, nor one GitHub vouches for, with the same address: nothing joins
  accounts by their address.
- **The caller who left is the one signed in,** as with GitHub: a verifier the page keeps, its
  hash given to Google (PKCE), and a `state` signed over it that lasts 10 minutes.
- **Who they are is the ID token** Google's token endpoint gives for the code: read straight from
  Google over TLS, which stands for its signature, and held to this client, to Google as its
  issuer and to its time.
- **Attempts are limited** to 30 in each 15 minutes from one client address, by the settings
  that limit sign-ins by password (`login_per_client`, `limit_seconds`).

A sign-in through a service this plugin does not offer is another auth plugin, again with no code
in the project.

### The mail an app sends

What sends an app's mail is the project's `mail` plugin ([Plugins](plugins.md)). No source names
it: the `auth` plugin mails its links through it. The standard one, `smtp`, hands each letter to
an SMTP server, which every provider of mail runs:

```sh
JAC_MAIL_HOST=smtp.example.org JAC_MAIL_SENDER='Example <no-reply@example.org>' \
    JAC_MAIL_USER=apikey SMTP_PASSWORD=<password> JAC_AUTH_ORIGIN=https://example.org \
    dist/api-linux-x86_64
```

| Setting | Type | Default | Meaning |
|---|---|---|---|
| `host` | `str` | `""` | The SMTP server. With none, the app sends no mail |
| `port` | `int` | `587` | Its port |
| `sender` | `str` | `""` | Whom the mail is from, as its `From` says. With no one, the app sends no mail |
| `user` | `str` | `""` | Whom the server knows the app as, `""` for one that asks no one |
| `password` | `Secret` | The variable `SMTP_PASSWORD` | Their password |
| `starttls` | `bool` | `true` | Whether the connection is made private (STARTTLS) before anything is said on it: false only where the mail crosses no network to the server |

- **A letter is one connection,** and one the server does not take is not tried again. The app
  says why on its standard error, and the caller is told nothing different: a person who gets no
  mail asks for another link.
- **A letter is plain text,** two lines and the link, in the accounts plugin's own words.

## Limits: @limit

`@limit(uses, per=seconds)` before an endpoint lets each caller call it `uses` times in each `per`
seconds. A call past that is refused: 429 `rejected`, saying how long to wait, with a
`Retry-After` header.

```jac
@limit(5, per=900.0)
def:pub post(text: str) -> str {
    return "posted " + text;
}
```

- A signed-in caller's calls are counted for them, and a caller no one knows by the address they
  call from ([below](#the-address-a-caller-calls-from)).
- The program's own calls, and those of the deployment's other apps, are not counted.
- A function's route (`@restspec`) is counted with its endpoint.

### The address a caller calls from

A request's client is the address its connection came from. Behind a gateway that is the
gateway's, for every caller, and what is counted by client is then counted for everyone together:
the sign-in attempts of the `accounts` plugin, and a `@limit` for a caller no one knows.

The `http` transport is told the gateway in front of it by the one header that gateway writes each
request's client into, in `[transport.http]`:

```toml
[transport.http]
client_header = "x-envoy-external-address"
```

or `JAC_TRANSPORT_CLIENT_HEADER` where the program runs. A request's client is then the address
that header holds. A request that carries none, or more than one address under it, is its
connection's: the probe of whatever runs the program is such a request.

- **Name a header only the gateway can set:** one it writes over whatever a caller sent under that
  name. An Envoy that takes a connection's address for its client
  (`use_remote_address`) writes `x-envoy-external-address` so. `X-Forwarded-For` and `Forwarded`
  are not such headers: a caller writes what they like at their head, and each proxy on the way
  adds to them.
- **Name one only where nothing but the gateway reaches the server.** Whoever else reaches it says
  what client they like.

`consume_limit(scope, actor, limit, seconds)` counts something that is no endpoint's caller: it
returns 0 while `actor` is within `limit` uses of `scope` in `seconds`, else the seconds to wait.

```jac
import from stdjac { consume_limit }

with entry {
    print([consume_limit("mail", "amy", 2, 60) for i in range(3)]);
}
```

```output
[0, 0, 60]
```

What counts is the project's `limits` plugin. The standard one, `memory_limits`, counts in the
program's memory: two instances of an app count apart.

## A path of its own: @restspec

`@restspec` serves a function at a path the project chooses, beside its `/__jac/call/` URL.

```jac
@restspec(method=HTTPMethod.GET, path="/robots.txt", envelope=False)
def:pub robots -> str {
    return "User-agent: *";
}

@restspec(method=HTTPMethod.GET, path="/status")
def:pub status -> dict[str, int] {
    return {"up": 1};
}
```

```sh
curl http://127.0.0.1:8000/robots.txt    # User-agent: *
curl http://127.0.0.1:8000/status        # {"ok": true, "data": {"up": 1}}
```

A page is such a function, of a server that has no browser space, that returns
[`Markup`](components.md#jsx-in-a-native-space-markup): its result is the HTML, sent as
`text/html; charset=utf-8` with no envelope, and `headers` keeps it out of another site's frame.

<!-- example: not checked: it is one function of a served app -->
```jac
@restspec(
    method=HTTPMethod.GET,
    path="/about",
    headers={"Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'"}
)
def:pub about -> Markup {
    return <html><head><title>About</title></head><body><p>A page of this app.</p></body></html>;
}
```

`@restspec(method, path, produces=None, envelope=None, headers=None)` is a
[decorator](../language/decorators.md): it records the route on the function as the program
compiles, and nothing is registered as the module starts.

| Argument | Meaning |
|---|---|
| `method` | `HTTPMethod.GET`, `POST`, `PUT`, `PATCH` or `DELETE`, its five members: another is E1030. One path may have a function for each method. A request with a method the path has no function for is answered as one no route takes: a served page's file where a page is served at that path, else 404. |
| `path` | Absolute: one that does not start with `/` does not compile. A segment written `{name}` takes that segment of a request's path, which is the parameter `name`'s value: `/orders/{id}` answers `/orders/42` |
| `envelope` | `True`: the reply is the JSON envelope. `False`: the body is the function's result, which must be a `str` or a `Markup`. Left out, `False` for a function declared to return `Markup` and `True` for any other |
| `produces` | The `Content-Type` of an unenveloped body. Left out, `text/html; charset=utf-8` for a function declared to return `Markup` and `text/plain` for any other |
| `headers` | Headers an unenveloped body is sent with, a dict written at the decorator: what a page says of where it may be shown and what it may load (`Content-Security-Policy`, `X-Frame-Options`, `Cache-Control`). A refusal and a failure are the JSON envelope, sent with none of them |

Its access tag guards the route as it guards its endpoint: `:pub` for anyone, `:prot` for a
signed-in caller (401 otherwise), untagged for requests with the deployment's key (403 otherwise).

A function with parameters is given them by the request: by name, from the query string, then
from the fields of a JSON object sent as the body, which give a name the query gives too. A name
the query gives twice takes its last value. A function of no parameters reads neither: its query
and its body are not looked at.

```jac
@restspec(method=HTTPMethod.GET, path="/add")
def:pub add(a: int, b: int = 10) -> int {
    return a + b;
}

@restspec(method=HTTPMethod.POST, path="/repeat")
def:pub repeat(text: str, times: int = 1) -> str {
    return text * times;
}
```

```sh
curl 'http://127.0.0.1:8000/add?a=2&b=3'                    # {"ok": true, "data": 5}
curl 'http://127.0.0.1:8000/add?a=2'                        # {"ok": true, "data": 12}
curl -X POST -d '{"text": "ab", "times": 3}' http://127.0.0.1:8000/repeat
                                                            # {"ok": true, "data": "ababab"}
curl 'http://127.0.0.1:8000/add?b=3'                        # 400: add: missing field 'a'
```

- **A query's value is a parameter's as it is written** where the parameter is a `str`, and the
  JSON it reads as otherwise (`?a=2` is the int 2, `?tags=["x"]` a list); a value that reads as no
  JSON is given as written, for its parameter's type to refuse.
- **A name in the query that is no parameter's is not read,** so a link's own (`?ref=`,
  `?utm_source=`) reaches a route as it reaches a page. A body's field that is no parameter's, a
  parameter with no default that is given no value, and a value of the wrong type are each 400,
  with the JSON envelope, as an endpoint's are.
- **A segment of the path written `{name}`** gives the parameter `name` that segment of the
  request's path, decoded (`%20` is a space), by the rule a query's value is given by; it is the
  value whatever the query or the body says of the name. Each `{name}` is a parameter of the
  function, or the program does not compile (E0109). A segment matches one that is not empty, so
  `/orders/{id}` answers neither `/orders/` nor `/orders/4/2`, and a path written without one is
  matched first: `/items/special` beside `/items/{n}` answers `/items/special` itself. Two paths
  with segments that could both match one request are refused
  ([below](#a-path-with-parts-that-vary)). A `{` or `}` that is not a whole segment, `{name}` or
  `{name...}`, or a name given twice, does not compile (E0109).
- **What a segment gives is the caller's:** `%2F` decodes to a `/` inside the value and `..` is a
  value like any, so a value used as a file's name is checked first. A parameter that is not a
  `str`, `str | None` among them, is given the JSON the segment reads as (`null` is `None`). A
  route's path is matched before a page's files, so `GET /{slug}` answers `/robots.txt` too.
- **A body that is not a JSON object** is 400, `the request is not JSON` or `the request is not a
  JSON object`, after the access tag is checked.
- **A `File` is given as its fields,** and is looked up and held to the function's `@accepts` as one
  given to an endpoint is ([Files](files.md#what-an-endpoint-accepts)). Its bytes are sent for an
  endpoint. An untagged function that no other space is wired to is none, so its route takes a
  file the app already keeps.

Its arguments are checked as the program compiles: a missing `method` is E1050, an `envelope`
that is not a `bool` is E1053, an unknown keyword is E1052, and a path that does not start with
`/` is E0109. So is a parameter whose type is not
[sendable](crossings.md#what-crosses-and-in-what-form), such as an `any`: the message names the
parameter, and a `:pub` or `:prot` function is E1308 too. It decorates a function: on a walker or
a class it is E1247. Each but E1308 is reported at the `@restspec` that is wrong, with the line of
stdjac that refused it as the report's frame.

### A path with parts that vary

A part of the path written `{name}` takes any one part of a request's path, as
[above](#a-path-of-its-own-restspec), and one written `{name...}`, the last, takes the rest of it,
slashes and all. Each is the value of the parameter of that name, decoded of what a URL writes
with `%`:

```jac
@restspec(method=HTTPMethod.GET, path="/docs/{version}/{page...}", envelope=False)
def:pub doc(version: str, page: str) -> str {
    return f"{page} of {version}";
}
```

```sh
curl http://127.0.0.1:8000/docs/v2/apps/server.md   # apps/server.md of v2
```

- **A fixed path is answered before one that varies:** `/docs/latest` is the function at that
  path, whatever `/docs/{version}` says.
- **Two paths that vary and could both answer one request are refused** as the program compiles
  (E0109, naming both): `/docs/{version}` and `/{area}/latest` both answer `/docs/latest`. One
  that has a fixed part where the other's varies is told apart only by being fixed, so give each
  a part of its own. Functions for different methods do not meet: `GET /orders/{id}` and
  `DELETE /orders/{id}` are two routes of one path.
- `{name...}` takes the rest only after the slash before it: `/docs/v2/` gives `page` `""`, and
  `/docs/v2` is no match.
- A part is a whole part (`/a-{x}` is E0109), and each has a parameter of its name.

### The request, and a whole reply

A function at a path may take the request and answer a whole reply, stdjac's `Request` and
`Response` (`import from stdjac { Request, Response }`), which a transport carries
([stdjac](stdjac.md#transport)):

<!-- example: not checked: it is one function of a served app -->
```jac
import from stdjac { Request, Response }

@restspec(method=HTTPMethod.POST, path="/hello")
def:pub hello(asked: Request) -> Response {
    return Response(
        status=303,
        ctype="text/plain",
        headers={"Location": "/", "Set-Cookie": "seen=1; HttpOnly; Secure; SameSite=Lax"},
    );
}
```

- **`Request`** is the method, the `path`, the `query` as written after `?`, the `headers` by
  their names in lowercase, the `body` as bytes, and the `client` it came from. A cookie is its
  `cookie` header.
- **`Response`** is the `status`, the `ctype`, the `headers` and the `body`, sent as they are: a
  redirect is a status and a `Location`, a cookie a `Set-Cookie`. `headers=` of `@restspec` is not
  added to it.
- **A reply sent as it is made** is a `Response` whose `events` is an iterator of bytes: the
  reply is `text/event-stream` with the `status` and `headers` given, and each piece is sent as
  the iterator makes it, as it is, so the function writes the events' own lines (`data: ...` and
  a blank line). The pieces are made within the call, as a [stream's](#streams) items are: what
  making them changes in the graph is written when they end, and a client that goes closes the
  iterator where it paused.

<!-- example: not checked: it is one function of a served app -->
```jac
import from stdjac { Request, Response }

def counted(upto: int) -> Iterator[bytes] {
    for n in range(upto) {
        yield f"data: {n}\n\n".encode();
    }
}

@restspec(method=HTTPMethod.POST, path="/count")
def:pub count(asked: Request) -> Response {
    return Response(ctype="text/event-stream", events=counted(int(asked.body.decode())));
}
```
- **Beside the request, such a function takes each part of its path that varies,** as a `str` of
  that part's name, and nothing else (E0109): the query and the body are the request's, for the
  function to read.
- **Such a function is served at its path alone,** not at `/__jac/call/`: what it takes and gives
  crosses no wire. The built app's list of what can be called and its OpenAPI document leave it
  out, as they leave out every path of `@restspec`'s.
- **Its access tag and `@limit` mean what they mean for any endpoint:** `:prot` is 401 with no
  signed-in caller, before the function runs; `root` is the caller's; an untagged one answers only
  the deployment's key; `@limit` counts its calls by the caller, or else by the client.

A path is served by a transport that serves paths, as the standard one, `http`, does. Under one
that carries calls between apps and nothing else, a program with a `@restspec` function (or a
page of the project's) does not start:

```text
api can't start with the transport it was given: it serves `svc.robots` at /robots.txt, and that transport carries calls and serves no paths. Bind one that serves them in jac.toml's [transport], or pick it where the program runs with JAC_TRANSPORT.
```

The pages a library brings, stdjac's sign-in pages among them, are not the project's to ask for,
and do not stop it: under such a transport they are not reached, as the auth's own routes are not.

## Scheduled functions: @schedule

`@schedule` has a server run a function every so many seconds.

```jac
glob beats: int = 0;

@schedule(interval=60.0)
def heartbeat {
    beats += 1;
}

def:pub beat_count -> int {
    return beats;
}
```

- The function takes no parameters and returns nothing. An `async def` is run to its end.
- It runs every `interval` seconds, the first time as the server starts. `interval` is a
  compile-time value.
- A scheduled function runs for no caller: `root` raises there, and `root.shared` and `allroots()`
  are what it has. What it changes in the graph is kept.
- One that raises is reported on the server's output, and runs again at its next turn.
- `JAC_TICKS_OFF` turns scheduled functions off where the server runs: `all`, or names separated
  by commas. A scheduled function's name is its module's and its own (`svc.heartbeat`), or its own
  alone.
- A program with an `entry` runs its scheduled functions once it calls `serve()`, and never if it
  does not.

The project's `schedule` plugin supplies timers to the listening loop. The standard
plugin, `loop_schedule`, checks which functions are due every 0.25 seconds. It uses a
monotonic clock, so a change to the system clock does not shift the schedule. A slow
function delays the next check. Missed intervals do not queue extra calls.

## Jobs: @job

A **job** runs work apart from the server and its graph. Use one for long computations
that need their own process. `@job` marks the function, `flow` starts it, and `wait` takes its result
([Tasks](../language/async.md#tasks-flow-and-wait)).

<!-- example: not checked: a job is declared in a module other than the one a program starts at -->
```jac
@job
def double(n: int, note: JobNote) -> int {
    note("working", "on " + str(n));
    return n * 2;
}

glob running: list[Job[int]] = [];

def:pub doubled(n: int) -> str {
    if not running {
        running.append(flow double(n));
    }
    j = running[0];
    if not j.done() {
        return "running";
    }
    running.clear();
    return str(wait j) + " " + str(j.notes());
}
```

Calling `doubled` with `{"args": {"n": 21}}` answers `"running"` until the job has finished, then
`"42 [('working', 'on 21')]"`.

- **A job's function** takes two parameters: its input, and a `JobNote`, `note(phase, text)`, which
  it calls to say how it is getting on. Any other shape does not compile (E0109).
- **`flow f(x)`** of a job starts it on its input and gives a `Job[R]` at once, `R` the function's
  result type. The input and the result cross to where the job runs and back as
  [a crossing's values do](crossings.md).
- **`j.done()`** is whether it has ended, without waiting. **`j.notes()`** gives the notes made
  since it was last called.
- **`wait j`** waits for the job and gives its result. A job that failed raises `JobFailed`, from
  `stdjac`, with what it failed with.
- A job does not see the server's graph and does not change it. It returns what the server should
  keep.
- A job of the module a program starts at cannot be started (E5090): put it in a module of its
  own.
- **A job is its own space's to start.** It is no endpoint: one tagged `:pub` or `:prot`, or
  wired to a module of another space, is E2223. What another space or a caller wants of a job, a
  function of the job's space gives them, as `doubled` does above.

What runs a job is the project's `jobs` plugin. The standard one, `process_jobs`, runs each in a
copy of the program.

## Pages of other origins

A page calls the app that serves it at its own origin, and needs nothing more
([Crossings](crossings.md#a-pages-calls-go-through-its-app)). A page served from another origin (another
host, another port: a page's own dev server, a phone app's bundle, a site elsewhere) is let read
the app's replies by its browser only where the app's `http` transport lists that origin, in
`[transport.http]`:

```toml
[transport.http]
origins = "https://notes.example.com, http://localhost:5173"
```

or `JAC_TRANSPORT_ORIGINS` where the program runs.

- **An origin is `scheme://host[:port]`,** as the browser sends it in `Origin`: no path and no
  `/` at its end, the port only where it is not the scheme's own. It is compared exactly. The
  origins are separated by commas or spaces, and `*` among them is every origin.
- **A reply to a request from a listed origin names it,** in `Access-Control-Allow-Origin`: a
  call's, a stream's and a file's alike. With the setting, every reply says `Vary: Origin`.
- **The transport answers a listed origin's preflight itself:** 204, allowing the methods a
  function's path may have (`GET, HEAD, POST, PUT, PATCH, DELETE`), the headers a page's runtime
  sends (`Authorization`, `Content-Type`) and any other the browser asks for, for two hours.
- **A page sends its session in `Authorization`, never in a cookie,** so the app allows no
  credentials, and a listed origin's page can send nothing that a program calling the app could
  not.
- **A request from an origin not listed is answered as any is,** with no header that lets its
  browser read the reply, which the browser then refuses its page. A program that calls the app
  sends no origin, and nothing here concerns it.
- With no setting, as with an empty one, the transport sends none of these headers and answers
  no preflight.

## What the server will and will not read

| Limit | Value |
|---|---|
| Calls at once | 256, each on a thread of its own; a call past that waits for one ([Calls at once](#calls-at-once)) |
| A request's head | 1 MiB (431 past it) |
| A request's body | 16 MiB (413 past it), read by its `Content-Length`; a chunked body is 411 |
| `Content-Length` that is not a number, or is negative | 400 |
| `Transfer-Encoding` other than `chunked` | 501 |
| A first line that is not HTTP | 400 |
| Open connections with a request still to come | 512; past that the one open longest is closed |
| Time to send a request | 60 seconds |
| A stream's silence | 15 seconds, then the comment `: still here` |
| A call not yet answered | Each 15 seconds, an interim reply (`HTTP/1.1 100 Continue`), which a client passes over: its caller waits as long as the call takes, and gives up only on a server that says nothing. A client that asked with HTTP/1.0 is sent none |

Each reply closes its connection. Nothing a client sends ends the server: a request it will not
read is answered with the status that says why, idle connections past the 512 it keeps are closed
while it goes on answering, and its memory does not grow with the calls it serves.

For TLS, compression and many connections at once, put the server behind a reverse proxy.

## Environment variables

| Variable | Read by | Meaning |
|---|---|---|
| `JAC_<APP>_LISTEN` | A serving app | The address to listen on, `host:port`. Default `127.0.0.1:8000`. |
| `JAC_<APP>_DATA` | A serving app | Where its standard plugins keep its graph, accounts and jobs ([An app's data](data.md)) |
| `JAC_FRESH` | A serving app | `1`: start with no data ([An app's data](data.md)) |
| `JAC_<APP>_ARRANGEMENT` | An app whose artifact holds several arrangements | The arrangement it runs as ([Building apps](building.md#several-arrangements-in-one-artifact)) |
| `JAC_TICKS_OFF` | A serving app | Scheduled functions to skip: `all`, or their names |
| `JAC_<ABSTRACTION>`, `JAC_<ABSTRACTION>_<FIELD>` | A program | Which of its plugins it runs with, and a setting of that plugin or of its abstraction ([Plugins](plugins.md)) |
| `JAC_DEPLOY_KEY` | Servers and callers | The deployment's key ([Crossings](crossings.md)) |
| `JAC_REMOTE_<SPACE>` | A caller | Where a space it does not run is |
| `JAC_REMOTE_TOKEN` | A native or cpython caller | The session it calls as |

`<APP>` and `<SPACE>` are the names uppercased, with every character that is not a letter or a
digit made `_`: the app `my-site` reads `JAC_MY_SITE_LISTEN`.
