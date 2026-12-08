# Turning a mock-up into VGA RTL (640×480, 12-bit colour)

Facts about our design come from the RTL; the rest is **inference / team practice**.

## The canvas
- 640×480 @ 60 Hz, pixel every 4 clocks (`tick_pixel`), 12-bit colour (4 bits per channel → 16 levels each;
  pick colours as `12'hRGB`). (`rtl/video/vga_sync.v`, `vga_renderer.v`)
- Board: x 220..420, y 50..450, cells 20×20 px with a 1-px gap. (`vga_renderer.v` localparams)
- RGB is combinational from the renderer (~27 ns path, changes every 4 clocks); only HS/VS are registered.
  Registering RGB as-is fails timing (WNS −16.9 ns). (docs/TESTING.md, Board test 2026-12-08)

## Cost rules of thumb
- Every extra text string / panel adds compare logic on `pixel_x/pixel_y`. Prefer **few fixed boxes** with
  power-of-two sizes and positions aligned to multiples of 8/16 → shifts instead of divides.
- Fonts: a 5×7 or 8×8 glyph ROM indexed by `(pixel_x - X0) >> scale` is cheap; only include the letters you
  use (#90 has A D E G M O P R S U V; START needs T, BTNU needs B N T).
- Digits from BCD (score_bcd is already BCD) → no binary-to-decimal divider needed.
- Avoid `/` and `%` by non-power-of-two in the renderer (they are big LUT chains); CELL_SIZE 20 already
  costs dividers — keep new panels power-of-two.
- After any renderer change: `bash scripts/sim/run_all.sh`, Vivado build, `py scripts/vivado/check_timing.py`.

## Fast iteration loop (team practice)
1. Mock up in HTML/canvas at 640×480 with the exact `12'hRGB` colours (×17 to get 8-bit), view it on the
   projector or full-screen at 1080p, run the checklist.
2. Freeze coordinates in a table (x, y, w, h, colour, text) in the PR — that table is the Verilog spec.
3. Write the renderer with those localparams; extend `tb_vga_renderer` with a check per box (sample
   one pixel inside and one just outside).
4. Board test, photo under `media/ui/`.
