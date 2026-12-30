`timescale 1ns/1ps
`include "hw3_paths.svh"
// Deliberately exceed UART throughput and exhaust the 512-record software queue.
// PASS here means the overload was DETECTED and the stop request asserted.
module tb_hw3_faults;
  reg clk=0,rst_n=0;
  reg [17:0] sensors=0;
  wire tx,stop_request,isolate,reverse_window,overflow;
  wire [15:0] irqs;
  wire [17:0] pending;
  wire [31:0] pc,mcause;
  integer i,ack_count=0,errors=0,status_file,budget;
  reg prev_ack=0;
  always #5 clk=~clk;
  ev_interrupt_system dut(
    .clk_i(clk),.rst_ni(rst_n),.sensor_i(sensors),.uart_tx_o(tx),
    .emergency_stop_o(stop_request),.battery_isolate_o(isolate),
    .window_reverse_o(reverse_window),.physical_irq_o(irqs),
    .pending_o(pending),.overflow_o(overflow),.pc_o(pc),.mcause_o(mcause)
  );
  function automatic [31:0] mem(input integer n);
    mem=dut.soc.u_dmem.u_bram.memory_q[n];
  endfunction
  always @(posedge clk) begin
    if(dut.gpio_out[17] && !prev_ack) ack_count=ack_count+1;
    prev_ack=dut.gpio_out[17];
  end
  initial begin
    repeat(200) @(negedge clk);rst_n=1;
    while(mem(0)!=1) @(negedge clk);
    repeat(100) @(negedge clk);
    if(stop_request) errors=errors+1;
    for(i=0;i<600;i=i+1) begin
      @(negedge clk);sensors=18'h20000;
      @(negedge clk);sensors=0;
      repeat(499) @(negedge clk);
    end
    budget=0;
    while(ack_count<600 && budget<500000) begin
      @(negedge clk);budget=budget+1;
    end
    repeat(1000) @(negedge clk);
    if(ack_count!=600 || mem(1)!=1 || !stop_request || overflow || pending!=0 || isolate || reverse_window)
      errors=errors+1;
    if(mem(3)-mem(4)>512) errors=errors+1;
    status_file=$fopen(`HW3_STATUS,"w");
    if(errors==0) begin
      $display("PASS: HW3_QUEUE_OVERLOAD_DETECTED events=600 ack=600 error=1 stop=1");
      $fdisplay(status_file,"PASS\nevents=600 ack=600 expected_firmware_error=1 stop=1");
    end else begin
      $display("FAIL: HW3_QUEUE_OVERLOAD errors=%0d ack=%0d firmware_error=%0d stop=%b pending=%h",errors,ack_count,mem(1),stop_request,pending);
      $fdisplay(status_file,"FAIL errors=%0d",errors);
    end
    $fclose(status_file);$finish;
  end
  initial begin
    #20000000;
    status_file=$fopen(`HW3_STATUS,"w");
    $fdisplay(status_file,"FAIL overload watchdog");$fclose(status_file);$finish;
  end
endmodule
