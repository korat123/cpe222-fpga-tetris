// vga_sync.v — VGA 640x480@60 timing generator (25.175 MHz pixel clock nominal)
// h: 640 vis + 16 fp + 96 sync + 48 bp = 800
// v: 480 vis + 10 fp +  2 sync + 33 bp = 525
module vga_sync (
  input  wire       clk,
  input  wire       rst,         // synchronous, active-high
  input  wire       tick_pixel,  // 1-clk enable from timers
  output wire       hsync,       // active-low
  output wire       vsync,       // active-low
  output wire       video_on,
  output wire [9:0] pixel_x,
  output wire [9:0] pixel_y
);
  localparam H_VIS = 640, H_FP = 16, H_SYNC = 96, H_BP = 48;
  localparam V_VIS = 480, V_FP = 10, V_SYNC = 2,  V_BP = 33;
  localparam H_TOTAL = H_VIS + H_FP + H_SYNC + H_BP;  // 800
  localparam V_TOTAL = V_VIS + V_FP + V_SYNC + V_BP;  // 525
  localparam H_SS = H_VIS + H_FP;                     // 656
  localparam H_SE = H_SS + H_SYNC;                    // 752 (exclusive)
  localparam V_SS = V_VIS + V_FP;                     // 490
  localparam V_SE = V_SS + V_SYNC;                    // 492 (exclusive)

  reg [9:0] h_count, v_count;

  always @(posedge clk) begin
    if (rst) begin
      h_count <= 10'd0;
      v_count <= 10'd0;
    end else if (tick_pixel) begin
      if (h_count == H_TOTAL - 1) begin
        h_count <= 10'd0;
        v_count <= (v_count == V_TOTAL - 1) ? 10'd0 : v_count + 10'd1;
      end else begin
        h_count <= h_count + 10'd1;
      end
    end
  end

  assign hsync    = ~((h_count >= H_SS) && (h_count < H_SE));
  assign vsync    = ~((v_count >= V_SS) && (v_count < V_SE));
  assign video_on = (h_count < H_VIS) && (v_count < V_VIS);
  assign pixel_x  = h_count;
  assign pixel_y  = v_count;
endmodule
