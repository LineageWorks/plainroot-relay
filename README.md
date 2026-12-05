# Plainroot Relay

Relay is a Godot puzzle game about building and testing circuits that control
small machines. The fan chapter covers continuity, automatic temperature
control, and diode polarity. The gate chapter adds end stops, an
obstruction sensor, and a timed reopening puzzle. The sorter chapter
covers marker detection, adjustable signal holds, and overlapping parcels.
Pass the required tests to unlock the next scenario. Relay remembers
completed levels and the last selected scenario locally. Manual play and
the headless checks use the same circuit model on a fixed 20 ms tick.

```sh
just run-relay
just --set locale he run-relay
just test-relay
just stage-relay
```

Run these commands from the [Plainroot Games](https://github.com/LineageWorks/plainroot-games)
root with its submodules initialized and the sibling Plainroot API built.
Relay uses the workspace Godot toolchain, Godot gettext catalogs, and the
shared `plainroot-godot` extension. It follows Plainroot Appearance while
open and uses the system color-scheme preference as its fallback. The
workbench controls use `plainroot-ui` color and spacing tokens, and the
circuit and fan artwork follow the selected light or dark variant.

Run `just build-relay` before opening `godot/project.godot` in the editor so
the native extension and its libraries are available.

Select a tile and rotate, replace, or clear its trace. Tab moves between
controls. Arrow keys move around the board, R rotates, and Ctrl+Z undoes an
edit. Use the switch and the simulation controls to see which traces carry
power. **Run tests** runs the current scenario's cases in fresh
simulations and leaves your manual playback intact. The model
reports a short when traces directly connect the two battery terminals.

## Free Assembly

Choose **Free Assembly** in the play mode list. Start from a blank board
or a fan, gate, or sorter template. **Use current state for reset** records
the machine's current inputs and starting position. **Save project** writes
a local `.relay.json` file. **Open project** resumes the saved board and
starts the machine paused. **Save copy** gives the project a fresh identity.

## Custom Challenges

1. Build a working circuit in Free Assembly. Choose **Custom Challenges**
   and **Create from Free Assembly** to copy the board and capture its
   solution.
2. Edit the starter board, write a goal and an optional hint, and choose
   which tiles to lock. Set the maximum number of editable copies for
   any part you want to limit. Locked parts are outside those limits.
3. Add timed inputs and expected machine states. In the sorter, add the
   expected parcels and their chutes in exit order. Select **Add test
   case** to keep that schedule. Each case starts a fresh simulation.
4. Select **Validate reference and starter** to check that the solution
   passes. Relay also reports whether the starter needs a repair.
5. Select **Export challenge** and share the resulting
   `.relay-challenge.json` file. Keep the reference circuit in a separate
   Free Assembly save. Anyone with Relay can use **Open challenge** to
   play, test, and replay the shared board.

## Design documents

- [Roadmap](docs/roadmap.md) for milestones and release checks.
- [Campaign specifications](docs/campaign.md) for the nine puzzles, their
  starter boards, reference solutions, hints, and acceptance cases.
- [Game and implementation plan](docs/game-plan.md) for the workbench,
  simulation, Free Assembly, and Custom Challenges.

The starter archive's [original proposal](reference/docs/game-plan.md),
[implementation notes](reference/docs/implementation-guide.md), and
[asset manifest](reference/assets.json) are kept as references.

## License

The software is licensed under the [GNU General Public License](LICENSE),
version 3 or any later version (`GPL-3.0-or-later`).
Original Plainroot artwork is credited to Lineage Works under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
