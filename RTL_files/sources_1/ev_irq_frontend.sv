`timescale 1ns/1ps
// External expansion circuit. None of the uBee MCU source files are edited.
// Inputs are event edges, not repeatedly reported alarm levels.
// With a common clock even a one-clock pulse is captured; asynchronous pulses
// must be stretched to >= 3 clk periods before entering the synchronizers.
module ev_irq_frontend #(
  parameter integer COUNT_BITS = 8
)(
  input logic clk_i, rst_ni,
  input logic [17:0] sensor_i,
  input logic [17:0] acknowledge_i,
  output logic [15:0] irq_o,
  output logic [17:0] pending_o,
  output logic overflow_o
);
  (* ASYNC_REG = "TRUE" *) logic [17:0] meta_q, sync_q;
  logic [17:0] previous_q, ack_previous_q;
  logic [COUNT_BITS-1:0] count_q [0:17];
  wire [17:0] event_edge = sync_q & ~previous_q;
  wire [17:0] ack_edge = acknowledge_i & ~ack_previous_q;
  always_comb begin
    for (integer i=0;i<18;i=i+1) pending_o[i] = (count_q[i] != 0);
    irq_o[14:0] = pending_o[14:0];
    irq_o[15] = |pending_o[17:15];
  end
  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      meta_q <= 0; sync_q <= 0; previous_q <= 0; ack_previous_q <= 0;
      overflow_o <= 0;
      for (integer i=0;i<18;i=i+1) count_q[i] <= 0;
    end else begin
      meta_q <= sensor_i; sync_q <= meta_q; previous_q <= sync_q;
      ack_previous_q <= acknowledge_i;
      for (integer i=0;i<18;i=i+1) begin
        case ({event_edge[i],ack_edge[i] && (count_q[i] != 0)})
          2'b10: begin
            if (&count_q[i]) overflow_o <= 1;
            else count_q[i] <= count_q[i] + 1'b1;
          end
          2'b01: count_q[i] <= count_q[i] - 1'b1;
          default: ; // simultaneous new event and valid ack: keep the count
        endcase
      end
    end
  end
endmodule
