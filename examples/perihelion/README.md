# Perihelion

Orbit a black hole surrounded by 1,000,003 particles. The program needs a
Vulkan 1.1 driver and a desktop display. A software Vulkan device works for
inspection but can be slow. Run `neojac dev perihelion` in this directory
or open it with `neojac desktop .`, enable **Settings → Workspaces → Game
Studio**, then choose **Studio → Run**.

Drag to orbit or use **WASD**. **Q/E** roll the camera, **↑/↓** zoom,
**Space** pauses, **R** resets the view and **Esc** closes the game.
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

For a textured material, call `gpu.texture(4, width, height, rgba)` with
packed RGBA8 bytes. Use `srgb=False` for linear data. Give the fragment
stage a two-component input named `uv` and a four-component parameter
bound by `Port("albedo", "texture", 4, uv="uv")`. Reading `albedo[i, 0]`
returns the red component sampled at that fragment’s interpolated UV.
Bindings 4 through 11 use linear filtering and repeat addressing.

Pass the camera and simulation parameters to `gpu.frame`. Use
`gpu.download` and `gpu.capture` only for explicit inspection. Both wait
for earlier GPU work and transfer data back to the CPU.
