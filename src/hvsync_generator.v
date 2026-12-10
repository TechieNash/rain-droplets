`default_nettype none

module tt_um_rain_droplets(
  input  wire [7:0] ui_in,
  output wire [7:0] uo_out,
  input  wire [7:0] uio_in,
  output wire [7:0] uio_out,
  output wire [7:0] uio_oe,
  input  wire       ena,
  input  wire       clk,
  input  wire       rst_n
);

  // VGA signals
  wire hsync, vsync, video_active;
  wire [9:0] pix_x, pix_y;

  hvsync_generator hvsync_gen(
    .clk(clk), .reset(~rst_n),
    .hsync(hsync), .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x), .vpos(pix_y)
  );

  // ---- Registered outputs ----
  reg       hs1, vs1, act1, hs2, vs2;
  reg [5:0] rgb_out;                       // {R[1:0], G[1:0], B[1:0]}
  assign uo_out  = {hs2, rgb_out[0], rgb_out[2], rgb_out[4],
                    vs2, rgb_out[1], rgb_out[3], rgb_out[5]};
  assign uio_out = 0;
  assign uio_oe  = 0;
  wire _unused_ok = &{ena, ui_in[7:2], uio_in};

  // ---- Frame counter ----
  reg [10:0] tick;
  always @(posedge clk) begin
    if (~rst_n)                        tick <= 0;
    else if (pix_x == 0 && pix_y == 0) tick <= tick + 1'b1;
  end
  wire [8:0] counter = tick[8:0];

  // =========================================================
  // Stage 1: per-pixel precompute
  // =========================================================
  wire       water_c = (pix_y >= 10'd400);               // bottom 80 rows
  wire       wob     = pix_y[2] ^ counter[3];            // ripple wobble
  wire [1:0] bay     = {pix_x[0] ^ pix_y[0], pix_y[0]};  // 2x2 dither
  wire [9:0] fy      = pix_y - 10'd440;                  // fish lane: rows 440..455

  reg [9:0] sx, lx, ly, ld, kx, ky, fx;
  reg [8:0] y4, y6;
  reg [2:0] sky_idx, fvv;
  reg       odd_row, water, horizon, flash, finrow;

  always @(posedge clk) begin
    // Wind slant for rain columns
    sx <= ui_in[0] ? pix_x + {2'b00, pix_y[9:2]} : pix_x;

    // Letter coordinates; mirrored (with ripple) below the horizon
    lx <= pix_x + ((water_c & wob) ? 10'd834 : 10'd832);       // x - 192 (+2)
    ly <= water_c ? 10'd655 - pix_y : pix_y - 10'd144;
    ld <= water_c ? pix_x + pix_y + (wob ? 10'd203 : 10'd201)  // lx - ly + 24
                  : pix_x - pix_y + 10'd1000;

    // Ship coordinates (64x24, on the horizon), mirrored in the water
    kx <= pix_x - tick[10:1] + ((water_c & wob) ? 10'd2 : 10'd0);
    ky <= water_c ? 10'd423 - pix_y : pix_y - 10'd376;

    // Fish: one lane swimming right at 1 px/frame
    fx     <= pix_x - tick[9:0];
    fvv    <= {~fy[2], fy[1:0]};
    finrow <= (fy < 10'd16) && ((fy[3:2] == 2'b01) || (fy[3:2] == 2'b10));

    // Rain: y minus fall distance (4 or 6 px/frame)
    y4 <= pix_y[8:0] - {counter[6:0], 2'b00};
    y6 <= pix_y[8:0] - ({counter[6:0], 2'b00} + {counter[7:0], 1'b0});

    // Dithered sky gradient index (0..4)
    sky_idx <= {1'b0, pix_y[8:7]} + {2'b00, (pix_y[6:5] > bay)};

    odd_row <= pix_y[0];
    water   <= water_c;
    horizon <= (pix_y == 10'd400);
    flash   <= ui_in[1] | ((counter[8:4] == 5'b11111) & counter[1]);

    act1 <= video_active;
    hs1  <= hsync;
    vs1  <= vsync;
  end

  // =========================================================
  // Stage 2: drawing
  // =========================================================

  // ---- Rain: 8-px columns, 16-px drops ----
  wire [6:0] c1    = sx[9:3];
  wire [7:0] h1    = {c1, c1[6]} ^ {c1[3:0], c1[6:3]} ^ 8'hA7;
  wire [8:0] pos1  = (h1[3] ? y6 : y4) + {h1, h1[0]};
  wire       drop1 = !water && (pos1 < 9'd16) && (sx[2:0] == h1[6:4]);

  // ---- Letter N (and its reflection) ----
  wire in_box  = (lx[9:8] == 2'b00) && (ly[9:8] == 2'b00);
  wire letter  = in_box && ((lx < 10'd48) || (lx >= 10'd208) || (ld < 10'd48));
  wire let_sky = letter && !water;
  wire let_ref = letter && water && !odd_row;

  wire core = (ly >= 10'd6) && (ly < 10'd250) && (lx >= 10'd6) && (lx < 10'd250) &&
              ((lx < 10'd42) || (lx >= 10'd214) || ((ld >= 10'd6) && (ld < 10'd42)));
  wire rim  = letter && !core;

  // ---- Ship ----
  wire       ship_box = (kx < 10'd64) && (ky < 10'd24);
  wire [6:0] hsum     = kx[5:0] + {3'b000, ky[2:0]};
  wire       hull     = (ky >= 10'd16) && (kx[5:0] >= {3'b000, ky[2:0]}) && (hsum < 7'd64);
  wire       cabin    = (ky >= 10'd9) && (ky < 10'd16) && (kx >= 10'd18) && (kx < 10'd44);
  wire       funnel   = (ky >= 10'd3) && (ky < 10'd9)  && (kx >= 10'd26) && (kx < 10'd32);
  wire       mlight   = (ky < 10'd3) && (kx >= 10'd28) && (kx < 10'd30);
  wire       win      = cabin && ((ky == 10'd11) || (ky == 10'd12)) &&
                        (kx >= 10'd20) && (kx[2:0] < 3'd3);
  wire       ship     = ship_box && (hull || cabin || funnel || mlight);
  wire       ship_sky = ship && !water;
  wire       ship_ref = ship && water && !odd_row;
  wire       blink    = mlight && tick[5];

  wire [5:0] ship_c  = blink ? 6'b11_00_00 : win ? 6'b11_10_00 : 6'b00_00_00;
  wire [5:0] shipr_c = blink ? 6'b10_00_00 : win ? 6'b10_01_00 : 6'b00_00_00;

  // ---- Fish (16x8 sprite, head on the right) ----
  // Each 128-px cell: {present, colour, slot[2:0]}
  reg [4:0] fcell;
  always @(*) begin
    case (fx[9:7])
      3'd0: fcell = 5'b1_0_011;
      3'd1: fcell = 5'b0_0_000;
      3'd2: fcell = 5'b1_1_110;
      3'd3: fcell = 5'b1_0_001;
      3'd4: fcell = 5'b0_0_000;
      3'd5: fcell = 5'b1_1_100;
      3'd6: fcell = 5'b1_0_010;
      3'd7: fcell = 5'b0_0_000;
    endcase
  end

  reg [15:0] fbits;
  always @(*) begin
    case (fvv)                     // bit n = column n (tail at 0, nose at 15)
      3'd0: fbits = 16'h0FC0;
      3'd1: fbits = 16'h1FE3;
      3'd2: fbits = 16'h2FF7;      // eye gap at column 12
      3'd3: fbits = 16'h7FFF;
      3'd4: fbits = 16'h7FFF;
      3'd5: fbits = 16'h3FF7;
      3'd6: fbits = 16'h1FE3;
      3'd7: fbits = 16'h0FC0;
    endcase
  end

  wire       fish   = finrow && fcell[4] && (fx[6:4] == fcell[2:0]) && fbits[fx[3:0]];
  wire [5:0] fish_c = fcell[3] ? 6'b11_10_00 : 6'b11_01_01;   // gold / coral

  // ---- Palettes ----
  reg [5:0] sky_c, near_c;
  always @(*) begin
    case (sky_idx)                      // night sky -> horizon glow
      3'd0:    sky_c = 6'b00_00_00;
      3'd1:    sky_c = 6'b00_00_01;
      3'd2:    sky_c = 6'b00_00_10;
      3'd3:    sky_c = 6'b01_00_10;
      default: sky_c = 6'b10_01_10;
    endcase
    case (pos1[3:2])                    // drop: faint tail -> white head
      2'd0: near_c = 6'b00_00_10;
      2'd1: near_c = 6'b01_01_10;
      2'd2: near_c = 6'b01_10_11;
      2'd3: near_c = 6'b11_11_11;
    endcase
  end

  // ---- Layering ----
  reg [5:0] rgb;
  always @(*) begin
    if (flash) begin                                   // lightning
      if (drop1 | let_sky | let_ref | ship_sky | ship_ref | fish)
                         rgb = 6'b00_00_01;
      else if (water)    rgb = 6'b01_01_10;
      else               rgb = 6'b10_10_11;
    end
    else if (drop1)    rgb = near_c;
    else if (ship_sky) rgb = ship_c;
    else if (let_sky)  rgb = rim ? 6'b01_11_11 : 6'b00_01_10;
    else if (water) begin
      if (fish)          rgb = fish_c;
      else if (ship_ref) rgb = shipr_c;
      else if (horizon)  rgb = 6'b01_01_10;
      else if (let_ref)  rgb = rim ? 6'b00_10_10 : 6'b00_00_10;
      else               rgb = 6'b00_00_01;
    end
    else               rgb = sky_c;
  end

  always @(posedge clk) begin
    rgb_out <= act1 ? rgb : 6'b00_00_00;
    hs2     <= hs1;
    vs2     <= vs1;
  end

endmodule