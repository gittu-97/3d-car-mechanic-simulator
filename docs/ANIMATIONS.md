# The character: models, animations and actions

## Use your own character model

1. Put one `.glb`, `.gltf`, `.fbx`, `.tscn` or `.scn` file in `assets/characters/player/`.
2. Open the project in the Godot editor once, so that it is imported.
3. Start the game. The first model in that folder replaces the mechanic, for the
   third-person body, the first-person arms and the shadow.

What `CharacterRig` does with it:

- finds the bones by name (Mixamo, Unreal, Unity, VRM, Biped and similar names); fingers and toes are optional
- turns it to face forward and brings it to 1.80 m if it is not between 1.75 and 1.85 m
- keeps its materials; pictures larger than 2048 pixels are scaled down in memory, the file is not changed
- copes with rolled bones and with arms that rest in A-pose

If the file cannot be used, the mechanic appears and Godot's output says why, for example
"these bones were not found: LeftHand". Bone names are recognised in `Humanoid.recognise()`; add an alias there.

LODs are made by Godot's importer (Import tab, "Generate LODs", on by default).

## Where a motion comes from

`MotionLibrary` gives every motion the first of these:

1. **Clip**: an animation with a matching name, in a file in `assets/characters/animations/` or in the model itself
2. **Recorded**, comes with the game (sources and licences: [ASSET_LIST.md](ASSET_LIST.md), groups 5 and 7):
   - `idle`, `walk` and `run` from `assets/characters/people/motions.scn`, made by `tools/build_people.gd`
   - `repair`, `tool_use`, `kneel`, `kneel_repair`, `kneel_tool_use`, `jump`, `fall`, `land`, `enter_vehicle`, `exit_vehicle` and the two
     for right-hand drive from `assets/characters/mechanic/work_motions.scn`, made by `tools/build_work_motions.gd`
3. **Generated**: a function in `motion_library.gd`, which is what all other motions use at the moment
4. **Placeholder**: the character stands still, and a warning in Godot's output names the motion

## Replace a motion with a clip (no code)

1. Put the file with the clip **and its skeleton** in `assets/characters/animations/`. From Mixamo: FBX, "With Skin".
2. Name the clip or the file after the motion (`walk.fbx`) or one of its other names in the `MOTIONS` table.
   Upper case, spaces and endings such as `_loop` do not matter.
3. Let the editor import it and start the game.

The clip may be made for another skeleton: it is transferred to the character. Movement away from the spot
is removed, because the game moves the character. `walk`, `run` and `crouch_walk` must hold exactly two steps,
beginning with the left foot. Changing seats takes a fixed time, so the clips for getting in and out should last
about 1.2 and 0.9 seconds. They should end and begin with the posture at the wheel (`MotionLibrary.seated()`).
`repair`, `tool_use` and their kneeling versions may hold several strokes: the tool makes one every 0.68 seconds.

| Motions | |
|---|---|
| Moving | `idle` `walk` `run` `crouch_idle` `crouch_walk` `jump` `fall` `land` `kneel` |
| Using | `interact` `open_door` `close_door` `open_lid` `close_lid` `inspect` `check_oil` |
| Working | `repair` `kneel_repair` `tool_use` `kneel_tool_use` `pour` |
| Car | `enter_vehicle` `exit_vehicle` `drive`, and `enter_vehicle_right` `exit_vehicle_right` for right-hand drive |

## Events: when the real effect happens

The last column of `MOTIONS` places events in a clip, as a fraction of its length. The clip calls
`CharacterAnimationController.animation_event()`, and the game reacts. Adjust the fraction to your clip.

| Event | Effect |
|---|---|
| `contact` | the door or lid moves, through `HingedPanel`; when getting in, the car door opens |
| `look` | the inspection screen opens |
| `stroke`, `stroke_back` | sound of the tool; in a longer clip they are repeated for every 0.68 seconds (`pour`: 1.36) |
| `step_left`, `step_right` | footstep |
| `seated`, `outside` | the car door closes behind the driver |
| `pull`, `read` | none yet; the dipstick is timed by `ToolController` |

If an event does not come, a timer does the same a moment later, so a wrong clip cannot block the game.
Work that takes time (hold E) is finished by `InteractionController` and `VehicleService`, not by the clip.

## Add a new motion

1. `motion_library.gd`, `MOTIONS`: `&"wave": [1.2, false, "waving", {&"contact": 0.5}],`
   (seconds, loops, other names, events). Without a clip it is now a placeholder.
2. Optional, without a clip: a function with the name of the motion. `t` runs from 0 to 1.

   ```gdscript
   func _wave_hand(t: float) -> BodyPose:  # for a motion called "wave_hand"
       var p := BodyPose.new()             # standing, arms down; metres, facing -Z
       p.wrist[&"Right"] = Vector3(0.4, 1.7 + 0.05 * sin(t * TAU * 2.0), -0.2)
       return p
   ```

3. `character_animation_controller.gd`, `STATES`: `&"Wave": &"wave"`. The transitions are made by themselves.
4. Play it with `player.animation.play_once(&"Wave")`, or connect it to an action.

## Add a new action

1. `action_catalog.gd`, `ACTIONS`: the state, a `low` state for targets near the ground, how the hands `move`
   (one of the movements in `ToolController`), and `wait` if the effect waits for `contact`.
2. Give the target that action: `interactable.get_action = func() -> StringName: return &"wave"`.
   The effect itself stays in the target's own `interact` or work functions.

Hands are placed on tools, panels and the steering wheel by `ArmIK` after the animation, so a clip only has to
bring the body into the right posture.

## Check it

```powershell
powershell -ExecutionPolicy Bypass -Command "& C:\CarDesigner\tests\run_tests.ps1 -Suites character,models,third_person,first_person,actions,actions_work,seat"
```

`character` checks that every state has an animation and that all tracks find their bones.
To look at it: `godot --path . res://tests/screenshots.tscn -- --character --out=<existing folder>`.
