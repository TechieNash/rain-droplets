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
  wire [1:0] R, G, B;
  wire [9:0] pix_x, pix_y;

  assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
  assign uio_out = 0;
  assign uio_oe  = 0;
  wire _unused_ok = &{ena, ui_in[7:2], uio_in};

  hvsync_generator hvsync_gen(
    .clk(clk), .reset(~rst_n),
    .hsync(hsync), .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x), .vpos(pix_y)
  );

  // ---- Frame counter ----
  reg [8:0] counter;
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) counter <= 0;
    else        counter <= counter + 1;
  end

  // ---- Wind (ui_in[0]): slant the columns ----
  wire [9:0] sx = ui_in[0] ? pix_x + {2'b00, pix_y[9:2]} : pix_x;

  // Falling distance at 2 px and 4 px per frame
  wire [8:0] spd2 = {counter[7:0], 1'b0};
  wire [8:0] spd4 = {counter[6:0], 2'b00};

  // ---- Near layer: 8-px columns, 16-px drops, 4 or 6 px/frame ----
  wire [6:0] c1    = sx[9:3];                                   // column index
  wire [7:0] h1    = {c1, c1[6]} ^ {c1[3:0], c1[6:3]} ^ 8'hA7;  // column hash
  wire [8:0] fall1 = h1[3] ? spd4 + spd2 : spd4;
  wire [8:0] pos1  = pix_y[8:0] - fall1 + {h1, h1[0]};          // position along drop
  wire       drop1 = (sx[2:0] == h1[6:4]) && (pos1 < 9'd16);

  // ---- Far layer: 4-px columns, 8-px drops, 2 or 3 px/frame ----
  wire [7:0] c2    = sx[9:2];
  wire [7:0] h2    = {c2[4:0], c2[7:5]} ^ {c2[0], c2[7:1]} ^ 8'h59;
  wire [8:0] fall2 = spd2 + (h2[0] ? counter : 9'd0);
  wire [8:0] pos2  = pix_y[8:0] - fall2 + {h2[3], h2};
  wire       drop2 = (sx[1:0] == h2[2:1]) && (pos2 < 9'd8) && h2[7] && h2[5];
  wire _unused_h = &{h2[6], h2[4]};

  // ---- Letter "N": 256x256, centred on screen ----
  wire [9:0] lx = pix_x - 10'd192;          // position inside the letter box
  wire [9:0] ly = pix_y - 10'd112;
  wire       in_box = (lx[9:8] == 2'b00) && (ly[9:8] == 2'b00); // 0..255 on both axes

  wire       bar_l  = (lx < 10'd48);                  // left stroke
  wire       bar_r  = (lx >= 10'd208);                // right stroke
  wire [9:0] d      = lx - ly + 10'd24;               // distance from the diagonal
  wire       diag   = (d < 10'd48);                   // |lx - ly| < 24

  wire       letter = in_box && (bar_l || bar_r || diag);


  // ---- Colour ----
  reg [5:0] rgb;
  always @(*) begin
    if (ui_in[1])                      // lightning: dark drops and silhouette
      rgb = (drop1 | drop2 | letter) ? 6'b00_00_01 : 6'b10_10_11;
    else if (drop1)  rgb = pos1[3] ? 6'b10_11_11 : 6'b01_01_10;   // near drop
    else if (letter) rgb = 6'b00_01_10;                           // the N
    else if (drop2)  rgb = 6'b00_01_01;                           // far drop
    else             rgb = 6'b00_00_01;                           // night sky
  end

  assign {R, G, B} = video_active ? rgb : 6'b00_00_00;

endmodule