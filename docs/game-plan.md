# Relay game and implementation plan

## The workbench

Every mode uses the same workbench. The player reads the goal, observes the
machine, edits a connection, and runs tests to see what changed. A failure
should give the player a place to look next.

- **Scenario picker** Show the three machine chapters in order. Open the
  next scenario after the required tests pass. Keep completed scenarios
  replayable and store optional targets separately from completion.
- **Board** Keep fixed parts identifiable and show each available part and
  port before placement. Arrow keys move the selection. Rotate, place,
  remove, and undo have equivalent keyboard and pointer actions. A live
  signal has a text or symbol cue alongside its color.
- **Machine** Show input controls next to an animated view of the actuator.
  Run, Pause, Step, and Reset simulation stay reachable during editing.
  Reset clears the simulated machine and inputs. Reset board restores the
  starter after an explicit confirmation and can be undone.
- **Test results** List each case with its input, pass or fail status, and
  first unmet expectation. Selecting a failure opens the matching
  transition in the trace and highlights the affected port or net. Keep
  the player's manual session intact while cases run.
- **Inspector and hints** Show part name, port roles, value, and current
  signal. The first hint directs attention to a symptom. The second points
  to a signal. The last suggests an edit. Explain idealized switch, load,
  and timing behavior in the relevant inspector entries.

On a wide display, place the board and machine side by side. On a narrow
display, stack them and keep the active control and test result reachable
by focus and scroll. Use the shared Plainroot theme and matching machine
artwork. Localize authored text and controls for English, German, Italian, Russian,
Arabic, and Hebrew. Translate prose and presentation labels while keeping
circuit IDs, board axes, and simulation units stable.

## Scenario data and runtime

Use one data model for campaign scenarios, templates, and challenges.

| Data | Contents |
| --- | --- |
| Board | Canvas bounds, tile and wire IDs, rotation, part values, and stable port and socket references |
| Machine | Template ID, bounded inputs, initial state, observable signals, and visual asset references |
| Scenario | ID, goal and hints, starter board, edit locks, allowed parts and counts, required cases, and optional targets |
| Case | ID, initial machine state, ordered input events, assertions, and a bounded timeout |
| Result | Case ID, outcome, first failure time, expected and actual values, and recent relevant signal changes |

Author the campaign's goal, hints, case names, and signal descriptions as
translatable messages. A custom challenge's authored prose belongs to the
challenge file. Keep each reference solution in a separate fixture or in the
author's private project so a scenario can be evaluated without it.

Start by extracting the existing Fan Bench data from the Godot workbench.
Keep circuit evaluation outside view scripts. Add a new part when a
scenario needs it. The fan chapter needs typed numeric and boolean
signals, a threshold comparator, a driver, and a diode. Build gate position,
end stops, and relay latches with the gate chapter. Add the conveyor,
detector pulses, and timing stage with the sorter chapter.

## Fixed-step test contract

Use the current 20 ms tick for manual play and headless tests. Timestamp
zero observes the fixture's initial state. At every later tick, apply
scheduled inputs, sample sensors from the previous settled machine state,
evaluate the circuit, then advance the machine and record observations.
Compare limits to the resulting position. The limit becomes an input to
the circuit on the following tick. Resolve acyclic combinational signals
within the current tick and update retained values once per tick. Feedback
reads committed values from the previous tick. Drawing never advances
simulation time.

| Assertion | Meaning |
| --- | --- |
| State at time | Read a signal or physical state at the specified timestamp. |
| Reaches by deadline | Require at least one matching sample in an inclusive window. |
| Never during window | Fail on the first matching sample in an inclusive window. |
| Event sequence | Match exact event count, order, and fields through the case timeout. |

Require times that align with the tick. Reject duplicate writes to the same
input at the same timestamp so replay order is unambiguous. Report a wiring
fault even if the actuator happens to match the expected state. Evaluate
each case on a fresh instance so a previous timer, latch, parcel, or button
cannot affect the answer.

### Machine fixtures for the campaign

- **Fan** The Fan Bench motor requires a complete supply and return.
  Warm Workshop adds a powered driver with a boolean enable and a numeric
  comparator. Backward Fan uses a motor fixture that tolerates either
  polarity so a diode actually provides the protection.
- **Gate** Position 0 is closed and 100 is open. Valid motion advances
  one position unit per tick and clamps at either stop. Conflicting
  direction requests are interlocked at the driver and report a stopped
  command. Conflicting signal outputs on a shared net are a circuit fault.
- **Sorter** Each parcel enters at position 0, reaches the detector when
  it crosses position 4, and exits when it crosses position 14. A feed
  event is applied before movement and the parcel advances during that
  tick. Movement of one or two units per tick can cross a detector
  boundary in a single step. The pulse is visible to the circuit on the
  next tick. The tutorial's maintained detector signal extends through
  the exit tick. With the pulse detector, a 220 ms hold is active from
  the first sampled pulse through the tick before its expiry. Every parcel
  takes the chute selected by the diverter at the exit tick. The held
  route leads to upper and the neutral route leads to lower. Record one
  exit per parcel with its stable arrival ID and chute.

## Free Assembly

1. Start with a blank board or copy a campaign machine template. Show the
   template's input and output sockets in the inspector.
2. Save the board, part values, and initial machine configuration as a
   versioned local project. Open and duplicate use the same data model.
   A new copy gets a new project identity.
3. Reopen the machine paused at its initial state. Record reusable tests
   in Custom Challenges by copying the project into a challenge draft.
4. Keep project saves and campaign progress separate. Write to a temporary
   file before replacing the last valid save. Report unsupported versions
   and corrupt files without replacing the player's data.

## Custom Challenges

1. Copy a Free Assembly project into a challenge draft. Keep a private
   reference solution and create a distinct starter board.
2. Lock individual placed tiles on the 7 × 5 board. Limit the number of
   editable copies of a part. A limit of zero removes it from the tray,
   and locked copies do not use the allowance. Write the goal and hint.
3. Build tests in a form for initial state, timed inputs, and expected
   results. Available inputs and observations depend on the machine.
   Times align to 20 ms ticks. A challenge supports up to 12 cases, each
   lasting at most 10 seconds, with up to 48 inputs and 24 assertions.
   Validate the reference solution and report whether the starter passes.
4. Export the versioned starter, constraints, text, and test cases as a
   local `.relay-challenge.json` file. Keep references separately in Free
   Assembly `.relay.json` saves. On import, validate the schema, file size, grid
   bounds, IDs, part values, event count, and maximum case duration before
   loading a new playable entry. Treat all imported fields as data.
5. Verify a round trip with a real challenge. Open it in a fresh profile,
   solve it independently, and confirm it can be replayed with the same
   results. Include malformed, oversized, and unsupported-version files
   in the import tests.

The [roadmap](roadmap.md) orders delivery. The [campaign specifications](campaign.md)
define the initial boards and acceptance cases.
