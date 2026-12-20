# Perihelion

Orbit a black hole surrounded by 1,000,003 particles. Open this project
with `neojac desktop .`, enable **Settings → Workspaces → Game Studio**,
then choose an app in **Studio** and press **Run**.

| App | Standalone command | Requirements |
|---|---|---|
| **observatory** | `neojac dev observatory` | A WebGPU browser on localhost or HTTPS. Open the printed URL. |
| **perihelion** | `neojac dev perihelion` | A desktop display and Vulkan 1.1. A software device works for inspection but can be slow. |

Both players use the same Jac simulation, shaders, camera and frame plan.
Observatory prepares a 15 MB scene on the first visit and serves the same
file until restart. The browser runs the simulation
on its GPU. In **Builds**, look for **Orbit** and **display**. Both draw
steps share one display pass. Timing requires GPU timestamp support.
**Pipeline setup** shows how long the WebGPU player spent preparing
the frame plan before it could draw. The pass count here includes
each draw separately, even when they share a timing measurement.

Drag to orbit or use **WASD**. **Q/E** roll the camera, **↑/↓** zoom,
**Space** pauses and **R** resets the view. Scroll to zoom in the browser.
**Esc** closes the native window.
Use the Studio camera menu to switch to a polar or edge-on view. Choose
**Photon ring → Frame** for a close look at the corona. **Source** opens
the shader code.

## Reading the frame graph

1. **Orbit** updates four floats per particle in storage binding 0. The final
   group of 128 threads has only 67 particles to update. The generated compute
   stage checks its invocation index before accessing the buffer.
2. **Photon ring** draws a full-screen triangle from binding 1. Its fragment
   stage shades the corona.
3. **Accretion disk** reads binding 0 in the vertex stage. The graph orders the
   compute writes before those reads. Each projected point contributes light
   through additive blending.

`kernel(f).code("portable")` supplies the stage body to `shader`. Each
parameter after the integer invocation index has a named `Port`, in parameter
order. Use scalar `f32` uniforms in slots 1 through 31. Slot 0 holds the
invocation count. Storage bindings 0 through 3 accept rows of one to four
floats. The vertex stage writes a four-component clip position. Outputs and
fragment inputs must agree on location and width. The fragment stage writes
all four components of its color.

To bind a region of a larger buffer, use a zero-based start row such as
`Port("dust", "storage", 0, first=128)`. Kernel row zero then refers to
buffer row 128. The full invocation range must fit every binding.
Ports that share a storage binding must have the same row width. If either
port writes, their row ranges must be disjoint. A dispatch of 128 rows
can read the first 128 and write the next 128 with `first=128` on the
destination port. The frame plan rejects overlapping writes.
Set a uniform port’s `key` to use a different name in the frame values,
for example when two parts use the same shader with independent poses.
For a full-screen triangle, `Port("triangle", "fullscreen")` supplies the
three two-component corners without an uploaded vertex buffer. Draw
three vertices with triangle topology.

For a textured material, import `Image` and `decode` from `engine.image`.
Call `gpu.texture(4, decode(source))` with PNG or JPEG file bytes, or
`gpu.texture(4, Image(width, height, rgba))` with packed RGBA8 pixels.
Use `srgb=False` for linear data. Give the fragment
stage a two-component input named `uv` and a four-component parameter
bound by `Port("albedo", "texture", 4, uv="uv")`. Reading `albedo[i, 0]`
returns the red component sampled at that fragment’s interpolated UV.
Imported textures in slots 4 through 259 use linear filtering and repeat
addressing. A single fragment stage can sample up to 16 distinct images. Offscreen targets share these slots and clamp at the edge.
They use nearest sampling unless you pass `linear=True` to `gpu.target`.

For a texture array, pass a nonempty list of equal-sized images to
`gpu.texture(4, images)`. Each layer gets its own mip chain. Give the
fragment shader a scalar input with `Port("sheet", "input", 1)` and
sample with `Port("albedo", "texture", 4, uv="uv", layer="sheet")`.
Supply the same zero-based layer number at all three corners of a triangle.
Studio shows the layer count and the name of the selector in the binding.

Use `offset=(-1, 0)` on a texture port to sample one texel to the left.
Bind several ports to the same texture and UV input with different offsets
for spatial filters. Components range from −8 to 7. Use offsets with
regular texture samples. Gathers and virtual pages have their own addressing.

To move the sample by a different amount at each pixel, bind a texture
such as `Port("motion", "texture", 8, uv="uv")` first. Then use
`Port("history", "texture", 19, uv="uv", displacement="motion")`.
The regular sample adds the first two components of motion to its UV
coordinates. A displacement of 0.5 moves half a texture width or height.

To read one component across the four nearest texels, pass `gather=0`
for red, 1 for green, 2 for blue or 3 for alpha on a texture port. The
result is ordered lower left, lower right, upper right, upper left with
V increasing down. A two-component `fraction` port at the same binding
gives the horizontal and vertical weights between texel centers. The
deferred renderer uses this pair for percentage-closer shadow filtering.

Use `gpu.target("Surface", 4, ["rgba8", "rgba16f"], width, height, depth=True)`
to allocate two outputs and a depth buffer. Draw to `target="Surface"` with
`depth="write"` and fragment colors at locations 0 and 1. Keep each target's
draws together. A later pass can sample slots 4 and 5. Finish with a draw
to the default display. Use `span = gpu.index(vertex_count, mesh.indices)`
and pass `indices=span` to each draw that reads that mesh. Draws in the
same frame plan can reuse a span. A single-channel `r16f` attachment
stores the red component of a color output, useful for depth or masks.

For the screen-space width of an interpolated input, bind an additional
fragment parameter of the same width and location with the role `fwidth`.
For division, use a denominator the compiler can prove stays nonzero on
the GPU, such as `max(f32(0.00001), distance)` for a positive distance.

Pass the camera and simulation parameters to `gpu.frame`. On Vulkan, use
`gpu.download`, `gpu.capture` and `gpu.png` only for explicit inspection. They wait
for earlier GPU work and transfer data back to the CPU.
