`timescale 1ns/1ps
module axis_increment #(parameter DATA_WIDTH=32)(
 input wire clk, rst_n,
 input wire [DATA_WIDTH-1:0] s_axis_tdata,
 input wire s_axis_tvalid, s_axis_tlast,
 output wire s_axis_tready,
 output reg [DATA_WIDTH-1:0] m_axis_tdata,
 output reg m_axis_tvalid, m_axis_tlast,
 input wire m_axis_tready
);
 assign s_axis_tready = !m_axis_tvalid || m_axis_tready;
 always @(posedge clk) begin
   if (!rst_n) begin
     m_axis_tvalid <= 0; m_axis_tdata <= 0; m_axis_tlast <= 0;
   end else if (s_axis_tready) begin
     m_axis_tvalid <= s_axis_tvalid;
     if (s_axis_tvalid) begin
       m_axis_tdata <= s_axis_tdata + 1'b1;
       m_axis_tlast <= s_axis_tlast;
     end
   end
 end
endmodule
