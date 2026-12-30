# HelloWho

Find people and see who's online in WoW Classic Era, past the 50-result limit of `/who`.

> **Heads up**: this is a personal work in progress. I build and evolve it as I play using it, so features land when I need them and design choices reflect my play style.

## Getting started

1. Drop `HelloWho` into `Interface/AddOns`.
2. Type `/hwho` and press **Scan**. Keep pressing **Scan next** until the scan is done.
3. `ALT-O` does the same as the Scan button, and opens the window if none is shown. Close the window during a scan and a small window shows how far it is, with its own Scan, Stop and Open buttons. Change it under *Key Bindings > AddOns > HelloWho*. If the key does nothing, bind it there yourself.

## Using it

- **Scan**: asks the server who's online. When an answer is full, HelloWho splits the question by class, level, race, letters in the name and, as a last resort, zone. Each press sends one query, and the server accepts one about every 5 seconds.
- **Search**: filters the people already seen as you type. Scan with something in the box and it scans for just that, which takes far fewer presses.
- **People**: click a column to sort. Click a person to whisper them, right-click for more.
- **Overview**: totals per class, level, zone and guild. Click one to narrow the search to it.

You can search for names, guilds, zones, classes, races and levels, in any combination: `priest 55-60`, `night elf 60`, `stormwind mage`, `55+`. The `/who` forms `n-`, `g-`, `z-`, `r-` and `c-` work too, such as `g-"My Guild"`.

### Forming a group

The **Group** view shows what your group has and needs next to who could join.

- **Choose a group**: pick a dungeon or raid to fill in the levels and roles, then change them as you like.
- **Roles**: HelloWho guesses everyone's role from their class. Click a member to change it. For raids it also lists the classes you don't have yet.
- **Who could join**: click Tanks, Healers or Damage. Scan then looks for just those classes and levels, and the search box narrows it further.
- **Asking**: click someone to put your message in the chat box, and press Enter to send it. Right-click to invite. The list keeps track of who you asked, who replied, who declined and who turned out to be in a group already.

### People you know

The **Known** view lists people you've whispered, invited or grouped with, and anyone you add details to. It's saved for good, and shows people of your faction on your realm and those connected to it. Click someone there, or pick *Notes and details* when you right-click them in another view, to add:

- a **note**, their **professions** and the **role** they play
- their **other characters**, when you find out about them
- that you **don't want to interact with them**. All their characters then get a red cross and go to the bottom of the Group view, and you get a warning in chat when one is in your group.

The search box also finds notes, professions and other characters: `enchanting` lists the enchanters you know, and in the People view the ones seen online.

## Commands

| Command | Effect |
| --- | --- |
| `/hwho` | Open or close the window |
| `/hwho <search>` | Open the window with a search |
| `/hwho note <name>` | Open someone's details, also if they weren't seen |
| `/hwho reset` | Put the window back in the middle |

## Caveats

- Only works on Classic Era, no support for other game versions.
- The client only accepts a who query from a click or key press, so HelloWho can't scan by itself.
- `/who` only shows your own faction.
- The list shows who was seen in the last hour, so some may have logged off since. Only people you know are kept between sessions.
- `/who` doesn't tell someone's role or whether they're in a group. Candidates are people whose class could do it. Anyone inside a dungeon, raid or battleground is greyed out.
- Who you asked for a group is cleared after 12 hours.
- `/who` only gives a name, so someone who renames or transfers becomes a new character. When a name turns up with a different class or race, your details stay under the old name.

## License

Released under the [MIT License](LICENSE).
