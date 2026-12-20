# Greywake

This example uses **Engine 0.5 Preview**. To try a release build outside
Studio, run the build commands below from this directory, then move the
resulting executable to an empty directory. Run the browser programs on
localhost and open their printed URL in a WebGPU browser. The native flight
requires Vulkan. On macOS, install the Vulkan loader and MoltenVK.
If you use `--assets`, distribute the cooked archive with the native game.

Choose **greywake** for the browser race, **passage** for the
[WebGPU tour](#beacon-sound-tour) or **beacon** for the [native flight](#beacon-sound).

## Harbor time trial

Pilot the launch through the three glowing buoys in order and finish at the
lighthouse dock. The timer starts when you sail. A bell marks each crossing.

Open this directory with `neojac desktop .`. Turn on **Settings → Workspaces →
Game Studio**, choose **Studio**, then **Run**. For a standalone browser game
run `neojac dev greywake`. Use a WebGPU browser with WebAssembly on localhost
or HTTPS. If your desktop webview cannot open a WebGPU device, run
`neojac code` and open its local URL in a WebGPU browser to use Studio.

- Drag to orbit. Scroll to zoom, click to select and press **F** to frame.
- **W/S** control the throttle and **A/D** steer. The arrow keys work too.
  **Space** starts or pauses the run. **R** rewinds.
- On a touch screen, hold **↑** or **↓** with your right thumb and
  steer with **←** or **→** on the left. Tap **Play** or **Pause** to
  toggle the race and **↺** to rewind. Touch the scene to show the
  controls again after using a keyboard or controller.
- With the game focused, press a button on a standard gamepad. Use the left
  stick or directional pad to sail. The right and left triggers also give
  forward and reverse thrust. **Start** pauses or resumes and the left
  center button rewinds. Pause and rewind are solo controls.
- In Studio, choose **Fly** to move the camera with WASD. Choose **Dolly**
  to see the camera track or **Map** to inspect the course from above.
- In **Playtest**, choose **Harbor approach** for the automatic pilot.
  Rewind and replay to check the run. One tick is 1/60 second. Recording
  stops after ten minutes. A packed input is steering plus three times the
  throttle, each control taking the value −1, 0 or 1.
- Capture a take, select it and choose **Compare with current** to reproduce
  the view against the running game. The comparison restores the live run.

The game is written in Jac. The browser renderer uses the WebGPU backend
from Three.js. See `three/VENDORED` for the exact build and `three/LICENSE`
for the license. The WGSL water and sky shaders, geometry and synthesized
bell belong to this example.

## World and collision inspection

Choose **Physics** to see Rapier's live collider geometry. From a fresh run
hold W to push the floating crate off course. The hull and cargo use buoyancy
at four points, and the propeller loses thrust as the hull leaves the water.
The game saves the rigid-body world every 300 ticks. Rewinding restores
that checkpoint and simulates the remaining inputs.

In **Fly**, use WASD to explore the islands. **Streaming** shows the three
mesh resolutions. Each cell covers 32 metres. The camera holds a 9 × 9
window of meshes. The simulation holds separate heightfields around the
boat and the crate, sampled from the same terrain. Moving the camera
therefore cannot unload the ground under a moving body.

The game uses the WebAssembly build of Rapier in `physics/`. Its version
and Apache 2.0 license are included there.

## Race with another player

Choose **Multiplayer → Host race**. In a second browser on this machine, open
the address next to the room code. Choose **Multiplayer**, enter the eight
characters and choose **Join**. The host starts a three-second countdown.
Up to four players share a race. Steer with WASD. Each boat runs its own
physics so you can pass through another player's translucent boat.

The native race service orders inputs at 60 Hz. It returns a neutral control
after half a second of silence. An absent player loses their place after
30 seconds. Leaving as host closes the room. A race lasts up to ten minutes.

In Studio, **Playtest** shows the round trip, server and local ticks, and
other players' objectives. Capture a take while racing. Leave the race to
rewind or compare it. The take includes the other boats' inputs. The room
code and seat credentials stay out of it.

For a standalone local build, run `neojac build greywake --release -o build/greywake`
and start `build/greywake`. Open the displayed address to play.

## Inspect animation and cost

Choose **Sequence → Wingbeat**, then **Frame** and **Isolate**. Scrub between
ticks 9 and 27 to compare the upstroke and downstroke. The inspector reports
the four joints of the skinned mesh under **Local pose**. Compare the
left wing with its tip and watch the signed rotation about Z change. **Assets** shows vertex and
index storage, material types and surface properties for the selected model.

**Builds** shows the WebGPU adapter and measures frame intervals. If the
adapter offers `timestamp-query`, it also shows GPU render time. Each measurement retains up to 240 samples.
Compare **Device** and **Adapter** under **WebGPU limits** to see which
texture and buffer sizes the browser granted this run.
Starting a run clears the timing history. GPU samples arrive asynchronously.
The frame budget uses the 60 Hz simulation target.

## Beacon Sound tour

Choose **Studio → passage → Run** in a WebGPU browser. The tour follows the
native flight's dolly through the channel, up to the lantern and out over
the bay. The browser renders the scene at 1280 × 720 from the same geometry,
light and animation inputs as the native flight. It downloads about 10 MB
at startup and expands the plan to about 55 MB. The first visit cooks the
scene. Other clients reuse the file until the server restarts. Playback
and seeking run locally.

In **Sequence**, drag to 7 seconds (tick 420) and select **Windward** to
inspect the sail animation. Choose **Capture**, move to 2 seconds, then
select the take and choose **Compare with current**. The game renders the
saved camera position again with a fresh lighting history. **Return to live**
takes you back to the 2-second mark. Use **Builds** for GPU timings when
the adapter supports timestamp queries.

For a repeatable comparison, build the native flight as described below
and export both views with `build/beacon --sequence shot 120 420 300`. Compare
`shot0120.png` and `shot0420.png` with browser captures at those ticks.
Both renderers reset history and accumulate the same four subpixel
samples for a still. Playback and scrubbing use one sample per frame.
On fast displays the browser draws between the 60 Hz keyframes.
Camera motion, sunlight, waves, the buoy and the cutter interpolate at
each refresh. The timeline reports the closest tick. Seeks and stills
use exact ticks. Subpixel sampling advances once per submitted frame
and resets on a cut.
The 720p reference targets at least 0.99 mean structural similarity
across 8 × 8 luma blocks and at most one level of mean absolute RGB
error per channel on the 0–255 scale.
A browser replay of a saved take on the same device should match exactly.

The tour targets 256 MiB or less in requested buffers and textures.
In **Builds**, the texture total counts the depth buffer once for each
resolution, even when several shadow pages use it. On
the reference RTX 5090, aim for 16.67 ms or less at p95 for both frame
completion and measured GPU passes. Replay from the start and read
**Builds** at seven seconds. Each window holds up to 240 measurements.
Use at least 120 samples for each reading. Frame intervals include
browser scheduling. Check those separately for uneven playback.

Run `neojac dev passage` for standalone playback. **Space** toggles play,
**Left** and **Right** step one tick, and **Home** returns to the start.
Drag the scrubber to jump anywhere. At the end, choose **Replay**.
To build a local server with the tour and its browser player, run
`neojac build passage --program --release -o build/passage`. Start
`build/passage` and open the printed address.

## Beacon Sound

Choose **Studio → beacon → Run** or run `neojac dev beacon` in this directory.
You need a Vulkan 1.1 display with floating-point color attachment support.

Drag to look around or use the arrow keys. Fly with **WASD**, use **Q/E**
to descend or climb and hold **Shift** for speed. **Space** pauses the
sun and waves. **R** returns to the approach. **Esc** closes the window.

With the flight window focused, use a standard gamepad's left stick to
move, right stick to look and bumpers to descend or climb. Press the
left stick for speed. The bottom face button starts a cockpit run.
Use **Start** to pause or resume and the left center button to return
to the approach. In the cockpit, the left stick or directional pad and
the bumpers control thrust. Replay uses the same recording as keyboard flight.

Choose **Channel** for the waterline or **Beacon** for the lantern. Save a
view, move and recall it to restore your position, direction and lens.
Moving off a preset or framing a grove or gate switches the selector
to **Free**. Choose the preset again to return to it. Select **Free**
while following a moving subject to detach the camera in place.
In **Playtest**, pause and step to advance the waves by 1/60 second.
Press **Enter** for a timed run from the cockpit. Use **W/S** for forward
or reverse thrust, **A/D** for lateral thrust and **Q/E** for altitude.
Cross Jetty, Lantern, Narrows and North pass in order, heading north.
Aim for the moving cyan lights. Amber gates lie ahead and green ones
are complete. Inspect **Signal bands** in World to see the compute
dispatch and the exact rows it changes.
The harbor bell climbs in pitch at each crossing. Its position follows
the hoop as you fly away. Rewinding clears the sound. Use `--mute` on the
built program to play without opening an audio device.
Use **R** to leave the cockpit for inspection.

To fly against a second pilot, build the program and start a dedicated
server. Use three terminals on the same computer for this example.

```sh
neojac build beacon --program --release -o build/beacon
build/beacon --host 127.0.0.1 49060
```

Run `build/beacon --join 127.0.0.1 49060` in each of the other two
terminals, or enter `--join 127.0.0.1 49060` in the Studio app arguments
for one player. Add `--pilot` to fly either lane automatically. The server
hosts one race, needs no graphics device and exits when the race ends.
Use trusted peers only. These connections have no authentication or encryption.

A three-second countdown starts when both players are ready. **Playtest**
shows the server and local ticks, the last input round trip and rival
progress. The server scores each flight at 60 Hz. Equal finish ticks tie.
The second pilot has 30 seconds to finish after the first, subject to the
ten-minute limit. Leaving early ends the race for both players.

Choose **Leave race** or press **L** to return to solo play. The game
discards unconfirmed controls. You can now replay your own confirmed
flight, including after a disconnect. The rival belongs to the live race
and stays out of the recording.

In **Playtest**, choose **Fly the channel** to run the pilot. Click a split
in **Gameplay** to rewind, then replay or resume flying. The flight records
up to ten minutes of input. Live input after rewinding replaces the future.
**Step** follows recorded input while it is available. At the finish or
the recording limit, rewind before stepping again.

**Capture** keeps the camera, inputs and frame. Click the thumbnail and
choose **Compare with current**. Drag the wipe to compare the saved PNG
against a fresh render of the same tick. This leaves the live flight alone.
**Replay inputs** starts the recorded run. Export a take before closing Studio.

Live flight combines successive subpixel samples. **Capture** and exported
images start fresh and combine four samples at a fixed time. This keeps
comparisons repeatable after a camera cut or a replay. In **World**, see
**Previous positions** for the vertex data retained before animation.
**Geometry** measures motion from both camera and object movement.
**Diffuse bounce** uses those vectors to find last frame’s light and
rejects history where new surfaces appear.

In **World**, inspect **Swell** to see the Jac compute pass that updates
201,601 water vertices. **Camera visibility** and **Sun visibility** test
bounds for batches of up to 64 triangles, including the full travel of each
wave. **Page 1 visibility** through **Page 9 visibility** test the region
near the camera. **Sun shadows**, the nine **Shadow page** draws and
**Geometry** share the same positions and indices. The pages give the
cockpit and nearby trees eight times the shadow detail per metre. Inspect
**Indirect batches** for the number tested. The visible count stays on the GPU. **Lighting** reads four surface textures and writes linear HDR.
For a depth culling comparison, set `GREYWAKE_OCCLUSION=1` before
starting **beacon**, the **passage** server or Studio. Restart the
running game or server after changing the setting. In **World**, compare
**Frustum visibility** with **Camera visibility**. The **Occluder depth**
pass and seven depth reductions let the GPU skip fully hidden meshlets.
With the setting enabled, `build/beacon --capture coast-` prints batch
and triangle counts before and after the depth test for each view.
These counts precede section masking. Compare **Channel** with
**Approach**. The open harbor defaults to off because the extra passes
can cost more than the saved shading.

In **World**, select **Atmosphere** to inspect the 192 × 108 sky table.
Switch to **Channel** to see the low sun reflected across the waves.
Select **Fog scattering** to inspect the 64 slices of mist above the
water. The lighthouse and cliffs interrupt the sunlight. In **Beacon**,
inspect **Fog point lights** for the glow around the lantern. **Fog lamp 1**
uses the six shadow maps at the keeper’s door. Follow the
three **Fog integration** passes to **Volumetric fog**. Compare the
waterline with the view from the lantern. The mist thins with altitude,
and the effect stops at the visible surface or 105 m, whichever is closer.
Both the flight and the browser tour use this volume.
Select **Screen reflections** and inspect the water below the shoreline in
**Channel**. The native flight and the WebGPU tour trace up to 90 m.
Reflections of objects fade at the screen edges. **Diffuse bounce** softens
reflected details on the water while preserving the sharp shore.
The scene uses `aerosol_depth=0.018` to keep distant gates readable.
Select **Point lights** for the lantern gallery and **Lamp 1** for
the keeper’s door. **Lamp 1 visibility** finds nearby shadow casters.
The six **Lamp 1 shadow** passes record the view from the porch light
in each direction at 256 × 256 pixels. The light can reuse visibility
while the scene streams no new bounds. The water and boat animate in
the shared position buffer, so the depth maps refresh each frame.
**Contact shadows** checks for nearby surfaces along a 0.6 m ray toward
the sun. Look at the base of the lighthouse and the trees in **Beacon**.
**Reflected sunlight** draws the sunlit coast into a 256 × 256 map.
Select **World bounce** to see how the camera view samples it for light
from nearby surfaces, including those just outside the frame.
**Diffuse bounce** transfers light from nearby visible surfaces before
the lens filter. It can pick up color from the lighthouse or the gates
where they face another surface on screen.
Inspect **Bloom 2x** through **Bloom 16x** for the filtered light around
the lantern and the bright reflections in the channel. **Tone mapping**
combines the four scales and prepares the image for the display. **Builds**
shows how many pipelines the renderer prepared for the frame graph.
The wide map and all nine pages share a pipeline. The chart shows each pass
separately when GPU timestamps are available. **World**
shows just the most expensive pass in the latest sample.

In **Assets**, select **Headland** to inspect **Adaptive geometry**. The coastline shares its vertices across
detail levels. Each patch keeps its border and switches triangles as
you fly. **Stored triangles** includes every alternative. **Full detail**
and **Coarsest** describe the two extremes before culling.

Click **Frame** for a close view of
the 8192 × 8192 stone and soil texture. Its 101 physical pages hold the terrain around the camera
at eight scales. The finest tiles cover two meters each. Move along the
shore to see the resident, pending, loaded and evicted counts change.
During flight, up to four new tiles arrive each frame. Captures finish
loading the requested view before reading its pixels.

Select **Mooring** in the outliner and click **Frame** to inspect the
red channel buoy. Its cylindrical float displaces water under a plane
sampled from the ocean shader’s twelve waves. A spring limits its distance
from the anchor. Open **Sequence**, pause at tick 45 and inspect the
position, velocity and spin under **Rigid body**. The WebGPU tour has
the same **Channel buoy** track and the recorded state at each tick.

Select **Windward** in the outliner and click **Frame**, or choose the
**Cutter** camera. The boat follows a closed course on a navigation mesh
built from the seabed. Its hull samples the same twelve waves as the water.
Beyond the harbor, the ocean mesh filters out wavelengths shorter than twice
the local vertex spacing. The seabed shapes foam and color along the shore.
The Windward pass skins the hull, main and jib in one GPU dispatch.
Under **Local pose**, check each sail’s parent, pivot and signed rotation
about Y. Select **Windward** in **Sequence** and compare ticks 108 and
258. The main and jib turn independently while both pivots stay fixed.
The trim clip lasts eight seconds. Vertex weights
keep them attached at the mast. The hull follows the water. Pose sampling
uses the selected tick, so jumping to another tick works without replaying
each wave. **Home** returns to the approach view.

In **Sequence**, choose **Play sequence** for a 12-second dolly from
the waterline to the lantern and out over the channel. Drag the playhead,
step a frame or select a track to inspect its subject. This freezes the
flight recording. During native playback the camera, moving scenery and
buoy follow the time between ticks. A saved take preserves that exact
position for comparison. Scrubbing still lands on whole ticks.
Resume in **Playtest** to return to the previous camera.
The built app can render the dolly without opening a window or an audio
device. Give `--sequence` the filename prefix, first tick, last tick
(inclusive) and stride. This example writes one PNG per second.

```sh
neojac build beacon --program --release -o build/beacon
build/beacon --sequence harbor- 0 720 60
```

To capture the three initial views without flying, run the built program
with a filename prefix. The following commands write `coast-Approach.png`,
`coast-Beacon.png` and `coast-Channel.png` in the current directory.

```sh
neojac build beacon --program --release -o build/beacon
build/beacon --capture coast-
```

### Cook the coast

Build the native program as above, then run it with the following arguments
to store the ocean, headland, lighthouse, sailboat and pine groves as
compressed meshes. Each part groups nearby triangles into meshlets
of up to 64 vertices and 64 triangles for camera and shadow culling.
Cooking runs without a window, GPU or audio device.

```sh
build/beacon --cook build/coast.zip
build/beacon --assets build/coast.zip --capture packed-
```

The packed views should match the three source views on the same device.
Use `--assets` with the absolute path of the pack in the **beacon** arguments
field to inspect it in Studio. With this option, missing or invalid entries
stop loading. Without a pack, the game builds procedural meshes and imports
the embedded lighthouse at startup. Rebuild the game and cook a new pack
after editing geometry, skin weights or textures. Rebuild older packs
for the NJMS 5 layout.

The lighthouse lives in `models/lighthouse.glb`. Edit it in a glTF authoring
tool and export a self-contained glTF 2.0 binary. The static mesh importer
uses the default scene, applies node transforms, and converts forward from
−Z to +Z. The masonry uses an embedded 512 × 512 PNG shared across
the limewash, red paint, stone and limestone. Follow the **Lantern rise**
track in **passage** to see the mortar lines up close. In **beacon**, switch
between **Beacon** and **Approach** to check the same texture at a distance.
Use opaque metallic-roughness factors with optional base color maps
of the same size. Keep luminous surfaces untextured with emission
proportional to the base color. Use static meshes without morph targets.
`engine.assets.import_gltf` also accepts a JSON document as bytes with a
dictionary of buffer and image URI strings mapped to their bytes.

In **Assets**, select **Lighthouse** to inspect its source, vertex count,
buffer size and material colors. Scroll to **Base color maps** to see
the limewash texture. Match **Layer 0** to its materials below.
**Frame** takes you to the lantern.
Select **Sailboat** and click **Frame** to follow the cutter.

Search for **Pines** in **Assets**. Each grove combines trees in one
12-metre cell. Frame a grove and fly away from it to see the change in
detail. At 48 metres from its center, the camera and shadow passes both
switch to the simpler trees. Assets shows the triangle count and number of
draw batches at each level. Expand a color to see which other groves use it.

Search for **Canopy** to see groups of neighboring groves. At a distance,
one mesh of treetops replaces several groves. The selector uses lens angle,
frame height and a 14-pixel error budget. **Detail mesh** shows **Combined**
or **Individual groves**. Choose **Frame** to examine the smaller groups
and **Home** to return. **In canopy** means a larger mesh currently draws
that grove. Rebuild any older pack to include the canopy meshes.

The generated scene keeps both levels in memory. With `--assets`, the
simpler trees stay loaded and the game requests detail within 51 metres.
The extra three metres give the worker time to read each mesh before the
switch. A camera jump may briefly show the simpler trees. Capture and
offline rendering wait for detail. Rebuild older packs with `--cook` to
include the meshlet boundaries and the compressed index sequences.

In Assets, **Detail mesh** reports **Proxy only**, **Loading** or
**Resident**. **All levels** counts the full uncompressed mesh data.
The game sizes the pool for overlapping requests using the packed
vertex and batch counts. Open **Builds** to check the 2.36 MiB
geometry pool, pending data and
loaded and freed grove counts. The static coast, distant trees, visibility
buffers and transfer memory are separate. For a quick check, frame
**Pines-7-7**, return Home and watch the resident count change.
