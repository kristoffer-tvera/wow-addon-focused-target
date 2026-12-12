# Focused Target

A World of Warcraft addon for the "Focused Target" achievement. When you queue into a Training Grounds battleground, it reads the scoreboard and tells you (toast and chat) if any champion you still need is on the enemy team. When you complete the achievement, it congratulates you.

- Horde players track achievement 61959, Alliance players 61958.
- Missing champions are read live from the achievement criteria.
- The scan keeps retrying every 2s until it sees exactly the expected number of enemies (10 for Silvershard Mines and The Battle for Gilneas, 15 for Arathi Basin), then stops for the rest of the match.

## Install

Place this folder in `World of Warcraft\_retail_\Interface\AddOns\`. The folder name must match the TOC file name (`wow-addon-focused-target.toc`), so if you rename the folder, rename the TOC too. Restart the game or `/reload`.

## Commands

- `/ft` shows achievement, missing and done lists, and scan state
- `/ft scan` restarts the scan (inside a supported battleground)
- `/ft test` shows the toast with fake names
- `/ft congrats` shows the congratulation

## Debugging

`DEBUG = true` at the top of `FocusedTarget.lua` enables verbose chat output (zone info, scan progress, raw score rows). Set it to `false` to keep only notifications.

## Tests

Pure logic can be tested with plain Lua: `lua tests/test_logic.lua`.
