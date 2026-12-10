<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This design draws an animated rainy night on a 640×480 VGA display. It has no
framebuffer: the colour of every pixel is computed on the fly from its x/y
position and a frame counter.

- **Rain columns:** The screen is split into narrow columns. Each column
  scrambles its own index with XORs of bit-rotated copies to get pseudo-random
  properties: a fall speed, a starting offset and an x-position inside the
  column. The drop's height is worked out each frame from the frame counter,
  so no per-drop state is stored.
- **Two layers:** Near drops use 8-px columns, are 16 px long and fall at 4 or
  6 px/frame, with a bright leading end and a dim tail. Far drops use 4-px
  columns, are 8 px long, fall at 2 or 3 px/frame, are sparser and are drawn
  faintly to give depth.
- **Letter "N":** A 256×256 "N" in the centre of the screen is built from two
  vertical bars and a diagonal, using only subtractions and comparisons. Near
  drops fall in front of it and far drops behind it.
- **Wind:** Adding `y/4` to the x position tilts every rain column, so the
  drops fall diagonally.
- **Lightning:** The sky flashes white, and the drops and the letter show up
  as dark silhouettes.

All speeds are made from shifts and additions, so the design uses no
multipliers.

## How to test

1. Connect a TinyVGA PMOD to the output pins and plug in a VGA monitor.
2. Set the clock to 25.175 MHz (25 MHz also works on most monitors) and
   release reset.
3. Rain should start falling over a blue "N".
4. Hold `ui_in[0]` to turn on wind.
5. Hold `ui_in[1]` to flash lightning.

You can also try the design in the browser at https://vga-playground.com.

## External hardware

- TinyVGA PMOD (VGA output on `uo_out`)
- VGA monitor
