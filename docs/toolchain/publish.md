---
description: Sign in, build locally and publish apps, games, downloads and APIs. Manage optional hosting and automate releases.
keywords: neojac login, neojac publish, neojac hosting, hosting logs, domains, environment, API, Android, games, MCP
---
# Publishing

Run `neojac publish` in your project for a guided release. The publisher reads the apps and
spaces in `archwire.jac`, offers delivery options, and shows a summary before you confirm.
Desktop uses the same local builds and publishing service. [Share the project](community.md)
separately if you want people to remix it.

## Prepare the listing

Once signed in, use **Share** for project source or **Publish** for an app. Choose
**Ask agent** to prepare a prompt in your conversation. Review and send the prompt,
then choose **Refresh draft** to see the agent’s edits. The CLI and the
`platform_draft` tool in `neojac mcp --platform write` edit the same local draft.

```sh
neojac draft --title "Arena" --about "A multiplayer game starter"
neojac draft web --title "Arena Online" --notes "Added a practice mode"
neojac draft web --json
```

Omit the target for a project draft. Drafts are saved per account, project folder and app.
They can contain title, description, tags, cover path and release notes. Review visibility,
license, delivery options and terms in Desktop before releasing. You can close the panel
during a build and reopen it from the toolbar. Keep Desktop running until the release finishes.

## Signing in

Run `neojac login` and open the displayed link. Sign in or create an account, check the device
code and approve the request. Run `neojac account` to check the signed-in developer, platform
and sharing terms. Run `neojac account usage` to see storage used, your limit and the number of
active projects and apps. Use `neojac logout` to sign out on this device.

The default platform is `https://launch.neojac.dev`. You can pass an origin to `neojac login`
or set `NEOJAC_PLATFORM`. Use HTTPS outside loopback. Use a separate `NEOJAC_CONFIG_DIR` for
each automation profile. The session file `launch.json` in that directory is private.

For automation, pipe a password from your secret manager to
`neojac login --user NAME --password-stdin`. Add `--register` only for a new account.
Keep credentials out of command arguments and logs.

## Release from a script

`neojac publish targets --json` lists the project's default apps, spaces, build choices and Android
SDK availability. Substitute the names from your project. Review the sharing terms before using
`--agree`. Choose `instant` for direct access, `guest` for an app with a guest mode or `account`
when the app requires a sign-in. This describes the app to visitors. The app enforces its own access.

```sh
neojac publish game --as arena --access instant --browser --game \
  --build game_desktop:desktop:linux-x86_64 --agree
neojac publish cli --as my-tool --access instant --build cli:cli:linux-x86_64 --agree
neojac publish phone --as my-phone --access instant --build phone:mobile:android --agree
neojac publish web --as portfolio --access instant --url https://example.org --agree
```

Browser builds and downloads need no hosting spot. Android builds require the SDK. You can
attach a project file with `--file dist/app.apk`. Review signing before distribution.
For several downloads, separate build choices with commas. Use `--cover` for a project-relative
PNG, `--notes` for release notes, `--project creator/name@3` for source credit and `--unlisted`
for link-only access. Reusing a listing name publishes the next version at the same address.
Check the selected source version and all delivery options when replacing a release.

## Hosting

`neojac hosting` shows capacity and your status. `neojac hosting claim` reserves one spot or
joins the waitlist when full. A spot supports one hosted app. The developer's machine builds
the Linux server. The platform runs it and returns the app address.

```sh
neojac hosting claim
neojac publish web --as studio --access account --host --api \
  --build cli:cli:linux-x86_64,desktop:desktop:linux-x86_64 --connect hosted --agree
neojac hosting logs
neojac hosting env
neojac hosting domains
```

`--api` lists the server's public operations and OpenAPI document. `--connect hosted` points
the client builds at that server. To connect to your own backend, pass its origin instead.

Pipe a value into `neojac hosting env set NAME`. The server starts a new revision. Listing
environment settings shows names only. Remove a setting with `neojac hosting env remove NAME --yes`.
Connect a domain with `neojac hosting domains add app.example.com`. The first request
gives you two CNAME records. One points visitors to your app. The other proves you control
the name and allows certificate renewal. Add both records at your DNS provider, then repeat
the command when DNS has updated. Leave both records in place while you use the domain.
Remove it with `neojac hosting domains remove app.example.com --yes`.

On a local cluster, use a name like `studio.localhost`. Local aliases work without DNS setup.

Withdraw a running app with `neojac apps withdraw me/studio --yes`. Check `neojac hosting`
afterwards. Use `neojac hosting release --yes` to relinquish an unused spot or leave the queue.

## Automation

Add `--json` to a community command for a machine-readable result on standard output. Check
the exit status before using it. The [MCP server](code.md#neojacs-tools-for-an-agent) can also
expose these operations to an agent.
