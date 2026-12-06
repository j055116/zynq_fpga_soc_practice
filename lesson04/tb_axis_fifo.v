`timescale 1ns/1ps
module tb_axis_fifo;
 reg clk=0; always #5 clk=~clk;
 reg rst_n=0;
 reg [31:0] s_axis_tdata=0;
 reg s_axis_tvalid=0, s_axis_tlast=0, m_axis_tready=0;
 wire s_axis_tready, m_axis_tvalid, m_axis_tlast;
 wire [31:0] m_axis_tdata;
 axis_fifo dut (.*);
 integer sent=0, received=0, packets=0, cycles=0;
 integer full_stalls=0, full_replace=0, simultaneous=0;
 reg stalled=0;
 reg [31:0] held_data;
 reg held_last;
 initial begin
   $dumpfile("axis_fifo.vcd"); $dumpvars(0,tb_axis_fifo);
   repeat(3) @(negedge clk);
   rst_n=1;
   while (received < 12) begin
     s_axis_tvalid = sent < 12;
     s_axis_tdata = sent;
     s_axis_tlast = (sent%4 == 3);
     m_axis_tready = (cycles >= 7) && (cycles%7 != 5) && (cycles%7 != 6);
     @(negedge clk);
   end
   s_axis_tvalid=0; m_axis_tready=1;
   repeat(3) @(negedge clk);
   if (sent!=12 || received!=12 || packets!=3 || full_stalls==0 || full_replace==0 || simultaneous==0 || m_axis_tvalid!==0)
     $fatal(1,"Coverage or final count failure");
   $display("ALL TESTS PASSED: 12 beats, 3 packets, cycles=%0d",cycles);
   $display("full_stalls=%0d full_replace=%0d simultaneous=%0d",full_stalls,full_replace,simultaneous);
   $finish;
 end
 always @(posedge clk) if (rst_n) begin
   cycles=cycles+1;
   if (cycles>200) $fatal(1,"Timeout");
   if (dut.count !== (sent-received)) $fatal(1,"Occupancy mismatch");
   if (stalled && (m_axis_tvalid!==1 || m_axis_tdata!==held_data || m_axis_tlast!==held_last)) $fatal(1,"Output changed under stall");
   stalled=m_axis_tvalid && !m_axis_tready;
   held_data=m_axis_tdata; held_last=m_axis_tlast;
   if (dut.count==4 && !m_axis_tready && s_axis_tvalid && !s_axis_tready) full_stalls=full_stalls+1;
   if (s_axis_tvalid && s_axis_tready && m_axis_tvalid && m_axis_tready) begin
     simultaneous=simultaneous+1;
     if (dut.count==4) full_replace=full_replace+1;
   end
   if (s_axis_tvalid && s_axis_tready) sent=sent+1;
   if (m_axis_tvalid && m_axis_tready) begin
     if (received>=12 || received>=sent || m_axis_tdata!==received || m_axis_tlast!==(received%4==3)) $fatal(1,"Scoreboard mismatch at beat %0d",received);
     if (m_axis_tlast) packets=packets+1;
     received=received+1;
   end
 end
endmodule
