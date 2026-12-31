class_name Layers
## Physics layer bit masks. Keep in sync with [layer_names] in project.godot.

const WORLD := 1
const VEHICLE := 2
const PROPS := 4
const PLAYER := 8
const INTERACT := 16
const PEOPLE := 32
const ROAD := 64  ## speed bumps, for feet; the wheels of cars ask RoadRelief
const SOLID := WORLD | VEHICLE | PROPS
