`default_nettype none
`include "tetris_defs.vh"

module powerup_controller (
  input  wire          clk,
  input  wire          rst,
  input  wire          tick_second,
  input  wire          playing,
  input  wire          pause,
  input  wire          clear_done,
  input  wire [2:0]    lines_cleared,
  input  wire          use_bomb,
  input  wire          use_freeze,
  input  wire          bomb_done,
  output wire [3:0]    charges,
  output wire          bomb_req,
  output wire          freeze_active,
  output wire [2:0]    freeze_remaining,
  output wire          no_charge
);

  localparam [3:0] CHARGE_LIMIT = `MAX_CHARGES;
  localparam [3:0] LINE_THRESHOLD = `LINES_PER_CHARGE;
  localparam [2:0] FREEZE_SECONDS = `FREEZE_LEN_S;

  reg [3:0] charges_q, charges_next;
  reg [3:0] line_remainder_q, line_remainder_next;
  reg [2:0] freeze_remaining_q, freeze_remaining_next;
  reg bomb_req_q, bomb_req_next;
  reg no_charge_q, no_charge_next;
  reg [3:0] line_sum;

  assign charges = charges_q;
  assign bomb_req = bomb_req_q;
  assign freeze_remaining = freeze_remaining_q;
  assign freeze_active = (freeze_remaining_q != 3'd0);
  assign no_charge = no_charge_q;

  always @* begin
    charges_next = charges_q;
    line_remainder_next = line_remainder_q;
    freeze_remaining_next = freeze_remaining_q;
    bomb_req_next = bomb_req_q;
    no_charge_next = 1'b0;
    line_sum = line_remainder_q + {1'b0, lines_cleared};

    if (!playing) begin
      charges_next = 4'd0;
      line_remainder_next = 4'd0;
      freeze_remaining_next = 3'd0;
      bomb_req_next = 1'b0;
    end else begin
      // LOCK/CLEAR may finish after pause is asserted. Do not lose their events.
      if (bomb_done)
        bomb_req_next = 1'b0;
      if (clear_done) begin
        // With 0-4 lines per completion, at most one threshold is crossed.
        if (line_sum >= LINE_THRESHOLD) begin
          line_remainder_next = line_sum - LINE_THRESHOLD;
          if (charges_q < CHARGE_LIMIT)
            charges_next = charges_q + 4'd1;
        end else begin
          line_remainder_next = line_sum;
        end
      end

      if (!pause) begin
        if (tick_second && freeze_active)
          freeze_remaining_next = freeze_remaining_q - 3'd1;

        // Bomb wins when both eligible requests arrive. Busy requests are ignored.
        // An acknowledgement cannot also reissue the old pending bomb.
        if (use_bomb && !bomb_req_q) begin
          if (charges_next != 4'd0) begin
            charges_next = charges_next - 4'd1;
            bomb_req_next = 1'b1;
          end else begin
            no_charge_next = 1'b1;
          end
        end else if (use_freeze && !freeze_active) begin
          if (charges_next != 4'd0) begin
            charges_next = charges_next - 4'd1;
            freeze_remaining_next = FREEZE_SECONDS;
          end else begin
            no_charge_next = 1'b1;
          end
        end
      end
    end
  end

  always @(posedge clk) begin
    if (rst) begin
      charges_q <= 4'd0;
      line_remainder_q <= 4'd0;
      freeze_remaining_q <= 3'd0;
      bomb_req_q <= 1'b0;
      no_charge_q <= 1'b0;
    end else begin
      charges_q <= charges_next;
      line_remainder_q <= line_remainder_next;
      freeze_remaining_q <= freeze_remaining_next;
      bomb_req_q <= bomb_req_next;
      no_charge_q <= no_charge_next;
    end
  end

endmodule

`default_nettype wire
