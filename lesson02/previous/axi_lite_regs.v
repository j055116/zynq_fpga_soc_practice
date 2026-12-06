`timescale 1ns/1ps
// AXI4-Lite 暫存器介面。AW/W 接收寫入位址與資料，B 回傳寫入結果。
// AR 接收讀取位址，R 回傳讀取資料與結果。各通道在 ACLK 上升緣握手。
module axi_lite_regs (
    input wire ACLK, ARESETn,
    input wire [7:0] S_AXI_AWADDR, input wire S_AXI_AWVALID, output wire S_AXI_AWREADY,
    input wire [31:0] S_AXI_WDATA, input wire [3:0] S_AXI_WSTRB,
    input wire S_AXI_WVALID, output wire S_AXI_WREADY,
    output reg [1:0] S_AXI_BRESP, output reg S_AXI_BVALID, input wire S_AXI_BREADY,
    input wire [7:0] S_AXI_ARADDR, input wire S_AXI_ARVALID, output wire S_AXI_ARREADY,
    output reg [31:0] S_AXI_RDATA, output reg [1:0] S_AXI_RRESP,
    output reg S_AXI_RVALID, input wire S_AXI_RREADY
);
    // 軟體可讀寫的暫存器：CONTROL 位於 0x00，DATA 位於 0x08。
    reg [31:0] control_reg, data_reg;

    // AW 和 W 可以先後到達。各自保存已握手的內容，並用 pending 標記。
    reg [7:0] awaddr_buf;
    reg [31:0] wdata_buf;
    reg [3:0] wstrb_buf;
    reg aw_pending, w_pending;
    integer k;
    reg [31:0] masked_value;

    // 各通道的緩衝空著，且沒有等待主端接收的 B 回應，才接受新資料。
    assign S_AXI_AWREADY = !aw_pending && !S_AXI_BVALID;
    assign S_AXI_WREADY  = !w_pending  && !S_AXI_BVALID;
    // 前一筆 R 回應仍有效時，暫停接收新的讀取位址。
    assign S_AXI_ARREADY = !S_AXI_RVALID;

    always @(posedge ACLK) begin
        // 同步低有效重置。在時脈上升緣清除暫存器、緩衝和待處理回應。
        if (!ARESETn) begin
            control_reg <= 0; data_reg <= 0;
            awaddr_buf <= 0; wdata_buf <= 0; wstrb_buf <= 0;
            aw_pending <= 0; w_pending <= 0;
            S_AXI_BVALID <= 0; S_AXI_BRESP <= 0;
            S_AXI_RVALID <= 0; S_AXI_RRESP <= 0; S_AXI_RDATA <= 0;
        end else begin
            // AW 握手：保存 byte address，等候對應的 W 資料。
            if (S_AXI_AWVALID && S_AXI_AWREADY) begin
                awaddr_buf <= S_AXI_AWADDR;
                aw_pending <= 1;
            end
            // W 握手：一併保存資料和 WSTRB，等候對應的 AW 位址。
            if (S_AXI_WVALID && S_AXI_WREADY) begin
                wdata_buf <= S_AXI_WDATA;
                wstrb_buf <= S_AXI_WSTRB;
                w_pending <= 1;
            end
            // 兩邊都已緩衝時才提交寫入。WSTRB[k] 只允許更新第 k 個 byte。
            // 提交後釋放兩個緩衝，並送出一筆 B 回應。
            if (aw_pending && w_pending && !S_AXI_BVALID) begin
                S_AXI_BVALID <= 1;
                S_AXI_BRESP <= 2'b00; // OKAY, including writes to reserved addresses
                case (awaddr_buf)
                    8'h00: for (k=0; k<4; k=k+1)
                        if (wstrb_buf[k]) control_reg[k*8 +: 8] <= wdata_buf[k*8 +: 8];
                    8'h08: for (k=0; k<4; k=k+1)
                        if (wstrb_buf[k]) data_reg[k*8 +: 8] <= wdata_buf[k*8 +: 8];
                    default: ; // STATUS is read-only; reserved addresses ignored
                endcase
                aw_pending <= 0;
                w_pending <= 0;
            end
            // B 回應保持有效，直到主端以 BREADY 接收。
            if (S_AXI_BVALID && S_AXI_BREADY) S_AXI_BVALID <= 0;

            // AR 握手時解碼位址並鎖存 R 回應。STATUS 固定讀回 1，未映射位址讀回 0。
            if (S_AXI_ARVALID && S_AXI_ARREADY) begin
                S_AXI_RVALID <= 1;
                S_AXI_RRESP <= 2'b00;
                case (S_AXI_ARADDR)
                    8'h00: S_AXI_RDATA <= control_reg;
                    8'h04: S_AXI_RDATA <= 32'h0000_0001; // mock status: ready
                    8'h08: S_AXI_RDATA <= data_reg;
                    default: S_AXI_RDATA <= 0;
                endcase
            end
            // 等待 RREADY 期間保持 RDATA、RRESP 和 RVALID，握手後才清除 RVALID。
            if (S_AXI_RVALID && S_AXI_RREADY) S_AXI_RVALID <= 0;
        end
    end
endmodule
