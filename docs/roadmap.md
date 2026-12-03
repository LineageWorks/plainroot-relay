# Plainroot Relay roadmap

Relay is a puzzle game about getting small machines to behave as specified.
Players inspect live signals, edit a circuit, and run repeatable tests. The
campaign introduces a new idea through a build, a modification, and a repair
for each machine. There is no time pressure on editing.

**Current build.** All nine fan, gate, and sorter scenarios are playable,
with hints, optional targets, saved progression, and a fixed-step test runner.
Free Assembly supports templates and local project save, load, and duplication.
Relay follows the Plainroot system theme and ships in English, German,
Russian, Arabic, and Hebrew.

## Delivery order

| Milestone | Player outcome | Ready when |
| --- | --- | --- |
| 1. Fan chapter | Pick a scenario and solve Fan Bench, Warm Workshop, and Backward Fan. | All three load through one scenario entry point. Each starter fails an intended case and each reference board passes every case. The first failure shows the input, expected and actual state, and affected signal. |
| 2. Gate chapter | Jog a gate, prevent closure while blocked, and repair a mid-close obstruction response. | The gate moves between visible end stops and feeds its sensors back into the circuit. Automated tests cover both directions, a blocked close, a clear closure, and reopening within the deadline. |
| 3. Sorter chapter and campaign preview | Wire a diverter, tune a timer, and fix a mixed parcel queue. | All nine scenarios and their reference boards pass the campaign checks. The sorter records each parcel and chute in order, and the final tests verify that the diverter centers again. Players can leave and resume campaign progress. |
| 4. Free Assembly | Open a blank board or a fan, gate, or sorter template. Save, reopen, and duplicate a machine locally. | Reopening a project preserves its board, part values, and machine setup. Replaying a saved fixture with the same inputs produces the same results. |
| 5. Custom Challenges and first release | Define a goal, edit locks, available parts, and tests, then share a challenge file. | An author can verify a reference solution and export a challenge that opens and runs in a clean profile. Invalid challenge data produces a useful error. The full campaign, save and load, and a cross-profile challenge are release checks. |

See the [campaign specifications](campaign.md) for the nine puzzles and
the [game and implementation plan](game-plan.md) for the workbench, simulator,
and project formats.

## Next implementation milestone

1. Let an author copy a Free Assembly design, make a starter board, and
   specify locked tiles and available parts.
2. Add an editor for timed inputs, initial state, observations, and parcel
   exit sequences. Check a draft against its private reference circuit.
3. Verify exporting the starter and tests, importing in a fresh profile,
   and solving the imported challenge.

## Release checks

- Run each reference, each starter, and at least one deliberately wrong
  circuit per scenario through the headless harness. Include a different
  valid solution where the board allows one.
- Verify identical results at different display frame rates. Reset button
  inputs, machine state, and retained component values between cases.
- Play through each chapter with keyboard and pointer. Verify visible focus,
  usable resizing, and that Arabic and Hebrew mirror the workbench controls
  while board coordinates and physical directions stay fixed.
- Check the Linux export, all five locales, and live system-theme changes.
  Verify successful and failed descriptions using text or symbols as well
  as color.
- Exercise interrupted saves, corrupted files, version rejection, and a
  challenge import under a fresh local profile.

Later machine ideas include a tank and pump with two thresholds and dry-run
protection, and an assembly line with position sensors and sequencing.
