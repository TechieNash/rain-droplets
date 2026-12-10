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

  // ---- Frame counter (main clock, ticks once at the start of each frame) ----
  reg [8:0] counter;
  always @(posedge clk) begin
    if (~rst_n)                        counter <= 0;
    else if (pix_x == 0 && pix_y == 0) counter <= counter + 1'b1;
  end

  // Fall distance per speed: constant during a frame, so precompute
  reg [8:0] f2, f3, f4, f6;
  always @(posedge clk) begin
    f2 <= {counter[7:0], 1'b0};                          // 2 px/frame
    f3 <= {counter[7:0], 1'b0} + counter;                // 3 px/frame
    f4 <= {counter[6:0], 2'b00};                         // 4 px/frame
    f6 <= {counter[6:0], 2'b00} + {counter[7:0], 1'b0};  // 6 px/frame
  end

  // ---- Stage 1: one add/subtract each, then register ----
  reg [9:0] sx, lx, ly, ld;
  reg [8:0] y2, y3, y4, y6;
  always @(posedge clk) begin
    sx   <= ui_in[0] ? pix_x + {2'b00, pix_y[9:2]} : pix_x;  // wind slant
    lx   <= pix_x - 10'd192;                                  // letter box x
    ly   <= pix_y - 10'd112;                                  // letter box y
    ld   <= pix_x - pix_y - 10'd56;                           // N diagonal (lx - ly + 24)
    y2   <= pix_y[8:0] - f2;
    y3   <= pix_y[8:0] - f3;
    y4   <= pix_y[8:0] - f4;
    y6   <= pix_y[8:0] - f6;
    act1 <= video_active;
    hs1  <= hsync;
    vs1  <= vsync;
  end

  // ---- Stage 2: rain, letter, colour ----
  // Near layer: 8-px columns, 16-px drops, 4 or 6 px/frame
  wire [6:0] c1    = sx[9:3];
  wire [7:0] h1    = {c1, c1[6]} ^ {c1[3:0], c1[6:3]} ^ 8'hA7;
  wire [8:0] pos1  = (h1[3] ? y6 : y4) + {h1, h1[0]};
  wire       drop1 = (sx[2:0] == h1[6:4]) && (pos1 < 9'd16);

  // Far layer: 4-px columns, 8-px drops, 2 or 3 px/frame
  wire [7:0] c2    = sx[9:2];
  wire [7:0] h2    = {c2[4:0], c2[7:5]} ^ {c2[0], c2[7:1]} ^ 8'h59;
  wire [8:0] pos2  = (h2[0] ? y3 : y2) + {h2[3], h2};
  wire       drop2 = (sx[1:0] == h2[2:1]) && (pos2 < 9'd8) && h2[7] && h2[5];
  wire _unused_h   = &{h2[6], h2[4]};

  // Letter "N": 256x256, centred
  wire in_box = (lx[9:8] == 2'b00) && (ly[9:8] == 2'b00);
  wire letter = in_box && ((lx < 10'd48) || (lx >= 10'd208) || (ld < 10'd48));

  // Colour
  reg [5:0] rgb;
  always @(*) begin
    if (ui_in[1])    rgb = (drop1 | drop2 | letter) ? 6'b00_00_01 : 6'b10_10_11; // lightning
    else if (drop1)  rgb = pos1[3] ? 6'b10_11_11 : 6'b01_01_10;  // near drop
    else if (letter) rgb = 6'b00_01_10;                          // the N
    else if (drop2)  rgb = 6'b00_01_01;                          // far drop
    else             rgb = 6'b00_00_01;                          // night sky
  end

  always @(posedge clk) begin
    rgb_out <= act1 ? rgb : 6'b00_00_00;
    hs2     <= hs1;
    vs2     <= vs1;
  end

endmodule