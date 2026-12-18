# HelloWho — Design Document

A who's-online helper for World of Warcraft Classic Era. Finding people comes first, the overview second.

## Design philosophy

1. **One press, one query.** `SendWho` needs a click or key press. HelloWho never hooks other clicks or keys to get more of them.
2. **Never waste a press.** The button waits out the cooldown, and answers are never thrown away.
3. **Leave Blizzard's Social window alone.** It is only muted while one of our queries is in flight.
4. **Recent, not historical.** People drop out after 15 minutes and nothing is saved to disk.

## How the server behaves

Measured on 1.15.9 on 2026-12-18, with 24 queries:

- An answer takes 0.2 to 0.3 seconds and lists at most 50 people. The reported total is capped as well.
- Queries up to 4.9 seconds after the last answered one were dropped without notice; from 5.0 seconds they were answered. A dropped query doesn't restart the wait.
- Nobody found does get an answer, so silence means dropped.
- Repeating a full query returned 45 of the same 50 people, so narrowing is the only way to see the rest.
- Level, class, race and zone filters are exact. `n-` matches any part of a name.

## Scanning

A full answer is split by class, then level (60 on its own, the rest in halves), then race, then zone. Only zones where someone has been seen can be tried, so a scan that gets that far says it may be incomplete.

An answer that isn't full is complete. Anyone known who fits its filter but isn't in it has left, and is removed. This only applies to filters on level, class and race.
