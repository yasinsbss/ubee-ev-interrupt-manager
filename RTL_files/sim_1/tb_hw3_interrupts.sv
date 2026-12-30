`timescale 1ns/1ps
`include "hw3_paths.svh"
module tb_hw3_interrupts;
  localparam integer BIT_NS=104170;
  localparam integer SMOKE=`HW3_SMOKE;
  logic clk=0, rst_n=0;
  logic [17:0] sensors=0;
  wire tx, stop_request, isolate, reverse_window, overflow;
  wire [15:0] irqs;
  wire [17:0] pending;
  wire [31:0] pc, mcause;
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
  // event_log follows 8 mailbox words and 16 priority words: word index 24.
  function automatic [31:0] code(input integer n);
    code=mem(24+2*n);
  endfunction
  integer errors=0, expected_count=0, verified=0, batches=0;
  integer expected[0:511];
  byte unsigned serial_data[$];
  reg [7:0] serial_byte;
  integer bit_index, framing_errors=0;
  initial begin
    wait(rst_n);
    forever begin
      @(negedge tx);
      #(BIT_NS/2);
      if(tx===1'b0) begin
        for(bit_index=0;bit_index<8;bit_index=bit_index+1) begin
          #(BIT_NS); serial_byte[bit_index]=tx;
        end
        #(BIT_NS);
        if(tx!==1'b1) framing_errors=framing_errors+1;
        serial_data.push_back(serial_byte);
      end
    end
  end
  // Independent stimulus/ack accounting. Counts raw sensor event edges rather
  // than borrowing the DUT pending bits or firmware counters as an oracle.
  reg [17:0] prev_sensors=0, prev_ack=0;
  integer generated[0:17], consumed[0:17];
  time arrival[0:17][0:511];
  integer ack_ids[0:511], ack_latencies[0:511];
  integer ack_count=0, monitor_i;
  wire [17:0] ack=dut.gpio_out[17:0] & dut.gpio_oe[17:0];
  always @(posedge clk) begin
    if(rst_n) begin
      for(monitor_i=0;monitor_i<18;monitor_i=monitor_i+1) begin
        if(sensors[monitor_i] && !prev_sensors[monitor_i]) begin
          arrival[monitor_i][generated[monitor_i]]=$time;
          generated[monitor_i]=generated[monitor_i]+1;
        end
        if(ack[monitor_i] && !prev_ack[monitor_i]) begin
          if(consumed[monitor_i]>=generated[monitor_i]) begin
            $display("FAIL: duplicate acknowledgement id=%0d",monitor_i+1);
            errors=errors+1;
          end else begin
            ack_ids[ack_count]=monitor_i+1;
            ack_latencies[ack_count]=integer'(($time-arrival[monitor_i][consumed[monitor_i]])/10);
            ack_count=ack_count+1;
          end
          consumed[monitor_i]=consumed[monitor_i]+1;
        end
      end
    end
    prev_sensors=sensors; prev_ack=ack;
  end
  task automatic expect_id(input integer id);
    begin expected[expected_count]=id; expected_count=expected_count+1; end
  endtask
  task automatic expect_mask(input [17:0] mask);
    for(integer j=0;j<18;j=j+1) if(mask[j]) expect_id(j+1);
  endtask
  task automatic pulse(input [17:0] mask,input integer width);
    begin
      @(negedge clk); sensors=mask;
      repeat(width) @(negedge clk);
      sensors=0;
      repeat(8) @(negedge clk);
    end
  endtask
  task automatic check_serviced;
    integer budget;
    begin
      budget=0;
      while((mem(3)<expected_count || ack_count<expected_count) && budget<500000) begin
        @(negedge clk); budget=budget+1;
      end
      repeat(500) @(negedge clk);
      if(mem(3)!=expected_count || ack_count!=expected_count || mem(1)!=0) begin
        $display("FAIL: service counts expected=%0d logged=%0d ack=%0d error=%08x pc=%08x cause=%08x",expected_count,mem(3),ack_count,mem(1),pc,mcause);
        errors=errors+1;
      end
      for(integer j=verified;j<expected_count;j=j+1) begin
        if(code(j)!=expected[j] || ack_ids[j]!=expected[j]) begin
          $display("FAIL: order seq=%0d expected=%0d log=%0d ack=%0d",j,expected[j],code(j),ack_ids[j]);
          errors=errors+1;
        end
      end
      verified=expected_count;
      batches=batches+1;
      $display("CHECK: batch=%0d total_events=%0d",batches,expected_count);
    end
  endtask
  integer i,j,base,latency_index,critical_latency=0;
  integer status_file,csv,serial_file;
  reg [31:0] random_state=32'h32600bee;
  reg [17:0] random_mask;
  initial begin
    for(i=0;i<18;i=i+1) begin generated[i]=0; consumed[i]=0; end
    for(i=0;i<512;i=i+1) begin ack_ids[i]=0; ack_latencies[i]=0; end
    $display("HW3: 18 logical sources / 16 physical IRQs; 100MHz, 9600 baud, native UART");
    $fflush();
    repeat(200) @(negedge clk);
    rst_n=1;
    while(mem(0)!=1) @(negedge clk);
    repeat(100) @(negedge clk);
    if(dut.soc.g_plic.u_plic.NUM_SOURCES!=16) $fatal(1,"PLIC source limit violated");
    if(SMOKE) begin
      expect_id(2); expect_id(11); expect_id(18);
      pulse(18'h20402,4);
      check_serviced;
    end else begin
      // Every source must work alone, including logical IDs17 and18.
      for(i=1;i<=18;i=i+1) begin
        expect_id(i); pulse(18'b1<<(i-1),1); check_serviced;
      end
      // All18 at the same instant: descending priority, ties lower logical ID.
      expect_mask(18'h3ffff); pulse(18'h3ffff,4); check_serviced;
      // Three independent logical events on a single physical IRQ.
      expect_mask(18'h38000); pulse(18'h38000,4); check_serviced;
      // Equal-priority life-critical collision: IDs1,2,3 have priority7.
      expect_mask(18'h00007); pulse(18'h00007,4); check_serviced;
      // A held alarm is one event, not an interrupt storm.
      expect_id(18); pulse(18'h20000,2000); check_serviced;
      // Repeated edges while the same shared IRQ is already pending/in-service.
      for(i=0;i<12;i=i+1) begin expect_id(18); pulse(18'h20000,1); end
      check_serviced;
      // Late critical event must pass the remaining low-priority sources.
      base=expected_count;
      expect_id(16); expect_id(1); expect_id(17); expect_id(18);
      pulse(18'h38000,4);
      while(mem(3)<base+1) @(negedge clk);
      latency_index=base+1;
      pulse(18'h00001,1);
      check_serviced;
      critical_latency=ack_latencies[latency_index];
      if(critical_latency<=0 || critical_latency>=10000) begin
        $display("FAIL: late-critical latency=%0d cycles",critical_latency); errors=errors+1;
      end
      // Deterministic random simultaneous mixtures, independent expected order.
      for(j=0;j<12;j=j+1) begin
        random_state=random_state*32'd1664525+32'd1013904223;
        random_mask=random_state[25:8] | 18'h1;
        expect_mask(random_mask); pulse(random_mask,3); check_serviced;
      end
      // Finite low-priority burst: UART falls behind, ISR must still drain it.
      for(i=0;i<32;i=i+1) begin expect_id(18); pulse(18'h20000,1); end
      check_serviced;
    end
    if(!stop_request || !isolate || !reverse_window || overflow || pending!=0) begin
      $display("FAIL: actions/pending stop=%b isolate=%b window=%b overflow=%b pending=%h",stop_request,isolate,reverse_window,overflow,pending);
      errors=errors+1;
    end
    wait(serial_data.size()>=expected_count);
    #(BIT_NS*15);
    if(serial_data.size()!=expected_count || framing_errors!=0) begin
      $display("FAIL: UART count expected=%0d got=%0d framing=%0d",expected_count,serial_data.size(),framing_errors);
      errors=errors+1;
    end
    for(i=0;i<expected_count;i=i+1) begin
      if(serial_data[i]!=(expected[i]+64)) begin
        $display("FAIL: UART sequence=%0d expected=%c actual=%c",i,expected[i]+64,serial_data[i]); errors=errors+1;
      end
    end
    for(i=0;i<18;i=i+1) if(generated[i]!=consumed[i]) begin
      $display("FAIL: lost event id=%0d generated=%0d consumed=%0d",i+1,generated[i],consumed[i]); errors=errors+1;
    end
    csv=$fopen(`HW3_CSV,"w");
    $fdisplay(csv,"sequence,logical_id,uart_code,service_mcycle,ack_latency_cycles");
    for(i=0;i<expected_count;i=i+1)
      $fdisplay(csv,"%0d,%0d,%c,%0d,%0d",i,code(i),code(i)+64,mem(25+2*i),ack_latencies[i]);
    $fclose(csv);
    serial_file=$fopen(`HW3_UART,"w");
    for(i=0;i<serial_data.size();i=i+1) $fwrite(serial_file,"%c",serial_data[i]);
    $fwrite(serial_file,"\n"); $fclose(serial_file);
    status_file=$fopen(`HW3_STATUS,"w");
    if(errors==0) begin
      if(SMOKE) $display("PASS: HW3_INTERRUPTS_SMOKE");
      else $display("PASS: HW3_INTERRUPTS_FULL");
      $fdisplay(status_file,"PASS");
    end else begin
      $display("FAIL: HW3_INTERRUPTS errors=%0d",errors);
      $fdisplay(status_file,"FAIL errors=%0d",errors);
    end
    $fdisplay(status_file,"events=%0d batches=%0d uart_bytes=%0d max_isr_body_cycles=%0d late_critical_ack_cycles=%0d",expected_count,batches,serial_data.size(),mem(6),critical_latency);
    $fclose(status_file);
    $display("Events=%0d, batches=%0d, UART bytes=%0d, max ISR body=%0d cycles, late critical ack=%0d cycles",expected_count,batches,serial_data.size(),mem(6),critical_latency);
    $finish;
  end
  initial begin
    if(SMOKE) #10000000; else #1000000000;
    $display("FAIL: WATCHDOG ready=%0d error=%0d head=%0d tail=%0d ack=%0d serial=%0d pc=%h cause=%h pending=%h irqs=%h",mem(0),mem(1),mem(3),mem(4),ack_count,serial_data.size(),pc,mcause,pending,irqs);
    status_file=$fopen(`HW3_STATUS,"w");
    $fdisplay(status_file,"FAIL watchdog pc=%h cause=%h",pc,mcause);
    $fclose(status_file); $finish;
  end
endmodule
