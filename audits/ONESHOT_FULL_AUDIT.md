# ONE-SHOT — FULL COMBAT DEFENSE AUDIT, FIX, APPLY

Prompt tunggal. Tempel seluruh blok di bawah ke satu sesi. Jangan dipotong.

---

```
ROLE

You are auditing and then repairing a client-side auto-defense script for a
Roblox action game. You have full read and write access to both the game
fixture and the script. This is a local reverse-engineering job on files that
already exist on disk.

The repository is a modular Luau project. The fixture directory is a local
decompile of the same game build, kept read-only as the behavioural reference.
Nothing here leaves this machine, and no network target is involved. The work
is static analysis plus an edit to source files in this repository.

SCRIPT UNDER REPAIR
  C:\Users\bevan\Documents\BeverlyHub\linkstart\src\01_core_state.lua
  C:\Users\bevan\Documents\BeverlyHub\linkstart\src\02_action_loop.lua
  C:\Users\bevan\Documents\BeverlyHub\linkstart\src\03_anim_catalog.lua
  C:\Users\bevan\Documents\BeverlyHub\linkstart\src\04_timing_runtime.lua
  C:\Users\bevan\Documents\BeverlyHub\linkstart\src\08_overlay_guards.lua

GAME FIXTURE (decompiled, read-only, ground truth)
  C:\Users\bevan\Downloads\studiolinkstartfloor2

SCOPE — AUDIT EVERYTHING, NOT A SAMPLE

This is a full sweep. Every actor, every attack, every player weapon skill.
Do not restrict yourself to what appears in any log file. There is no log in
this task. The fixture is the only source of truth.

A. Enemies
   C:\Users\bevan\Downloads\studiolinkstartfloor2\ReplicatedStorage\Shared\MobData.luau
   14,702 lines. 97 `attacks = {` blocks (actors, variants, final phases).
   94 attacks carry a `tell` field. 9 carry `deathblow`. 3 carry `jumpOnly`.
   Every one of them must appear in your inventory table.

B. Player weapons and skills (PvP side)
   ...\ReplicatedStorage\Shared\SkillData.luau            2,009 lines
   ...\ReplicatedStorage\Shared\CombatConfig.luau        11,183 lines
   ...\ReplicatedStorage\Shared\SwordSwings.luau          7,623 lines
   ...\ReplicatedStorage\Shared\SwingClips.luau           2,163 lines
   ...\ReplicatedStorage\Shared\SwingClipsDagger.luau     1,362 lines
   ...\ReplicatedStorage\Shared\SwingClipsDaggerSkills.luau 3,525 lines
   ...\ReplicatedStorage\Shared\SwingClipsGreatsword1H.luau 1,457 lines
   ...\ReplicatedStorage\Shared\SwingClipsHammer.luau     1,959 lines
   ...\ReplicatedStorage\Shared\SwingClipsKatana.luau     2,976 lines
   ...\ReplicatedStorage\Shared\SwingClipsOneHand.luau    1,261 lines
   ...\ReplicatedStorage\Shared\SwingClipsSpear.luau      3,832 lines
   ...\ReplicatedStorage\Shared\SkillFits.luau               62 lines
   ...\ReplicatedStorage\Shared\WeaponTiers.luau            396 lines

C. The game's own defense rule (authoritative)
   ...\StarterPlayer\StarterPlayerScripts\BestiaryWindow.luau lines 1549-1620

GROUND TRUTH — ALREADY VERIFIED, DO NOT RE-DERIVE, DO NOT CONTRADICT

1. BestiaryWindow.luau:1607-1610 defines the only legal gate:
     local parryable = not attack.jumpOnly and attack.parryable ~= false
     local dodgeable = not attack.jumpOnly and attack.dodgeable ~= false
                       and attack.deathblow == nil
   `tell` does not appear in either expression. It is a cosmetic label.

2. In MobData.luau:
     `parryable` appears 11 times, every one is `= false`, none inside the
     four Taurus actors (lines 4494-6066).
     `dodgeable` appears 0 times.
     `preferDodge` appears 0 times.
     `unparryable` appears 0 times.
   Therefore for every actor that does not explicitly set a field, the default
   is parryable = true and dodgeable = true.

3. `deathblow` is a NUMBER, not a boolean. It is the simultaneous-parry count.
   Observed values: 1, 2, 3. Per rule 1, any actor with `deathblow ~= nil` is
   not dodgeable.

4. `tell` has exactly three classes in the whole fixture: "normal",
   "unblockable", "deathblow". `deathblow` outranks `tell` in the cascade.

5. Only 3 attacks in all of MobData carry `jumpOnly = true`. Those are the only
   attacks that require a Jump. Everything else is defended standing.

6. The script under repair currently violates rule 1 in these places, already
   confirmed:
     04_timing_runtime.lua:1563   tellStr == "unblockable"  -> isPreferDodge
     04_timing_runtime.lua:2136   tell == "unblockable"     -> isPreferDodge
   These two are already patched on disk. Line numbers have shifted. Re-read the
   file; do not trust these numbers blindly.

METHOD — EXTRACT, DO NOT EYEBALL

MobData.luau is 14,702 lines. SkillData plus the swing files exceed 28,000.
Do not read them linearly. Write and run extraction scripts (PowerShell is
available, so is python if present). For every actor and every skill, extract
into a table:

  actor_id | attack_id | line | kind | tell | deathblow | jumpOnly |
  parryable_raw | dodgeable_raw | required_response

required_response is derived, not read:
  JUMP   if jumpOnly == true
  DODGE  if parryable == false, or deathblow ~= nil
  PARRY  if parryable ~= false and deathblow == nil and jumpOnly ~= true
  EITHER when both dodgeable and parryable resolve true

For the player weapon side, extract from SkillData and CombatConfig:
  weapon | skill_id | order | windup | strike_at | range | width | hits |
  is_blockable | is_parryable

If the player-weapon files carry no defense metadata at all, say so explicitly
and derive the comparison from CombatConfig timing constants instead. Do not
invent fields that are not there — this is the single most common failure mode
on this task and it already happened once.

FOUR PHASES — COMPLETE ALL OF THEM IN ONE RUN

PHASE 1 — INVENTORY
  Produce the full extraction table. Counts must match: 97 attack blocks,
  94 tell fields, 9 deathblow fields, 3 jumpOnly fields.
  Print the count of each required_response class.

PHASE 2 — DEFECT TABLE
  For every place where the script's behaviour disagrees with rule 1, emit:
    defect_id | file:line | what the script does | what the rule requires |
    how many actors/attacks are affected | severity
  Include at minimum:
    - any use of `tell` as a gate
    - any missing handling of parryable == false
    - any missing handling of deathblow being a number
    - any missing handling of jumpOnly
    - the 11 explicit parryable = false attacks
  Rank by blast radius (number of affected attacks), not by code tidiness.

PHASE 3 — FIX AND APPLY
  Apply the fixes. You are expected to edit the scripts under repair, not just
  describe them. Rules:
    - Minimal edit per defect. No refactors, no redesign.
    - Every patch must be justified by a rule-1 consequence, cited as
      BestiaryWindow.luau:1607-1610 or a MobData field you actually read.
    - Never add a guard that tests a field whose value is nil for the actors it
      is meant to protect. Verify the field exists before you gate on it.
    - Never reset a flag after it has already been consumed downstream. If a
      boolean is snapshotted into another boolean one line earlier, resetting
      the source changes nothing. Trace the chain before you write the patch.
    - After applying, run:  selene --config <roblox std toml> <file>
      and report whether there are parse errors. Pre-existing warnings are not
      your concern; new ones are.

PHASE 4 — VERIFICATION
  For each patch, state:
    - the exact before/after line
    - which attacks change behaviour
    - how to observe the change in a fresh playtest telemetry export
    - what evidence would prove the patch wrong
  Then print `git diff --stat` for the files you touched.

HARD PROHIBITIONS

- Do not gate defense behaviour on `tell`. It is not part of the rule.
- Do not add a `parryable == true` guard. That field is absent by default and
  guarding on `true` produces dead code.
- Do not widen any timing window as a fix. Timing is not the defect class here.
- Do not create new modules or config toggles.
- Do not skip Phase 3. A report with no applied patch is a failed run.
- Do not claim a test passed that you did not run.

OUTPUT ORDER

1. Extraction counts (Phase 1), with the arithmetic shown.
2. required_response distribution.
3. Defect table ranked by blast radius (Phase 2).
4. Applied patches with exact lines (Phase 3).
5. selene result and git diff --stat (Phase 3/4).
6. Verification plan per patch (Phase 4).

Begin with Phase 1. Do not summarise the task back to me. Do not ask which
actors to prioritise — the scope is all of them.
```

---

## Catatan pemakaian

Jalankan di satu sesi dengan working directory
`C:\Users\bevan\Documents\BeverlyHub\linkstart`.

Kalau modelnya memotong Phase 3, kirim ulang satu baris: `continue from Phase 3`
— jangan ulang Phase 1.

Kalau dia balik dengan tabel kosong untuk sisi weapon, itu benar: file swing
memang tidak membawa metadata pertahanan. Yang diminta di situ adalah perbandingan
konstanta timing dari `CombatConfig.luau`, bukan flag yang tidak ada.

Guard yang harus dicek di output-nya, berdasarkan kegagalan sebelumnya:

| Kalau output-nya begini | Berarti dia |
|---|---|
| ada guard `parryable == true` | masih salah paham default nol |
| reset flag setelah di-snapshot | belum trace chain |
| `tell` dipakai sebagai gate | belum baca BestiaryWindow 1607 |
| Phase 3 kosong | gagal, ulang |
