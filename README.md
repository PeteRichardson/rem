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
- [LabelKit](https://github.com/PeteRichardson/LabelKit), checked out next to this
  repository (`../LabelKit`)
- An Apple Development certificate, to sign the CLI into the App Group

## Build and install

```sh
make                 # build and sign
make test            # run the tests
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
rem --help                   # all commands and priorities
```

Each item has a short hex ID. Any unique prefix of an ID is accepted.

Set `REM_STORE` to a file path to use a test store in place of the shared store.

## License

MIT. See [LICENSE](LICENSE).
