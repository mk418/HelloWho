# HelloWho

Find people and see who's online in WoW Classic Era, past the 50-result limit of `/who`.

> **Heads up**: this is a personal work in progress. I build and evolve it as I play using it, so features land when I need them and design choices reflect my play style.

## Getting started

1. Drop `HelloWho` into `Interface/AddOns`.
2. Type `/hwho` and press **Scan**. Keep pressing **Scan next** until the scan is done.
3. `ALT-O` does the same as the Scan button, also while the window is closed. Change it under *Key Bindings > AddOns > HelloWho*. If the key does nothing, bind it there yourself.

## Using it

- **Scan**: asks the server who's online. When an answer is full, HelloWho splits the question by class, level, race and, as a last resort, zone. Each press sends one query, and the server accepts one about every 5 seconds.
- **Search**: filters the people already seen as you type. Scan with something in the box and it scans for just that, which takes far fewer presses.
- **People**: click a column to sort. Click a person to whisper them, right-click for more.
- **Overview**: totals per class, level, zone and guild. Click one to narrow the search to it.

You can search for names, guilds, zones, classes, races and levels, in any combination: `priest 55-60`, `night elf 60`, `stormwind mage`, `55+`. The `/who` forms `n-`, `g-`, `z-`, `r-` and `c-` work too, such as `g-"My Guild"`.

## Commands

| Command | Effect |
| --- | --- |
| `/hwho` | Open or close the window |
| `/hwho <search>` | Open the window with a search |
| `/hwho reset` | Put the window back in the middle |

## Caveats

- Only works on Classic Era, no support for other game versions.
- The client only accepts a who query from a click or key press, so HelloWho can't scan by itself.
- `/who` only shows your own faction.
- The list shows who was seen in the last 15 minutes, so some may have logged off since. Nothing is kept between sessions.

## License

Released under the [MIT License](LICENSE).
