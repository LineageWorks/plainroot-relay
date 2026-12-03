# Relay campaign specifications

Fan Bench, Warm Workshop, and Backward Fan are playable. The gate and
sorter chapters are design specifications. Each level gives the player a goal and an imperfect starting
board. The reference circuit is a development fixture. Any circuit that
respects the scenario's edit limits and passes its required tests solves it.
Optional targets reward circuit design and test coverage.

## Shared fixtures

- Use zero-based column and row coordinates in board data. A player's row
  and column labels start at one. Directions always refer to the board.
- The starting board includes fixed machine sockets and the parts and wires
  listed for each scenario. A missing connection or a wrong orientation is
  an editable gap. Except for Fan Bench's existing layout, the signal routes
  below define what to lock and what to leave editable. Set the exact grid
  placements against reference circuits during the first playtest.
- Every test starts from a fresh machine and uses the submitted board. Use
  20 ms ticks. A case marked “after one tick” is sampled at 20 ms. The time
  windows are inclusive. Use the latest assertion time as the case timeout
  unless a longer timeout is stated.
- Shorts and conflicting outputs on the same electrical net fail a case.
  A driver can safely reject simultaneous directions. Gate limits refer to
  physical position. Sorter results include parcel identity, chute, and
  arrival order.

## 1. Fan Bench

**Goal** Complete the loop so the fan runs only when the switch is closed.

- **Starter board** Use the existing 7 × 5 layout. Lock the battery at
  `(0,2)`, switch at `(3,1)`, and motor at `(6,2)`. The upper supply
  trace at `(2,1)` and the lower return trace at `(3,3)` start vertical.
  Keep rotation and trace replacement available.
- **Reference** Rotate both broken straight traces to horizontal. Supply
  passes through the switch into the motor. The lower path returns to the
  battery.
- **Required** With the switch open, the fan is off after one tick. With the
  switch closed in a fresh case, the fan is on after one tick. Both cases
  require a fault-free circuit.
- **Hint** Close the switch and follow the interruption along the supply
  path. Then inspect the return from the motor.
- **Optional target** Repair the two original traces without leaving
  additional parts on the board.

## 2. Warm Workshop

**Goal** Turn the fan on automatically when the workshop gets warm.

- **Starter board** Lock a powered fan driver and motor return on the right
  and the temperature input socket on the left. Leave two missing signal
  connections around a marked comparator footprint. Supply a sensor,
  comparator, and short traces. Set the scenario threshold to 26.
- **Reference** Feed the temperature sensor's numeric output to the
  comparator, then wire its boolean output to the driver's enable input.
  Define the teaching comparator as true at or above its threshold.
- **Required** In fresh cases, the fan is off at 20 and on at 32 after one
  tick. In a third case, start at 32 and apply 20 at 100 ms. The fan must
  be off at 100 ms and remain off through 200 ms.
- **Hint** Compare the sensor reading and the driver's enable signal. A
  comparator turns a reading into an on or off decision.
- **Optional target** Pass the boundary check with the fan off at 25 and on
  at 26.

## 3. Backward Fan

**Goal** Repair the fan and keep it stopped when the battery is reversed.

- **Starter board** Lock the load and the known-good return path. A series
  diode in the otherwise complete supply path faces the battery. The diode
  is rotatable and traces are available as spares.
- **Reference** Rotate the diode so it conducts from the normal positive
  supply toward the load. The motor model can run with either supply
  polarity in this fixture, so bypassing the diode fails the reverse case.
- **Required** Normal supply runs the fan after one tick. Reversed supply
  keeps it off after one tick and through 100 ms.
- **Hint** Check which side of the diode has supply and which direction it
  allows before replacing any wiring.
- **Optional target** Restore both behaviors by changing only the diode's
  orientation on the final board.

## 4. Gate Jog

**Goal** Move the gate in both directions and stop automatically at each end.

- **Starter board** Lock the motor driver, two end-stop sensors, and two jog
  buttons. Seed the power rail. Leave one gap in each direction path and one
  missing end-stop connection. Supply traces and limit-switch contacts.
- **Reference** Route each jog button through its matching normally closed
  limit contact into the driver's direction input. Holding both requests
  must stop the driver and indicate a conflict.
- **Required** From position 50 on a 0 to 100 scale, hold Open from 20 ms
  through 1240 ms. Reach the open limit by 1020 ms and have stopped drive
  from 1040 through 1240 ms. Repeat from 50 with Close and the closed limit.
  From 50 with both buttons held from 20 through 1240 ms, the gate must
  stay at 50.
- **Hint** If one direction starts but fails at the end, inspect that
  direction's limit contact while the button is still held.
- **Optional target** Use only the provided contacts and the three missing
  connections.

## 5. Clear Doorway

**Goal** Close the gate when the doorway is clear and reject a close request
while it is blocked.

- **Starter board** Start with the Gate Jog circuit. Lock the open path,
  motor driver, and limits. Add a fixed optical sensor with an editable
  branch in the close path. Supply a relay contact and traces.
- **Reference** Put the sensor-controlled inhibit in series with the close
  request. Leave the open path independent.
- **Required** Start fully open and hold Close from 20 ms through 2400 ms.
  With a clear doorway, reach the closed limit by 2020 ms and have stopped
  drive at 2040 ms. Start another case fully open with the obstruction
  already present. Position stays 100 and drive never commands Close from
  20 through 2400 ms. In a third case, start at 50 with an obstruction
  and hold Open from 20 through 1240 ms. Reach the open limit by
  1020 ms and have stopped drive at 1040 ms.
- **Hint** Compare the close request at the button with the close signal at
  the driver. The sensor belongs in the close path.
- **Optional target** Keep the original wiring outside the close branch and
  add at most one contact.

## 6. Reopen

**Goal** Close the gate when clear. Stop closing and reopen if an obstacle
appears partway through motion.

- **Starter board** The gate already latches a short Close pulse and can
  close fully on a clear path. Its obstruction signal inhibits Close, but
  the return connection to the open latch is missing. Supply a relay and
  traces. Keep the driver, limits, and clear-path wiring fixed.
- **Reference** When a closing cycle encounters an obstruction, clear the
  close latch and set an open request that persists through the obstacle.
  The open limit clears that request. Neither direction may drive past its
  corresponding limit.
- **Required** Start fully open. Close is pressed at 100 ms and released at
  200 ms. With no obstruction, reach the closed limit by 3200 ms. In a
  second case, insert an obstacle at 700 ms. Drive is Close at 680 ms,
  never Close from 800 through 3400 ms, reaches the open limit between
  720 and 3200 ms, and is stopped at 3400 ms. Both cases time out at 3600 ms.
- **Hint** Step from 680 ms through the obstruction. Check whether the
  close latch cleared and whether the open request survived after the
  sensor changed.
- **Optional target** Reopen even if the obstacle is removed before the
  gate reaches the open limit.

The [starter gate fixture](../reference/docs/gate-reopen.example.json)
records the two required cases.

## 7. First Parcel

**Goal** Send marked parcel A to the upper chute and unmarked parcel B to
the lower chute.

- **Starter board** Lock the slow belt, marker sensor, and diverter. Leave
  the signal connection between the sensor and diverter empty. Supply
  traces and a driver. This tutorial fixture maintains the marker signal
  for A from the detector through its exit.
- **Reference** Use the marked signal to select upper. With no marked
  signal, the diverter routes the unmarked parcel to lower. Empty belt
  state centers the diverter.
- **Required** In two fresh cases, feed A or B at 20 ms on a belt moving
  one unit per tick. By 320 ms, record exactly one exit for that parcel in
  the matching chute.
- **Hint** Watch the marker signal as the parcel enters the detection zone.
  Compare that signal with the diverter position before the chute.
- **Optional target** Wire the missing signal route without adding parts to
  the prewired power rail.

## 8. Hold the Diverter

**Goal** Keep the diverter in position long enough for a marked parcel to
clear it at either belt speed.

- **Starter board** Replace the maintained marker signal with a one-tick
  pulse. The original direct connection causes the diverter to reset before
  the parcel reaches the chute. Leave an editable timing footprint between
  sensor and driver. Supply a resistor, capacitor, and a comparator.
- **Reference** Hold the marked command for 220 ms from the sampled pulse
  using the teaching RC stage and comparator. Calibrate the model so the
  supplied parts expose that duration in the inspector.
- **Required** Feed A and B in separate cases at 20 ms with belt speeds of
  one and two units per tick. Each case records exactly one correct exit by
  320 ms and a centered diverter at 420 ms. A short hold that passes the
  fast case but fails the slow case must fail the level.
- **Hint** Measure the interval between the sensor pulse and the chute at
  the slower speed. Compare it with the duration of the hold signal.
- **Optional target** Keep the command active for at most 240 ms while still
  passing at both speeds.

## 9. Mixed Queue

**Goal** Sort A–B–A in order without losing a parcel or leaving the diverter
latched.

- **Starter board** Start with the working 220 ms hold. A new reset branch
  triggers on any parcel detection, clearing the hold early when B enters.
  Lock the timing parts and make the reset branch editable.
- **Reference** Keep the marked command active for its full hold. A later
  unmarked detection must leave that hold intact. The timer expires before
  B reaches the chute, and the next A re-arms the hold.
- **Required** Feed A at 20 ms, B at 160 ms, and A at 480 ms. At both belt
  speeds, record exactly three exits by 800 ms in this order: first A to
  upper, B to lower, second A to upper. The diverter must be centered at
  920 ms. The slow case deliberately lets B reach the detector before the
  first A exits.
- **Hint** Replay to B's detection and inspect the active hold. Follow the
  reset signal and identify which later input cleared the first parcel's
  route.
- **Optional target** Pass both speeds by changing only the reset branch
  on the final board.
