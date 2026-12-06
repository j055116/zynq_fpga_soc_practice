`timescale 1ns/1ps
module tb_soc_accel;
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
    wire start, busy, done;
    wire [31:0] bias_cfg, sum;
    reg [31:0] s_data=0;
    reg s_valid=0, s_last=0, m_ready=0;
    wire s_ready, m_valid, m_last;
    wire [31:0] m_data;
    integer sent=0, received=0, out_stalls=0, in_stalls=0;
    integer frame_n=0;
    integer csv;
    reg [31:0] expect_bias=0, expect_base=0;
    reg stalled=0;
    reg [31:0] held_data;
    reg held_last;
    axis_add accel(.clk(clk),.rstn(rstn),.start(start),.bias_cfg(bias_cfg),
        .busy(busy),.done(done),.sum(sum),
        .s_data(s_data),.s_valid(s_valid),.s_last(s_last),.s_ready(s_ready),
        .m_data(m_data),.m_valid(m_valid),.m_last(m_last),.m_ready(m_ready));
    // Scoreboard samples at the same rising edge as the DUT.
    always @(posedge clk) begin
        if (!rstn) stalled=0;
        else begin
            if (stalled && (m_valid !== 1'b1 || m_data !== held_data || m_last !== held_last))
                $fatal(1,"Output changed while stalled");
            stalled = m_valid && !m_ready;
            held_data=m_data; held_last=m_last;
            if(s_valid && !s_ready) in_stalls=in_stalls+1;
            if(m_valid && !m_ready) out_stalls=out_stalls+1;
            if(s_valid && s_ready) sent=sent+1;
            if(m_valid && m_ready) begin
                if (received >= frame_n) $fatal(1,"Extra output");
                if (m_data !== (expect_base + received + expect_bias))
                    $fatal(1,"Data/order mismatch beat=%0d got=%h",received,m_data);
                if (m_last !== (received == frame_n-1)) $fatal(1,"TLAST mismatch");
                $fdisplay(csv,"%0d,%0d",m_data,m_last);
                received=received+1;
            end
        end
    end
    axi_lite_regs_accel regs(
        .start_pulse(start),.bias_cfg(bias_cfg),
        .accel_status({30'b0,done,busy}),.accel_sum(sum),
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
        if (cycles>3000) $fatal(1,"TIMEOUT");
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
    task send_frame;
        input integer n;
        input [31:0] base;
        input integer gap;
        integer i;
        begin
            for(i=0;i<n;i=i+1) begin
                @(negedge clk); s_valid=1; s_data=base+i; s_last=(i==n-1);
                @(posedge clk);
                while(!s_ready) @(posedge clk);
                @(negedge clk); s_valid=0; s_last=0;
                repeat(gap) @(negedge clk);
            end
        end
    endtask
    task run_frame;
        input integer n;
        input [31:0] base, bias_value, sum_expected;
        input integer use_stalls, gap;
        begin
            frame_n=n; expect_base=base; expect_bias=bias_value;
            sent=0; received=0; in_stalls=0; out_stalls=0;
            m_ready=0;
            write_reg(8'h08,bias_value,4'hf);
            write_reg(8'h00,1,4'h1);
            wait(busy);
            read_check(8'h04,1); // busy=1, done=0
            fork
                send_frame(n,base,gap);
                begin
                    if(use_stalls) begin
                        repeat(8) @(negedge clk);
                        // Repeated deterministic backpressure; no random seed needed.
                        while(!done) begin
                            m_ready=1; repeat(2) @(negedge clk);
                            m_ready=0; repeat(3) @(negedge clk);
                        end
                    end else begin
                        @(negedge clk); m_ready=1;
                        wait(done);
                    end
                end
            join
            @(negedge clk); m_ready=0;
            read_check(8'h04,2); // sticky done, idle
            read_check(8'h0c,sum_expected);
            if(sent!=n || received!=n) $fatal(1,"Beat count mismatch");
            if(use_stalls && (out_stalls==0 || (n>1 && in_stalls==0))) $fatal(1,"No backpressure coverage");
            $display("FRAME PASS n=%0d sum=%h input_stalls=%0d output_stalls=%0d",n,sum_expected,in_stalls,out_stalls);
        end
    endtask
    initial begin
        csv=$fopen("results.csv","w");
        if (!csv) $fatal(1,"Cannot create results.csv");
        $fdisplay(csv,"data,last");
        $dumpfile("wave.vcd"); $dumpvars(0,tb_soc_accel);
        repeat(4) @(negedge clk); rstn=1;
        read_check(8'h04,0);
        read_check(8'h0c,0);
        // run_frame(8,0,10,108,1,0);
        run_frame(8,0,20,188,1,0);
        run_frame(4,10,1,50,0,2); // restart and input gaps
        run_frame(1,32'hffffffff,1,0,1,0); // modulo overflow + one-beat TLAST
        // A partial frame is aborted by synchronous reset.
        frame_n=3; expect_base=0; expect_bias=1; sent=0; received=0;
        write_reg(8'h08,1,4'hf); write_reg(8'h00,1,4'h1); wait(busy);
        send_frame(1,0,0); // leaves one output pending
        @(negedge clk); rstn=0;
        repeat(2) @(negedge clk); rstn=1;
        if(m_valid || busy || done) $fatal(1,"Reset failed to flush");
        read_check(8'h0c,0);
        run_frame(2,0,3,7,0,0);
        $fclose(csv);
        $display("ALL TESTS PASSED"); $finish;
    end
endmodule
