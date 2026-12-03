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

Run these commands from the Games root with the sibling Plainroot API built.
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
power. **Run tests** checks a fresh simulation with the switch open and
closed and leaves the workbench's current simulation intact. The model
reports a short when traces directly connect the two battery terminals.

## Free Assembly

Choose **Free Assembly** in the play mode list. Start from a blank board
or a fan, gate, or sorter template. **Use current state for reset** records
the machine's current inputs and starting position. **Save project** writes
a local `.relay.json` file. **Open project** resumes the saved board and
starts the machine paused. **Save copy** gives the project a fresh identity.

## Design documents

- [Roadmap](docs/roadmap.md) for milestones and release checks.
- [Campaign specifications](docs/campaign.md) for the nine puzzles, their
  starter boards, reference solutions, hints, and acceptance cases.
- [Game and implementation plan](docs/game-plan.md) for the workbench,
  simulation, Free Assembly, and Custom Challenges.

The starter archive's [original proposal](reference/docs/game-plan.md),
[implementation notes](reference/docs/implementation-guide.md), and
[asset manifest](reference/assets.json) are kept as references.
