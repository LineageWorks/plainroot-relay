# Plainroot Relay game plan

**First-release proposal · Plainroot Games**

Build, repair, and test electronic circuits that control small machines. Rotate a trace or move a wire on the left, then watch the fan, gate, or conveyor respond on the right. The goal describes what the machine must do. A working design passes every test case for that level.

## Three ways to play

| Mode | Starting point | What counts as success |
| --- | --- | --- |
| Scenarios | A handcrafted machine, starting board, parts tray, and goal | Pass the level's required tests. A second, optional objective can reward a smaller build or work under harder inputs. |
| Free Assembly | An empty circuit board or a fan, gate, or sorter template | The player decides what to build. Run the machine, change inputs, inspect values, and save projects locally. |
| Custom Challenges | A copy of a Workbench project | Pass author-defined tests with the permitted parts and edits. Any valid circuit can solve the challenge. |

## Screen and learning flow

Use the circuit board and machine side by side on desktop. Keep **Run tests**, **Pause**, **Step**, and **Reset simulation** accessible on both views. Show the first failed expectation beside the machine and highlight the relevant event in the trace history. Use symbols and text alongside light or color to distinguish live signals, polarity, and failed tests.

Guide players in three steps. Ask them to observe the machine, point to a relevant signal, and only then suggest a part or edit. Make deeper component explanations available in the inspector. Explain which behaviors the game simplifies, especially where a timing part or driver uses a teaching model.

The core loop is **observe → edit → run → diagnose**. Nothing requires fast reactions. The player can pause, step through a failure, or reset to try again. Keep board editing undoable and allow keyboard navigation, rotation, and activation. The optional challenge targets use resources or behavior rather than speed of input.

## First campaign

Each machine gets a build, modification, and repair. Earlier levels provide more wiring and fewer component choices. Later levels introduce timed behavior and faults in a known working machine.

| # | Level | Player task | Required tests |
| --- | --- | --- | --- |
| 1 | Fan Bench | Complete the loop through a switch and motor. | Fan stops with switch open and runs with it closed. |
| 2 | Warm Workshop | Add a temperature sensor and comparator to control the fan driver. | Fan is off at 20 and on at 32 on the teaching temperature scale. |
| 3 | Backward Fan | Diagnose a reversed series diode in the fan supply path. | Correct supply direction enables the fan. Reverse-polarity test keeps it off. |
| 4 | Gate Jog | Connect open and close controls to a motor driver and end stops. | Both directions work. Motion stops at each end. |
| 5 | Clear Doorway | Fit an obstruction sensor into the close control path. | Accept a close command when clear. Reject it when blocked. |
| 6 | Reopen | Repair the gate so an obstacle appearing mid-close causes it to reopen. | The gate stops closing within the deadline, opens fully, and stays stopped at the open limit. A clear closure still works. |
| 7 | First Parcel | Wire the marker sensor and diverter on a slow conveyor. | Marked parcel A uses the upper chute. Unmarked parcel B uses the lower chute. |
| 8 | Hold the Diverter | Add a resistor-capacitor timing stage so the diverter stays in position until a parcel passes. | Both parcel types reach the correct chute at two supplied belt speeds and the diverter returns to center afterward. |
| 9 | Mixed Queue | Debug a sorter that resets too early during a mixed parcel run. | Sort A–B–A in order, one exit per parcel. Finish with the diverter centered. |

These are level briefs. Exact placements, part counts, and timings should be set against working reference solutions during the first playtest.

## Create a family challenge

1. Build a working machine in Free Assembly or open a supplied template.
2. Save a reference solution, then make a separate starting board. Remove a wire, replace a part, or start from an incomplete control circuit.
3. Lock any parts the solver should keep and choose their available parts. Write a goal and an optional hint.
4. Define tests in a form using **setup**, **inputs**, and **expected result**. For example, start closing a gate, trigger an obstacle partway through, and require the gate to reopen.
5. Run the tests against the reference solution before saving. If the starting board already passes, show that to the author so they can decide whether to adjust it.
6. Swap roles. A child can make a challenge for a parent as easily as a parent can make one for a child. Local challenge files can be exported and reopened without an account.

## After the first release

A tank and pump teach two-threshold control and dry-run protection. A small assembly line adds position sensors, sequencing, and fault diagnosis. Reuse the scenario and custom-test systems so each new machine also becomes a Workbench template.
