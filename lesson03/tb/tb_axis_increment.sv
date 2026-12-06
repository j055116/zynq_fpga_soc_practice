`timescale 1ns/1ps
module tb_axis_increment;
 reg clk=0, rst_n=0;
 always #5 clk=~clk;
 reg [31:0] s_axis_tdata=0;
 reg s_axis_tvalid=0, s_axis_tlast=0, m_axis_tready=0;
 wire s_axis_tready, m_axis_tvalid, m_axis_tlast;
 wire [31:0] m_axis_tdata;
 axis_increment dut(.*);
 integer sent=0, received=0, packets=0, stalls=0, simultaneous=0, cycle=0;
 reg held=0;
 reg [31:0] held_data;
 reg held_last;
 function automatic [31:0] payload(input integer i);
   payload = (i==11) ? 32'hffffffff : i*10;
 endfunction
 function automatic last(input integer i);
   last = (i==3 || i==7 || i==11);
 endfunction
 initial begin
   $dumpfile("axis_increment.vcd"); $dumpvars(0,tb_axis_increment);
   repeat(3) @(negedge clk);
   rst_n=1;
   while(received<12) begin
     @(negedge clk);
     s_axis_tvalid=(sent<12);
     s_axis_tdata=payload(sent);
     s_axis_tlast=last(sent);
     m_axis_tready=(cycle%7>=3);
     cycle=cycle+1;
   end
   s_axis_tvalid=0; m_axis_tready=1;
   repeat(3) @(negedge clk);
   if(sent!=12 || received!=12 || packets!=3 || stalls==0 || simultaneous==0 || m_axis_tvalid!==0)
     $fatal(1,"Coverage/count failure");
   $display("PASS: 12 beats, 3 packets, backpressure, simultaneous transfer, overflow");
   $finish;
 end
 always @(posedge clk) if(rst_n) begin
   if(held && (m_axis_tvalid!==1 || m_axis_tdata!==held_data || m_axis_tlast!==held_last))
     $fatal(1,"Output changed under stall");
   held=m_axis_tvalid && !m_axis_tready;
   held_data=m_axis_tdata; held_last=m_axis_tlast;
   if(held) stalls=stalls+1;
   if(s_axis_tvalid && s_axis_tready) sent=sent+1;
   if(s_axis_tvalid && s_axis_tready && m_axis_tvalid && m_axis_tready) simultaneous=simultaneous+1;
   if(m_axis_tvalid && m_axis_tready) begin
     if(received>=12 || m_axis_tdata !== (payload(received)+32'd1) || m_axis_tlast !== last(received))
       $fatal(1,"Mismatch beat %0d",received);
     if(m_axis_tlast) packets=packets+1;
     $display("beat=%0d data=%h last=%b",received,m_axis_tdata,m_axis_tlast);
     received=received+1;
   end
 end
 initial begin #10000; $fatal(1,"Timeout"); end
endmodule
