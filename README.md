<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/PeteRichardson/rem" alt="License"></a>
</p>

# rem

> _To-do items in an Eisenhower grid, from the terminal, the Mac app and the desktop widgets._

rem is a to-do system for macOS. It sorts each item into one of four quadrants (DO, PLAN,
DELEGATE, ELIMINATE). Items can have sub-items and tags. There are three ways to use the same
items: the `rem` command-line tool, the Rem Mac app, and two desktop widgets. All three use one
shared store, which syncs through iCloud. `rem` keeps the short forms of
[`t`](https://github.com/PeteRichardson/t), and it can print lists on a Zebra ZD620 label
printer. It is for one person who works on a Mac. It does not use Reminders.app: `rem import`
copies your open reminders one time.

<!-- 🖊 TODO: Set project status — delete the others:
> **Status:** Active development — commands and the store format can change.
> **Status:** Stable — breaking changes only on major versions.
> **Status:** Personal project — use at your own risk.
-->

---

## Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Build and install](#build-and-install)
- [Quick start](#quick-start)
- [CLI usage](#cli-usage)
- [Examples](#examples)
- [Mac app](#mac-app)
- [Widgets](#widgets)
- [iPhone app](#iphone-app)
- [Configuration](#configuration)
- [Known limitations](#known-limitations)
- [Contributing](#contributing)
- [License](#license)

---

## Features

- **Eisenhower grid** — each item is in one quadrant, with a rank (high, normal, low) in it.
  The `t` priorities (`ui`, `nui`, `uni`, `nuni`, or a digit 0–9) set both. A quadrant name
  that you set (for example `Urgent`) sets the quadrant with the normal rank; `Urgent+` and
  `Urgent-` set the high and low rank.
- **Sub-items and tags** — an item can have sub-items to any depth. A `#tag` in a title adds
  the tag.
- **Short IDs** — each item has a hex ID. Any unique prefix of 3 or more characters is
  accepted.
- **One store, three views** — a change from the CLI, the app, a widget or iCloud shows in the
  others.
- **Label printing** — `rem print` (and the app and the widget) prints an item and its open
  sub-items, a tag, a quadrant or the full grid on a ZD620.
- **Quadrant names that you set** — `rem config quadrant` or the app Settings. The names sync to
  all devices.
- **Due dates** — `today`, `tomorrow`, `+3d`, `fri` or `2026-12-01`, with an optional `HH:mm`.
- **Reminders import** — a one-time copy of open reminders. A second run skips the reminders
  that it imported before.

---

## Requirements

- macOS 15 or later, Swift 6
- An Apple Development certificate, to sign the CLI into the App Group
- For the Mac app: Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- For printing (optional): a Zebra ZD620 label printer on the network

<!-- 🖊 TODO: Confirm the minimum Xcode version (the project uses Swift 6.0 and the macOS 15 SDK). -->

---

## Build and install

```sh
git clone https://github.com/PeteRichardson/rem.git
cd rem
make                 # build and sign the CLI
make install         # link rem into ~/.local/bin
```

`make` signs with the first Apple Development identity in your keychain. To use a different one,
set `IDENTITY` to its name or SHA-1: `make IDENTITY="Apple Development: Your Name (XXXXXXXXXX)"`.

The Mac app:

```sh
make app             # make Rem.xcodeproj, then build Rem.app
make install-app     # copy Rem.app to /Applications and restart the widget daemon
```

The iPhone app:

```sh
make phone           # build the iPhone app for the simulator
make phone-device    # build the iPhone app for a device (then run it from Xcode, scheme RemPhone)
```

The Rem.app bundle includes the CLI at `Rem.app/Contents/Helpers/rem`. Settings in the app has
a command that installs this CLI. `rem install --to <folder>` links the binary into a different
folder (the default is `~/.local/bin`).

<!-- 🖊 TODO: The app uses iCloud (CloudKit) and an App Group with team ID RFDDK5QUG8. Say what
another developer must change (team, bundle IDs, container) to build and run it. -->

Check the install:

```sh
rem --version
```

---

## Quick start

```sh
rem ui Pay rent                      # add an item: priority "ui" = urgent, important
rem nui Trip                         # add an item in PLAN
rem add --parent 346 Book flight --tag travel
rem                                  # show the grid
```

```
╭─ URGENT/IMPORTANT ──────┬─ NOT URGENT/IMPORTANT ──────╮
│    50a 2 Pay rent       │    346 5 Trip (0/1)         │
│                         │    491 5   Book flight      │
├─ URGENT/NOT IMPORTANT ──┼─ NOT URGENT/NOT IMPORTANT ──┤
│                         │                             │
╰─────────────────────────┴─────────────────────────────╯
```

Each row shows the ID, the `t` priority digit and the title. `(0/1)` is the number of done
sub-items. Your IDs are different from these.

---

## CLI usage

`rem` with no command shows the grid.

| Command | Description |
|---------|-------------|
| `grid` (default) | Show the Eisenhower grid. |
| `list` | Show items as a tree. `--tag`, `--quadrant`, `--due overdue\|today\|week`, `--flat`, `--done`, `--json`. |
| `add <title>` | Add an item. `--pri`, `--parent`, `--tag` (more than one is OK), `--due`, `--notes`. |
| `edit <id>` | Change the title, notes or due date. `--title`, `--notes`, `--due`, `--no-due`. |
| `move <id>` | Move an item. `--parent <id>`, `--top`, `--before <id>`, `--after <id>`. |
| `pri <priority> <id>…` | Change the quadrant and rank. |
| `tag <id> +a -b c` | Add (`+a`, or `c` with no sign) and remove (`-b`) tags. |
| `tags` | Show all tags, with the number of open items. `--items` shows the items. |
| `done <id>…` | Complete items. `--with-children` also completes the open sub-items. |
| `undone <id>…` | Open completed items again. |
| `delete <id>…` | Delete items and their sub-items. An item with sub-items needs a yes, or `-y`. |
| `print [<id>…]` | Print labels. `--tag`, `--tags`, `--quadrant`, `--preview` (iTerm2), `--zpl`, `--host`, `--port`. |
| `import` | Copy open reminders from Reminders.app. `--list`, `--list-as-tag`, `--dry-run`. |
| `config quadrant [<q>] [<title>]` | Show or change a quadrant's title. `--heading`, `--action`, `--reset`, `--reset-title`, `--reset-heading`, `--reset-action`. |
| `install` | Link this binary into a folder on your PATH. `--to`. |

`t` short forms: `rem <priority> <title>` adds, `rem c <id>…` completes, `rem d <id>…` deletes,
`rem m <priority> <id>…` changes the priority, and `rem h` shows help. The short forms show the
grid after the change.

Priorities:

| Quadrant | Meaning | High | Normal | Low |
|----------|---------|------|--------|-----|
| DO | urgent, important | `uih` 1 | `ui` 2 | `uil` 3 |
| PLAN | not urgent, important | `nuih` 4 | `nui` 5 | `nuil` 6 |
| DELEGATE | urgent, not important | `unih` 7 | `uni` 8 | `unil` 9 |
| ELIMINATE | not urgent or important | | `nuni` 0 | |

A quadrant name is also a priority, case-insensitive: the title that you set (for example
`Urgent`), the default title (`DO`) or the raw name (`do`). It sets the normal rank, so
`rem m Urgent a28` is the same as `rem m ui a28`. A `+` or `-` after the name sets the high or
low rank: `rem m Urgent+ a28` is the same as `rem m uih a28`, and `rem Urgent- Call the bank`
adds an item with `uil`. ELIMINATE has one rank only, so it ignores the sign. A title cannot be
a `t` priority, a digit, a `rem` command (`list`, `m`, ...), or the name of another quadrant
with or without a sign.

A new top-level item with no priority goes in DELEGATE with the normal rank. A new sub-item goes
in the quadrant of its parent.

`rem help <command>` shows all the options of a command.

---

## Examples

```sh
rem list --tag travel                # the items with the tag travel, as a tree
rem list --due today --flat          # what is due today, one line each
rem m uni 50a                        # move 50a to DELEGATE
rem tag 491 +booked -travel          # change the tags
rem edit 491 --due "fri 09:00"       # set a due date with a time
rem c 491                            # complete it, then show the grid
rem print 346                        # print Trip and its open sub-items on the label printer
rem print --quadrant do --preview    # see the DO label in iTerm2, do not print
rem import --list-as-tag --dry-run   # see what the Reminders import will add
rem config quadrant do Now           # rename DO on all devices
```

---

## Mac app

<!-- 🖊 TODO: Add a screenshot of the main window (sidebar, outline, inspector):
<p align="center">
  <img src="docs/images/app.png" alt="Rem Mac app" width="800">
</p>
-->

The app has a sidebar (All, Today, Done, the four quadrants and the tags), an outline with
sub-items, and an inspector. Drag a row onto another row to make it a sub-item. To move the
selected items to a quadrant, drag them onto the quadrant in the sidebar. View ▸ Sort By sets
the order of the outline: Priority (quadrant, then rank; the default), Oldest First or Newest
First. The toolbar shows the current order. Done always shows the newest completed items first.

In the Priority order, the outline has a section for each quadrant, also when it is empty, and a
Completed section at the end for the completed top-level items. Drag a row between the rows of a
section to change its priority:

- At the top of a section, the item gets the high rank. At the bottom, it gets the low rank.
- In the middle of another section, it gets the normal rank.
- In the middle of its own section, it gets the rank of the row above, so it stays where you
  drop it.

Sub-items always show in the order you put them in, also when they are completed: you do them in
order. Drag a sub-item between its siblings to change that order; its priority does not change.

The Item menu and the right-click menu of a row have the same commands. A menu bar item gives
quick add and the open DO items. A change from the CLI shows in the open app at once.

| Keys | Action |
|------|--------|
| ⌘N | New item |
| ⇧⌘N | New sub-item |
| ⌘↩ | Complete the selected items |
| ⌘] or Tab | Indent (make a sub-item of the item above) |
| ⌘[ or ⇧Tab | Outdent |
| ⌥⌘↑ / ⌥⌘↓ | Move up / down |
| ⌘1 – ⌘4 | Move to DO, PLAN, DELEGATE, ELIMINATE |
| ⌃⌘↑ / ⌃⌘↓ | Raise / lower the rank |
| ⌘⌫ | Delete |
| ⌥⌘I | Show or hide the inspector |
| ⌃⌘S | Next sort order |
| ⌘P | Print labels for the current view |
| ⌃⌘P | Print labels for the selected items |

---

## Widgets

The **Rem List** widget (medium, large and extra-large sizes, on the desktop or in Notification
Center) shows the open items in the same format as the printed label. Click a checkbox to
complete an item and its sub-items, the printer button to print the label (as `rem print`), or
an item to open it in the app. The **+** button opens the app with a new item.

The **Rem Quadrants** widget (large and extra-large sizes) shows the four quadrants as a 2×2
grid. The **+** button in a quadrant opens the app with a new item in that quadrant.

To move or reprioritize items from a widget, click the select button, then click the items.
Click a quadrant heading to move the selected items to that quadrant. The arrow buttons move
them up or down, and the H, N and L buttons set the rank. Click Done to stop.

---

## iPhone app

The iPhone app (iOS 18 or later) syncs the same iCloud store as the Mac app. It shows the open
items and the items completed today. In the Priority order, each quadrant is a section, also
when it is empty, and the completed items are in a Completed section at the end.

| Action | How |
| --- | --- |
| Add | Tap **+** at the bottom. Type `#tag` in the title to add a tag, or start with a `t` priority or a quadrant title that you set (`ui Call the bank`, `Urgent Call the bank`). The built-in names (`do`, `PLAN`, ...) stay in the title. |
| Complete | Tap the circle, or swipe the row right. |
| Delete | Swipe the row left and tap **Delete**. |
| Change the priority | Swipe the row left and tap **Priority**, touch and hold the row, or tap the row and use the pickers. |
| Move | Touch and hold the row, then drag it to a place in a quadrant section. The rules are the same as on the Mac. |
| Sort | Tap **⋯ ▸ Sort By**. Each device keeps its own order. |
| Edit | Tap the row: title, notes, quadrant, rank and due date. |
| Undo | Shake the iPhone. |

An item with open sub-items asks before it completes them, and an item with sub-items asks
before it deletes them.

---

## Configuration

### App Settings

| Setting | Effect | Syncs |
|---------|--------|-------|
| Quadrant names | The title, the heading (grid and labels) and the action text (outline) of each quadrant. Also `rem config quadrant`. | All devices |
| Inspector in a new window | Hidden, shown, or as last time. | All devices |
| Label printer | Host and port of the ZD620. The CLI reads them too. | This Mac |
| Widget text size | Small, Medium or Large. | This Mac |

### Environment variables

| Variable | Used by | Effect |
|----------|---------|--------|
| `REM_STORE` | CLI, app | A path to a test store, in place of the shared store. |
| `LABELKIT_PRINTER_HOST` | CLI | The printer host, when `--host` is not given. |
| `LABELKIT_PRINTER_PORT` | CLI | The printer port, when `--port` is not given. |
| `NO_COLOR` | CLI | No color in the output. |
| `COLUMNS` | CLI | The width of the grid. |

The printer address comes from `--host`/`--port`, else the environment variables, else the app
Settings, else the LabelKit default.

The app is sandboxed, so a test store for the app must be in the App Group container:

```sh
REM_STORE="$HOME/Library/Group Containers/RFDDK5QUG8.com.peterichardson.rem.shared/Library/Application Support/Rem/test.store" \
    build/DerivedData/Build/Products/Release/Rem.app/Contents/MacOS/Rem
```

---

## Known limitations

- **The CLI and the widgets are macOS only.** They need macOS 15 or later.
- **The iPhone app is a first version.** It has no filters (Today, Done, tags), no sub-item
  entry, no widgets and no app icon. There is no iPad layout and no Watch app.
- **One printer model.** Printing supports only the Zebra ZD620, through LabelKit.
- **Reminders import is flat.** EventKit does not show sub-tasks or tags from Reminders.app, so
  they come in as flat items with no tags.
- **Widget changes sync late.** A change that a widget makes reaches iCloud only when the app
  opens.
- **Signing is necessary.** The CLI must be signed with an Apple Development identity to open
  the shared store without a prompt.

<!-- 🖊 TODO: Review and expand. -->

---

## Contributing

```sh
make test            # the package tests (RemCore, RemPrint)
make test-app        # the Mac app tests (the host app uses a test store)
make test-phone      # the iPhone UI tests in the simulator (each test uses a new test store)
```

<!-- 🖊 TODO: Say if you accept outside contributions, and how (issues first, PRs). -->

---

## License

MIT. See [LICENSE](LICENSE).
