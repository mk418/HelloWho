# HelloWho — Design Document

A who's-online helper for World of Warcraft Classic Era. Finding people comes first, also to form a group with, the overview second.

## Design philosophy

1. **One press, one query.** `SendWho` needs a click or key press. HelloWho never hooks other clicks or keys to get more of them.
2. **Never waste a press.** The button waits out the cooldown, and answers are never thrown away.
3. **Leave Blizzard's Social window alone.** It is only muted while one of our queries is in flight.
4. **Recent, not historical.** People drop out after an hour, long enough for a scan of a busy server, and the list is never saved. Only people the player dealt with or wrote something down about are, so the saved data stays small.
5. **No mass messages.** Asking is one person at a time, and the player presses Enter.

## How the server behaves

Measured on 1.15.9 on 2026-12-18, with 24 queries:

- An answer takes 0.2 to 0.3 seconds and lists at most 50 people. The reported total is capped as well.
- Queries up to 4.9 seconds after the last answered one were dropped without notice; from 5.0 seconds they were answered. A dropped query doesn't restart the wait.
- Nobody found does get an answer, so silence means dropped.
- Repeating a full query returned 45 of the same 50 people, so narrowing is the only way to see the rest.
- Level, class, race and zone filters are exact. `n-` matches any part of a name.

## Scanning

A full answer is split by class, then level (60 on its own, the rest in halves), then race, then letters in the name (a, e, i, o, u, y), then letter pairs, then zone. A few names have none of those letters; that gap is too small to warn about. A full letter is split into that letter followed by each letter of a to z, and each letter of a to z followed by it: 51 queries that together reach every name with that letter, except where its only neighbours are accented letters. Only zones where someone has been seen can be tried, so when a pair's answer is still full, the scan ends by naming that group as one where people may be missing. With more than one such group, the status line names the first and the chat lists them all.

An answer that isn't full is complete. Anyone known who fits its filter but isn't in it has left, and is removed. This only applies to filters on level, class and race.

## Small window

Closing the main window during a scan opens a small one with the status, the number found, and Scan, Stop and Open. It closes when the main window opens or the scan is stopped, and keeps the result after the scan until it's closed. The key scans in whichever window is shown, and opens the main window when neither is. It isn't closed by Escape, so it stays while playing.

## Groups

The Group view is the same search with two things added: the classes that can fill the selected role, and the group's levels. A class or level typed in the search box wins over those. A query takes one class, so a scan for healers starts with one query per class.

Roles are guesses. Roles set by hand count first; then each member gets what their class does best while that is still needed, and damage after that.

Someone counts as asked when the whisper started from the Group view is sent, not when it's put in the chat box. Invites, declines and "already in a group" are read from the game's own system messages, whichever way the invite was sent.

## Known people

Saved per character name and realm in `HelloWhoDB.known`, without an expiry. Someone gets in by being whispered, invited or grouped with (not in battlegrounds), or when details are added. Turning up in a scan or whispering the player isn't enough, which keeps strangers and spam out. Scans do update people who are already known.

Characters of the same player share a `main` key. "Avoid" is set on one character and applies to all linked ones.

The list only shows people of the player's faction, on their realm and those connected to it. Faction is that of the character who met or added them. An opposite-faction alt added by name therefore starts out under the wrong faction, until it's seen from the right one.
