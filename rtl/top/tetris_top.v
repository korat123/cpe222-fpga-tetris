// tetris_top.v — owner: Pholawath
// STATUS: P2 input gate implemented; full Tetris datapath remains to be integrated.
// Port contract: docs/INTERFACES.md — change ports only together with that file.
//   input           CLK100MHZ    board clock
//   input           CPU_RESETN   board reset, active-low
//   input           BTNC         
//   input           BTNU         
//   input           BTNL         
//   input           BTNR         
//   input           BTND         
//   input  [15:0]   SW           SW0 reset, SW1 power-up select, SW2 demo timer, SW15 pause
//   input           UART_TXD_IN  UART from the USB-UART bridge (laptop -> FPGA), idle 1
//   output [15:0]   LED          
//   output          CA           
//   output          CB           
//   output          CC           
//   output          CD           
//   output          CE           
//   output          CF           
//   output          CG           
//   output          DP           
//   output [7:0]    AN           
//   output [3:0]    VGA_R        
//   output [3:0]    VGA_G        
//   output [3:0]    VGA_B        
//   output          VGA_HS       
//   output          VGA_VS       
`default_nettype none
`include "tetris_defs.vh"

module tetris_top (
  input  wire          CLK100MHZ,
  input  wire          CPU_RESETN,
  input  wire          BTNC,
  input  wire          BTNU,
  input  wire          BTNL,
  input  wire          BTNR,
  input  wire          BTND,
  input  wire [15:0]   SW,
  input  wire          UART_TXD_IN,
  output wire [15:0]   LED,
  output wire          CA,
  output wire          CB,
  output wire          CC,
  output wire          CD,
  output wire          CE,
  output wire          CF,
  output wire          CG,
  output wire          DP,
  output wire [7:0]    AN,
  output wire [3:0]    VGA_R,
  output wire [3:0]    VGA_G,
  output wire [3:0]    VGA_B,
  output wire          VGA_HS,
  output wire          VGA_VS
);

  // P2 bring-up parameters: 100 MHz / 115200 baud and a 250 ms host-link timeout.
  localparam UART_CLKS_PER_BIT = 868;
  localparam HOST_TIMEOUT_CLKS = 25_000_000;

  // SW0 and the active-low board reset create the synchronous, active-high internal reset.
  wire rst = !CPU_RESETN || SW[0];
  wire [7:0] rx_data;
  wire rx_valid;
  wire rx_error;
  wire [5:0] host_keys;
  wire link_ok;

  uart_rx #(.CLKS_PER_BIT(UART_CLKS_PER_BIT)) u_uart_rx (
    .clk(CLK100MHZ), .rst(rst), .rx(UART_TXD_IN),
    .rx_data(rx_data), .rx_valid(rx_valid), .rx_error(rx_error)
  );

  host_input #(.TIMEOUT_CLKS(HOST_TIMEOUT_CLKS)) u_host_input (
    .clk(CLK100MHZ), .rst(rst), .rx_data(rx_data), .rx_valid(rx_valid),
    .host_keys(host_keys), .link_ok(link_ok)
  );

  // Reuse button_control so board inputs are synchronized and debounced before event detection.
  wire move_left;
  wire move_right;
  wire rotate;
  wire soft_drop;
  wire use_bomb;
  wire use_freeze;
  wire pause_level;
  wire select_level;
  wire demo_level;
  button_control u_button_control (
    .clk(CLK100MHZ), .rst(rst),
    .btn_raw({BTNC, BTND, BTNU, BTNR, BTNL}),
    .sw_select(SW[1]), .sw_pause(SW[15]), .sw_demo(SW[2]),
    .host_keys(host_keys), .link_ok(link_ok),
    .move_left(move_left), .move_right(move_right), .rotate(rotate),
    .soft_drop(soft_drop), .use_bomb(use_bomb), .use_freeze(use_freeze),
    .pause_level(pause_level), .select_level(select_level), .demo_level(demo_level)
  );

  // Count each debounced press once. Soft drop is a level, so count only its rising edge.
  reg soft_drop_d;
  reg [8:0] board_press_count_q;
  wire button_press = move_left | move_right | rotate | use_bomb | use_freeze |
                      (soft_drop & ~soft_drop_d);
  always @(posedge CLK100MHZ) begin
    if (rst) begin
      soft_drop_d <= 1'b0;
      board_press_count_q <= 9'd0;
    end else begin
      soft_drop_d <= soft_drop;
      if (button_press) board_press_count_q <= board_press_count_q + 1'b1;
    end
  end

  // LED[5:0] follows the host key order in docs/input-controller.md section 4.
  assign LED[5:0] = link_ok ? host_keys : 6'd0;
  assign LED[14:6] = board_press_count_q;
  assign LED[15] = link_ok;

  // The six rightmost seven-segment digits show the fixed P2 value 123456.
  wire [7:0] an;
  wire [6:0] seg;
  seven_segment u_seven_segment (
    .clk(CLK100MHZ), .rst(rst), .score_bcd(24'h123456), .an(an), .seg(seg)
  );
  assign {CG, CF, CE, CD, CC, CB, CA} = seg;
  //DP isn't used
  assign DP = 1'b1;
  assign AN = an;

  // VGA remains at safe inactive levels while this P2 gate exercises input only.
  assign VGA_R = 4'd0;
  assign VGA_G = 4'd0;
  assign VGA_B = 4'd0;
  assign VGA_HS = 1'b1;
  assign VGA_VS = 1'b1;

endmodule

`default_nettype wire
