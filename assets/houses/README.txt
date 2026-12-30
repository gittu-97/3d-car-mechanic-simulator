House models of the town: .glb, .gltf, .fbx or .tscn. The game uses every file here in turn.

To use your own house: put the file here, open the project once in Godot, and remove villa.glb
(with its villa_* files) if only yours should appear. With no model at all the simple houses return.

The model: metres, front towards +Z, standing on y = 0, up to about 14 m wide and 13 m deep.
The driveway leads to x = 4.25 and the path to x = -0.2 (from the middle of the model).

Optional names in the model:
  mesh "Details..."        only drawn within 75 m
  mesh "Palms..."          ignored when the size is measured
  mesh "...-convcolonly"   collision shape; without any the house gets one box
  material "Stucco"        painted in different colours
  material "Window..."     lit at night

villa.glb is made by tools/build_house.py.
