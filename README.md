# Scribble Jumper

A complete, polished 2D vertical-jumper mini-game inspired by the classic
"doodle jump" formula — built with **Godot 4** and **GDScript**, with
**100% procedurally generated art and audio** (no external assets at all).

![portrait] a hand-drawn creature bounces up an endless sheet of graph paper.

## How to run

1. Install [Godot 4.2+](https://godotengine.org/download) (standard build, no
   .NET needed).
2. Open the project folder in Godot, or run from the command line:
   ```
   godot --path . 
   ```
   (A local copy of `Godot_v4.2.2-stable_win64.exe` is included in this folder.)
3. Press **F5** in the editor, or play immediately from the main menu.

## Controls

| Input            | Action                                  |
|------------------|-----------------------------------------|
| `A` / `D` / arrows | Move left / right (screen wraps around) |
| `ESC` / `P`      | Pause / resume                          |
| `Enter` / `Space`| Start / restart / confirm               |
| `R`              | Instant restart from the game-over screen |
| `M`              | Toggle background music                 |

## Features

- **Auto-bouncing character** with squash & stretch animation, lean-into-turn
  rotation, and a worried face while falling.
- **Endless procedural platforms**: static, moving, and breakable (they crumble
  and fall!). Jump gaps are always generated well under the jump apex, so the
  climb is always achievable.
- **Power-ups**: springs (super bounce) and jetpacks (rocket flight with flame
  particles).
- **Enemies**: wobbly horned doodles and grumpy spiked balls. Stomp them from
  above to squash them; touch them from the side and it's game over.
- **Height-based scoring** with a persistent high score saved to disk.
- **Camera** that only scrolls up — fall off the bottom and it's over.
- **Increasing difficulty**: gaps widen, moving/breakable platforms appear
  more often, and enemies get faster and more common as you climb.
- **Hand-drawn look**: every sprite is drawn at runtime with wobbly ink
  outlines on an Image buffer (`scripts/ink.gd` + `scripts/art.gd`), over a
  shader-based **graph-paper background** with parallax clouds.
- **Synthesized audio**: all sound effects and the looping chiptune
  background track are generated with waveform math at startup
  (`scripts/sfx.gd`) — zero audio files.
- **Juice**: particle bursts for stomps, springs and jetpacks; speed trails;
  screen shake on death; platform wobble when bounced on.
- Polished **main menu**, **pause menu**, and **game-over screen** styled like
  paper stickers.

## Project layout

```
project.godot          engine config, input map, autoloads
scenes/Game.tscn       main scene (camera, world roots, player)
scripts/
  game.gd              orchestrator: spawning, camera, scoring, UI, states
  player.gd            custom platformer physics + power-ups + stomping
  platform.gd          platform entity (normal / moving / breakable + items)
  enemy.gd             enemy entity (stompable, two types)
  art.gd               procedural sprite factory (autoload "Art")
  ink.gd               hand-drawn ink drawing primitives
  graph_paper.gd       background shader material
  sfx.gd               synthesized SFX + music (autoload "SFX")
  scores.gd            persistent high score (autoload "Scores")
  dump_art.gd          dev tool: dumps generated sprites to PNG
```

## Automated testing

The game includes a headless self-test used during development:

```
godot --headless -- -- autotest autotest_play        # 60s bot playthrough
godot --headless -- -- autotest autotest_play autotest_die   # death/restart flow
```

A simple bot steers toward reachable platforms; it reliably climbs past
2000+ points, encounters enemies, and dies naturally — confirming the
generator always produces achievable jumps.""  
