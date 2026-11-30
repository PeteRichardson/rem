# rem

A to-do system for macOS that sorts items into an Eisenhower grid. Items can have sub-items
and tags. `rem` is the command-line tool. It keeps the short forms of
[`t`](https://github.com/PeteRichardson/t) and can print lists on a Zebra ZD620 label printer.

```
╭─ URGENT/IMPORTANT ──────┬─ NOT URGENT/IMPORTANT ───────╮
│    4e5 1 Pay rent       │    f40 4 Trip (0/1)          │
│                         │    df1 4   Book flight (0/1) │
│                         │    95b 4     Pick seats      │
├─ URGENT/NOT IMPORTANT ──┼─ NOT URGENT/NOT IMPORTANT ───┤
│                         │                              │
╰─────────────────────────┴──────────────────────────────╯
```

## Requirements

- macOS 15 or later, Swift 6
- An Apple Development certificate, to sign the CLI into the App Group
- For the Mac app: Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Build and install

```sh
make                 # build and sign
make test            # run the package tests
make test-app        # run the Mac app tests (the host app uses a test store)
make install         # link rem into ~/.local/bin
```

`make` signs with the first Apple Development identity in your keychain. To use a different one,
set `IDENTITY` to its name or SHA-1: `make IDENTITY="Apple Development: Your Name (XXXXXXXXXX)"`.

## Use

```sh
rem                          # show the grid
rem ui Call the bank #home   # add an item (priority "ui" = urgent, important)
rem add --parent f40 Pack    # add a sub-item
rem list                     # show items as a tree
rem c 9d2                    # complete
rem d 9d2                    # delete
rem m uni a28                # change priority
rem print f40                # print an item and its sub-items on the label printer
rem config quadrant do Now   # rename a quadrant (syncs to the app and all devices)
rem --help                   # all commands and priorities
```

Each item has a short hex ID. Any unique prefix of an ID is accepted.

Set `REM_STORE` to a file path to use a test store in place of the shared store.

## Mac app

```sh
make app             # make Rem.xcodeproj, then build Rem.app
make install-app     # copy Rem.app to /Applications
```

The app has a sidebar (All, Today, Done, the four quadrants and the tags), an outline with
sub-items, and an inspector. Drag a row onto another row to make it a sub-item, or use Tab and
Shift-Tab. To move the selected items to a quadrant, drag them onto the quadrant in the sidebar,
or push ⌘1 (DO) to ⌘4 (ELIMINATE). ⌃⌘↑ and ⌃⌘↓ raise and lower the rank. The Item menu and the
right-click menu of a row have the same commands. View ▸ Sort By sets the order of the outline:
Priority (quadrant, then rank; the default), Oldest First or Newest First. ⌃⌘S changes to the
next order, and the toolbar shows the current order. Done always shows the newest completed
items first. A menu bar item gives quick add and the open
DO items. The app syncs with iCloud.

The CLI is in the app at `Rem.app/Contents/Helpers/rem`. A change from the CLI shows in the open
app at once. Settings has the quadrant names, how the inspector opens in a new window (hidden,
shown, or as last time), the label printer address and the command that installs the CLI.
The quadrant names and the inspector setting sync to all devices. The CLI also reads the quadrant names.

The **Rem List** widget (medium, large and extra-large sizes, on the desktop or in Notification
Center) shows the open items in the same format as the printed label. Click a checkbox to
complete an item and its sub-items, the printer button to print the label (as `rem print`), or
an item to open it in the app. The **+** button opens the app with a new item.

The **Rem Quadrants** widget (large and extra-large sizes) shows the four quadrants as a 2×2
grid. The **+** button in a quadrant opens the app with a new item in that quadrant.

To move or reprioritize items from a widget, click the select button, then click the items.
Click a quadrant heading to move the selected items to that quadrant. The arrow buttons move
them up or down, and the H, N and L buttons set the rank. Click Done to stop.

A change from the app, the CLI or iCloud shows in the widget at
once while the app is open. A change that the widget makes reaches iCloud when the app opens.
To change the widget text size (Small, Medium or Large), open Rem Settings > Widget. This
setting is for this Mac only; it does not sync.

To try the app on a test store, start it with `REM_STORE` set. The app is sandboxed, so the file
must be in the App Group container:

```sh
REM_STORE="$HOME/Library/Group Containers/RFDDK5QUG8.com.peterichardson.rem.shared/Library/Application Support/Rem/test.store" \
    build/DerivedData/Build/Products/Release/Rem.app/Contents/MacOS/Rem
```

## License

MIT. See [LICENSE](LICENSE).
