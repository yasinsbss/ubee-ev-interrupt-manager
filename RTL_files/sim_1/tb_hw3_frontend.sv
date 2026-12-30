`timescale 1ns/1ps
`include "hw3_paths.svh"
module tb_hw3_frontend;
  reg clk=0,rst_n=0;
  reg [17:0] sensors=0,ack=0;
  wire [15:0] irq;
  wire [17:0] pending;
  wire overflow;
  integer errors=0,v,i,status_file;
  always #5 clk=~clk;
  // Reduced width exercises the same saturation logic at its boundary quickly.
  ev_irq_frontend #(.COUNT_BITS(3)) dut(
    .clk_i(clk),.rst_ni(rst_n),.sensor_i(sensors),.acknowledge_i(ack),
    .irq_o(irq),.pending_o(pending),.overflow_o(overflow)
  );
  task automatic pulse(input [17:0] mask);
    begin
      @(negedge clk); sensors=mask;
      @(negedge clk); sensors=0;
      repeat(4) @(negedge clk);
    end
  endtask
  task automatic clear_one(input [17:0] mask);
    begin
      @(negedge clk); ack=mask;
      @(negedge clk); ack=0;
      repeat(2) @(negedge clk);
    end
  endtask
  initial begin
    repeat(4) @(negedge clk); rst_n=1;
    for(v=0;v<262144;v=v+1) begin
      pulse(18'(v));
      if(pending!==18'(v) || irq!=={(|v[17:15]),v[14:0]} || overflow) begin
        errors=errors+1;
        if(errors<4) $display("FAIL: mapping vector=%h pending=%h irq=%h",v,pending,irq);
      end
      clear_one(18'h3ffff);
      if(pending!=0) errors=errors+1;
    end
    // A level held high is a single edge.
    sensors=18'h20000;
    repeat(50) @(negedge clk); sensors=0;
    repeat(4) @(negedge clk);
    clear_one(18'h20000);
    if(pending!=0) errors=errors+1;
    // Coincident valid ack and new edge must retain exactly one event.
    pulse(18'h20000);
    @(negedge clk); sensors=18'h20000;
    repeat(2) @(negedge clk); ack=18'h20000;
    @(negedge clk); sensors=0; ack=0;
    repeat(4) @(negedge clk);
    if(dut.count_q[17]!=1) errors=errors+1;
    clear_one(18'h20000);
    if(pending!=0) errors=errors+1;
    // Seven events retained; eighth event raises sticky overflow without wrap.
    for(i=0;i<8;i=i+1) pulse(18'h20000);
    if(!overflow || dut.count_q[17]!=7) errors=errors+1;
    for(i=0;i<7;i=i+1) clear_one(18'h20000);
    if(pending!=0 || !overflow) errors=errors+1;
    clear_one(18'h20000); // empty ack must not underflow
    if(pending!=0) errors=errors+1;
    status_file=$fopen(`HW3_STATUS,"w");
    if(errors==0) begin
      $display("PASS: HW3_FRONTEND_EXHAUSTIVE vectors=262144; hold, ack-race, saturation, sticky-overflow, empty-ack");
      $fdisplay(status_file,"PASS\nvectors=262144 boundary_tests=5");
    end else begin
      $display("FAIL: HW3_FRONTEND errors=%0d",errors);
      $fdisplay(status_file,"FAIL errors=%0d",errors);
    end
    $fclose(status_file); $finish;
  end
endmodule
