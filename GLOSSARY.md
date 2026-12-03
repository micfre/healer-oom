# Glossary

This glossary defines the terms of the Healer OOM addon. The specification is `docs/specs/healer-oom-0.1.0.md`. Use these terms in issues, proposals, hypotheses, and tests.

## Terms of the addon

- Announcement: one of the four things the addon reports to the group: low mana, out of mana, death, and resurrecting.
- Line: the text that goes to the chat for one announcement.
- Gate: a condition that must be true before any line is sent. Every line passes all gates.
- Group type: the setting that picks the group situations in which the addon announces: Party, Full Party, or Raid.
- Channel: the chat destination: Party, Raid, or a custom channel.
- Episode: the time from a threshold crossing until the mana recovers past the re-arm point. A threshold announces once per episode.
- Re-arm point: the mana level at which a threshold can announce again. It is the threshold plus 10 points, capped at 100.
- Repeat gap: the 30 seconds that a mana line waits before the same line may go out again.
- Mana reader: the module that answers yes-or-no questions about the player's mana without reading a secret number.
- Predicate: a yes-or-no question about mana, such as "is the mana at or above 26 percent?".
- Strategy A, B, C: the three ways the mana reader finds an answer. Strategy A reads plain numbers. Strategy B is the curve probe. Strategy C listens for a failed cast.
- Curve probe: strategy B. The game compares the mana with a step curve, and the addon reads the result through the layout of a protected tooltip frame.
- Self-test: the reader's walk through the strategies in preference order. It picks the first strategy that is available. The reader runs it at login, when the player leaves combat, and on the probe command.
- Calibration: the out-of-combat measurement of the probe frames with plain numbers. The curve probe decodes each reading against these widths.
- Tolerance: the greatest difference between two calibrated widths that the reader still counts as the same width. It is 0.5.
- Answer frame: the protected tooltip that takes the game's secret answer as text. The curve probe reads its width.
- Echo frame: the second protected tooltip that acknowledges each curve probe. It shows the decoded answer again, and its width must match the calibration.
- Phase bit: the bit in the padding of a probe frame that flips on every probe. A frame that did not take the write shows the other phase, so a stale frame cannot answer.
- Marker: the text that the curve probe writes before the secret. A marker that comes back means that the secret write did not take.
- Mana monitor: the module that turns predicates into low-mana and out-of-mana episodes.
- Still-true check: the function that a waiting line carries. It answers whether the line is still true, and it may name the reason that it is not.
- Announcer: the module that queues, spaces, checks, and sends lines. It is the only module that sends chat.
- Context: the module that evaluates the gates.
- Status block: the part of the options page that says what the addon does and which gate fails.
- Manual announce: the command `/oom now`. It sends the out-of-mana line when the player presses a macro.
- Secret value: a value that the game hides from addon code. Addon code may pass it on, but it may not do arithmetic on it, compare it, or branch on it.

## Terms of the repository

- Manifest: the `HealerOOM.toc` file in the addon folder. The game reads it to learn what the addon is and which files to load, in which order.
- Namespace: the private table that the game hands to every file of the addon, and that Core also exposes as the global `HealerOOM`. Every module hangs off it.
- Saved table: the account-wide table `HealerOOMDB`. It holds the settings, one set for every character of the account.
- Setting: one field of the saved table. A setting has a default and a rule. A value that breaks the rule falls back to the default.

## Terms of the tests

- Headless game simulation: the one seam of the tests. It runs the addon without the game, with only the game services replaced. See `tests/README.md`.
- Fake: the replacement of one game service, in one file under `tests/fake/`.
- Knob: a field of the simulated world that a test sets, such as the role of the player or the shape of the group.
- Event furnace: the fake that delivers game events to the frames that registered for them.
- Layout engine: the fake that computes the width of a frame from its text and its padding.
- Suite: one Lua file under `tests/` that runs from the repository root and asserts on what the player would see.
