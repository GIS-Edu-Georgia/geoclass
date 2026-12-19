# 3D view of the terrain areas: design

Owner's request (saved 2026-12-19, started the same day): "3D რუკა უნდა ჩავუშვათ რელიეფებზე სადაც იქნება თამაშში". The owner chose **a view to look at**: students and teachers turn the area around to understand the relief. Answers stay on the flat map.

## What the user sees

- Every terrain game map (profile, slope, viewshed, watershed, hydrology, least-cost path; student play, the big screen, the teacher's session pages, the areas page) gets a **3D** button in the map's corner.
- It opens a full-screen 3D model of the area:
  - **one finger:** sideways drag turns it, up and down drag tilts it;
  - **two fingers:** zoom; on a computer the mouse wheel zooms;
  - a **"height exaggeration"** slider, ×1–×3, starting at ×1.5. Flat valleys hardly show at ×1;
  - a **reset** button, a **north arrow** that turns with the model, and the area's **lowest and highest point** in metres;
  - the data credit, the same as on the flat map.
- On the surface lies **what the flat map showed** when 3D was opened: the shaded relief, the slope classes if they were on, and the game's own layers (an answer's result, the class's lines, markers). Students see nothing in 3D they didn't already see on the flat map.
- Under the layers the surface is coloured by height (green low, brown and white high), so the model reads without the base map.

## Approaches considered

1. **Draw it with Flutter's own canvas (chosen).** A triangle mesh from the area's height grid, drawn with `Canvas.drawVertices` and a picture laid over it. It works the same on Android, the web and the big screen, and needs no new dependency. It draws a few tens of thousands of triangles, enough for 20 km areas on 30 m cells thinned to ~180 per side.
2. **A 3D engine library (three.js in a web view, flutter_gl and the like).** It looks better, but adds a heavy dependency, behaves differently on web and Android, and the Flutter packages are poorly kept. Rejected: the owner's rule is no dependency without need.
3. **Map library terrain (MapLibre).** It needs terrain tiles served from somewhere and replaces the map stack. Rejected as far too big for a view.

## How it is built (builder's calls, stated)

- **The picture on the surface** is captured from a hidden copy of the flat map, fitted to the grid, with the same layers but no base tiles. Base tiles are left out because they come from other sites and the web may refuse to copy them. A texture coordinate is computed for each mesh point from its own map position, so the picture lines up exactly. Until the capture is ready, or if it fails, the surface shows the height colours and the shaded relief made straight from the grid.
- **Mesh:** the cell centres, every k-th cell so that neither side has more than 180 points. A triangle touching an empty cell is left out.
- **Drawing order:** far to near (painter's order), sorted when the view turns. A height field seen from above needs no depth buffer.
- **Perspective:** mild, with a camera at a fixed distance. Tilt runs from 15° to 90°, where 90° is straight down.
- **No game code changes.** `MapWorkspace` passes its own layers and switches to the 3D page.
- **Nothing is sent and nothing is stored.** It works offline once the area is loaded.

## Not in scope

Answering in 3D, the base map tiles in 3D, animation and fly-throughs, VR.

## Checks

- Unit tests:
  - the mesh skips empty cells and keeps to the size cap;
  - straight down, north is up, and turning 180° flips it;
  - drawing order puts nearer triangles later;
  - height colours; texture coordinates.
- Widget tests: the 3D button opens the page; the slider and reset work; the page opens without the capture.
- Browser check on the local build, desktop and phone width.
