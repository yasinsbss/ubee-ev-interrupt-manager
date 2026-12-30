`timescale 1ns/1ps
`include "hw3_paths.svh"
module ev_interrupt_system (
  input logic clk_i, rst_ni,
  input logic [17:0] sensor_i,
  output wire uart_tx_o,
  output wire emergency_stop_o, battery_isolate_o, window_reverse_o,
  output wire [15:0] physical_irq_o,
  output wire [17:0] pending_o,
  output wire overflow_o,
  output wire [31:0] pc_o, mcause_o
);
  wire [31:0] gpio_out, gpio_oe;
  wire [31:0] gpio_in = {overflow_o,13'b0,pending_o};
  ev_irq_frontend frontend (
    .clk_i(clk_i),.rst_ni(rst_ni),.sensor_i(sensor_i),
    .acknowledge_i(gpio_out[17:0] & gpio_oe[17:0]),
    .irq_o(physical_irq_o),.pending_o(pending_o),.overflow_o(overflow_o)
  );
  assign emergency_stop_o = gpio_out[24] | overflow_o;
  assign battery_isolate_o = gpio_out[25];
  assign window_reverse_o = gpio_out[26];
  uBee_soc #(
    .IMEM_INIT_FILE(`HW3_IMEM),.DMEM_INIT_FILE(`HW3_DMEM),
    .PLIC_SOURCES(16),.IRQ_MODE_RESET(32'hffffffff),
    .SHADOW_BANK_ENABLE(0),.AXI_ENABLE(0),.TRACE_ENABLE(0),
    .MONITOR_ENABLE(0),.DEBUG_ENABLE(1)
  ) soc (
    .clk_i(clk_i),.rst_ni(rst_ni),.ext_irq_i(physical_irq_o),
    .gpio_in_i(gpio_in),.gpio_out_o(gpio_out),.gpio_oe_o(gpio_oe),
    .uart_rx_i(1'b1),.uart_tx_o(uart_tx_o),
    .m_axi_awready_i(1'b0),.m_axi_wready_i(1'b0),
    .m_axi_bvalid_i(1'b0),.m_axi_bresp_i(2'b0),
    .m_axi_arready_i(1'b0),.m_axi_rvalid_i(1'b0),
    .m_axi_rdata_i(32'b0),.m_axi_rresp_i(2'b0),
    .dbg_fetch_pc_o(pc_o),.dbg_csr_mcause_o(mcause_o)
  );
endmodule
