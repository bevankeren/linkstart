# Link Start feature checklist

Every feature in the hub, with rework and QC state. Started 2026-12-23 at v6.0 (commit 624be23), PlaceVersion 5152, patch "3.5: Patch".

States: `todo` not started, `wip` in progress, `done` finished, `n/a` does not apply, `blocked` needs something that is not available (reason in Notes).
QC static = read against the latest dump, build and selene clean. QC live = run in the game on the live client and observed.

## Core and safety

| # | Feature | Where | Rework | QC static | QC live | Notes |
|---|---|---|---|---|---|---|
| C1 | Boot, re-exec unload, epoch, orphan GUI sweep | 01, 09 | todo | todo | todo | |
| C2 | Version guard (PlaceVersion / patch) | 01 | todo | todo | todo | pinned to 4991 / 3.3, live is 5152 / 3.5 |
| C3 | ClientError report filter (FireServer hook) | 08 | todo | todo | todo | |
| C4 | TamperWatch noclip disarm | 08 | todo | todo | todo | |
| C5 | RenderWatch kick | 08 | todo | todo | todo | audit gap G1: kick not covered |
| C6 | ServerMove backoff and glide speed cap | 01 | todo | todo | todo | attach default 30 st/s over legal sprint |
| C7 | Anti-AFK | 08 | todo | todo | todo | |
| C8 | Staff / GM guard, hidden staff | 08 | todo | todo | todo | |
| C9 | Proximity guard (ignore friends / party) | 08 | todo | todo | todo | |
| C10 | Safety Discord webhook | 09 | todo | todo | todo | |

## Combat

| # | Feature | Where | Rework | QC static | QC live | Notes |
|---|---|---|---|---|---|---|
| F1 | Auto Parry: threat ingest (Telegraph, Hit, anims) | 03, 04 | wip | todo | todo | |
| F2 | Auto Parry: hit-time learner | 03, 04 | done | done | wip | 11/11 logic checks live; real fights pending |
| F3 | Auto Parry: early feint of own swing | 04 | done | done | todo | |
| F4 | Auto Parry: dodge / jump branches | 04 | todo | todo | todo | |
| F5 | Auto Clash (ring QTE and mash) | 04 | todo | todo | todo | |
| F6 | Auto Pin | 04 | todo | todo | todo | |
| F7 | Auto Counter after parry | 04 | todo | todo | todo | |
| F8 | Hitbox visualizer | 04 | todo | todo | todo | |
| F9 | AP Logger / debug menu / JSON export | 03, 04, 10 | todo | todo | todo | |
| F10 | Auto Farm (targeting, attach, combo) | 02, 06 | todo | todo | todo | |
| F11 | Farm auto skills | 02 | todo | todo | todo | |
| F12 | Auto collect drops | 02 | todo | todo | todo | |
| F13 | Auto Leveling (smart quests + mobs) | 06 | todo | todo | todo | |
| F14 | Leveling gear changes, restock, auto sell | 06 | todo | todo | todo | session consent toggles |
| F15 | Auto Boss (travel, enter, attach, AoE evade) | 06 | todo | todo | todo | |
| F16 | Boss back-off | 06 | todo | todo | todo | |
| F17 | Player Attach (Blatant PvP) | 05b | todo | todo | todo | catch-up speed 55 st/s over legal |
| F18 | Blatant roll snap / auto attack | 05b | todo | todo | todo | |
| F19 | Advanced player ESP | 05b, 08 | todo | todo | todo | |
| F20 | Target Lock (players) | 05b | todo | todo | todo | |

## Life skills

| # | Feature | Where | Rework | QC static | QC live | Notes |
|---|---|---|---|---|---|---|
| L1 | Auto Mine | 07 | todo | todo | todo | |
| L2 | Mining: buy tool, forge/smelt, avoid danger | 07 | todo | todo | todo | |
| L3 | Bazaar auto sell (ores) | 07 | todo | todo | todo | |
| L4 | Auto Chop | 07 | todo | todo | todo | |
| L5 | Lumber: buy tool, avoid danger, auto sell | 07 | todo | todo | todo | |
| L6 | Auto Fish | 07 | todo | todo | todo | |
| L7 | Fish underground | 07 | todo | todo | todo | depends on noclip |
| L8 | Fish proximity hop | 07 | todo | todo | todo | |
| L9 | Fish buy rod / cook / eat luck / fresh bait | 07 | todo | todo | todo | |
| L10 | Fish webhook | 09 | todo | todo | todo | |
| L11 | Auto Tame, patrol, mounts | 07b | todo | todo | todo | |
| L12 | Auto feed / perfect feed / mount tame | 07b | todo | todo | todo | |

## World, character, visuals, settings

| # | Feature | Where | Rework | QC static | QC live | Notes |
|---|---|---|---|---|---|---|
| W1 | Travel: glide to zone, daily board, labyrinth, boss door | 01, 09 | todo | todo | todo | |
| W2 | Gate travel floor / F35 | 09 | todo | todo | todo | |
| W3 | Server hop / rejoin | 09 | todo | todo | todo | |
| W4 | Auto Sprint | 08 | todo | todo | todo | |
| W5 | Auto Pickup | 08 | todo | todo | todo | |
| W6 | Auto Potion | 08 | todo | todo | todo | |
| W7 | ESP master (mobs, players, NPCs) | 08 | todo | todo | todo | |
| W8 | Ore / tree ESP | 08 | todo | todo | todo | |
| W9 | 2D radar | 08 | todo | todo | todo | |
| W10 | Chat logger | 08 | todo | todo | todo | |
| W11 | Hide name, island pill, version check toggle | 10 | todo | todo | todo | |
| W12 | Performance: low power presets, auto minimize | 09 | todo | todo | todo | |
| W13 | Multi-account tools | 10 | todo | todo | todo | |
| W14 | Themes and configs (SaveManager, ignore indexes) | 10 | todo | todo | todo | |
| W15 | Auto Quest (accept / turn in / dialogue) | 06 | todo | todo | todo | |
