`timescale 1ns/1ps
module tb_axi_lite_regs;
    reg clk=0; always #5 clk=~clk;
    reg rstn=0;
    reg [7:0] awaddr=0, araddr=0;
    reg awvalid=0, wvalid=0, arvalid=0, bready=0, rready=0;
    reg [31:0] wdata=0;
    reg [3:0] wstrb=0;
    wire awready, wready, arready, bvalid, rvalid;
    wire [1:0] bresp, rresp;
    wire [31:0] rdata;
    integer cycles=0;
    axi_lite_regs dut(
        .ACLK(clk),.ARESETn(rstn),
        .S_AXI_AWADDR(awaddr),.S_AXI_AWVALID(awvalid),.S_AXI_AWREADY(awready),
        .S_AXI_WDATA(wdata),.S_AXI_WSTRB(wstrb),.S_AXI_WVALID(wvalid),.S_AXI_WREADY(wready),
        .S_AXI_BRESP(bresp),.S_AXI_BVALID(bvalid),.S_AXI_BREADY(bready),
        .S_AXI_ARADDR(araddr),.S_AXI_ARVALID(arvalid),.S_AXI_ARREADY(arready),
        .S_AXI_RDATA(rdata),.S_AXI_RRESP(rresp),.S_AXI_RVALID(rvalid),.S_AXI_RREADY(rready)
    );
    // Global watchdog catches stuck transactions.
    always @(posedge clk) begin
        cycles <= cycles+1;
        if (cycles>500) $fatal(1,"TIMEOUT");
    end
    task write_reg;
        input [7:0] addr;
        input [31:0] value;
        input [3:0] strobe;
        begin
            @(negedge clk);
            awaddr=addr; awvalid=1;
            wdata=value; wstrb=strobe; wvalid=1;
            bready=0;
            // This test sends AW and W together; the RTL also buffers independent arrivals.
            @(posedge clk);
            if (!awready || !wready) $fatal(1,"Unexpected AW/W stall");
            @(negedge clk); awvalid=0; wvalid=0;
            wait(bvalid);
            if (bresp!==2'b00) $fatal(1,"BRESP failure");
            @(negedge clk); bready=1;
            @(negedge clk); bready=0;
            $display("WRITE addr=%h value=%h strobe=%h OK",addr,value,strobe);
        end
    endtask
    task read_check;
        input [7:0] addr;
        input [31:0] expected;
        begin
            @(negedge clk); araddr=addr; arvalid=1; rready=0;
            @(posedge clk);
            if (!arready) $fatal(1,"Unexpected AR stall");
            @(negedge clk); arvalid=0;
            wait(rvalid);
            if (rresp!==2'b00 || rdata!==expected)
                $fatal(1,"READ addr=%h expected=%h got=%h",addr,expected,rdata);
            @(negedge clk); rready=1;
            @(negedge clk); rready=0;
            $display("READ addr=%h value=%h PASS",addr,expected);
        end
    endtask
    initial begin
        $dumpfile("wave.vcd"); $dumpvars(0,tb_axi_lite_regs);
        repeat(4) @(negedge clk); rstn=1;
        read_check(8'h00,32'h00000000);
        read_check(8'h04,32'h00000001);
        write_reg(8'h00,32'h12345678,4'hF);
        read_check(8'h00,32'h12345678);
        write_reg(8'h00,32'h0000AB00,4'b0010);
        read_check(8'h00,32'h1234AB78);
        write_reg(8'h08,32'hDEADBEEF,4'hF);
        read_check(8'h08,32'hDEADBEEF);
        write_reg(8'h04,32'hFFFFFFFF,4'hF);
        read_check(8'h04,32'h00000001);
        $display("ALL TESTS PASSED");
        $finish;
    end
endmodule
