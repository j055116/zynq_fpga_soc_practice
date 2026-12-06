`timescale 1ns/1ps
module axis_fifo #(parameter DATA_WIDTH=32, DEPTH=4)(
 input wire clk, rst_n,
 input wire [DATA_WIDTH-1:0] s_axis_tdata,
 input wire s_axis_tvalid, s_axis_tlast,
 output wire s_axis_tready,
 output wire [DATA_WIDTH-1:0] m_axis_tdata,
 output wire m_axis_tvalid, m_axis_tlast,
 input wire m_axis_tready
);
 localparam PTR_WIDTH = DEPTH > 1 ? $clog2(DEPTH) : 1;
 reg [PTR_WIDTH-1:0] rd_ptr, wr_ptr;
 reg [$clog2(DEPTH+1)-1:0] count;
 reg [DATA_WIDTH-1:0] data_mem [0:DEPTH-1];
 reg last_mem [0:DEPTH-1];
 assign m_axis_tvalid = rst_n && (count != 0);
 wire pop = m_axis_tvalid && m_axis_tready;
 assign s_axis_tready = rst_n && ((count != DEPTH) || pop);
 wire push = s_axis_tvalid && s_axis_tready;
 assign m_axis_tdata = data_mem[rd_ptr];
 assign m_axis_tlast = last_mem[rd_ptr];
 always @(posedge clk) begin
   if (!rst_n) begin
     rd_ptr <= 0; wr_ptr <= 0; count <= 0;
   end else begin
     if (push) begin
       data_mem[wr_ptr] <= s_axis_tdata;
       last_mem[wr_ptr] <= s_axis_tlast;
       wr_ptr <= (wr_ptr == DEPTH-1) ? 0 : wr_ptr+1'b1;
     end
     if (pop) rd_ptr <= (rd_ptr == DEPTH-1) ? 0 : rd_ptr+1'b1;
     case ({push,pop})
       2'b10: count <= count+1'b1;
       2'b01: count <= count-1'b1;
       default: count <= count;
     endcase
   end
 end
endmodule
