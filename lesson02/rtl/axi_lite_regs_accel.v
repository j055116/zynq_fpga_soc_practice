`timescale 1ns/1ps // 模擬時間單位為 1 ns，精度為 1 ps。
// AXI4-Lite 控制介面。軟體設定 BIAS、觸發 START，並讀回運算狀態與總和。
module axi_lite_regs_accel ( // 宣告加速器的 AXI4-Lite 暫存器模組。
    output reg start_pulse, output wire [31:0] bias_cfg, // 向運算核心輸出啟動脈衝及 32 位元偏移設定。
    input wire [31:0] accel_status, accel_sum, // 接收運算核心提供的狀態與累計結果。
    input wire ACLK, ARESETn, // 匯流排時脈與同步低有效重置信號。
    input wire [7:0] S_AXI_AWADDR, input wire S_AXI_AWVALID, output wire S_AXI_AWREADY, // AW 通道傳送 8 位元寫入位址及握手訊號。
    input wire [31:0] S_AXI_WDATA, input wire [3:0] S_AXI_WSTRB, // WDATA 是寫入值，WSTRB 的每個位元對應一個 byte。
    input wire S_AXI_WVALID, output wire S_AXI_WREADY, // WVALID 表示寫入資料有效，WREADY 表示可接收。
    output reg [1:0] S_AXI_BRESP, output reg S_AXI_BVALID, input wire S_AXI_BREADY, // B 通道回傳寫入結果，BVALID 與 BREADY 用於握手。
    input wire [7:0] S_AXI_ARADDR, input wire S_AXI_ARVALID, output wire S_AXI_ARREADY, // AR 通道傳送 8 位元讀取位址及握手訊號。
    output reg [31:0] S_AXI_RDATA, output reg [1:0] S_AXI_RRESP, // R 通道輸出 32 位元讀回資料及 2 位元回應碼。
    output reg S_AXI_RVALID, input wire S_AXI_RREADY // RVALID 表示讀取回應有效，RREADY 表示主端可接收。
); // 結束模組介面宣告。
    // CONTROL（0x00）保存軟體寫入值，BIAS（0x08）對應 data_reg。
    // bias_cfg 隨 BIAS 更新，加速器會在接受 start 時鎖存這個值。
    reg [31:0] control_reg, data_reg; // 保存 CONTROL 與 BIAS 的軟體寫入值。
    assign bias_cfg = data_reg; // 持續將 BIAS 暫存器的值送到加速器。

    // AW 與 W 可先後握手。各用一組緩衝保存位址或資料與 byte enable。
    reg [7:0] awaddr_buf; // 保存已完成 AW 握手的寫入位址。
    reg [31:0] wdata_buf; // 保存已完成 W 握手的寫入資料。
    reg [3:0] wstrb_buf; // 保存與寫入資料同行的四個 byte enable。
    reg aw_pending, w_pending; // 分別標記 AW 位址及 W 資料已緩衝、等待提交。
    integer k; // 逐一選擇 32 位元暫存器的四個 byte。
    reg [31:0] masked_value; // 保留的 32 位元宣告，目前未使用。

    // 各寫入緩衝有空位且上一筆 B 回應已送出時，才接收對應通道。
    assign S_AXI_AWREADY = !aw_pending && !S_AXI_BVALID; // AW 緩衝為空且沒有待接收的 B 回應時，可收位址。
    assign S_AXI_WREADY  = !w_pending  && !S_AXI_BVALID; // W 緩衝為空且沒有待接收的 B 回應時，可收資料。
    // R 回應等待主端接收期間，暫停接受新的 AR 位址。
    assign S_AXI_ARREADY = !S_AXI_RVALID; // 沒有待接收的 R 回應時，可收讀取位址。

    always @(posedge ACLK) begin // 在 ACLK 上升緣更新暫存器與交易狀態。
        // 同步低有效重置。清除軟體設定、待處理的寫入和匯流排回應。
        if (!ARESETn) begin // 在上升緣取樣到 ARESETn 為低時執行重置。
            control_reg <= 0; data_reg <= 0; start_pulse <= 0; // 清除控制值、偏移值和啟動脈衝。
            awaddr_buf <= 0; wdata_buf <= 0; wstrb_buf <= 0; // 清除寫入位址、資料與 byte enable 緩衝。
            aw_pending <= 0; w_pending <= 0; // 標記 AW 與 W 緩衝都為空。
            S_AXI_BVALID <= 0; S_AXI_BRESP <= 0; // 取消待送的 B 回應並清零回應碼。
            S_AXI_RVALID <= 0; S_AXI_RRESP <= 0; S_AXI_RDATA <= 0; // 取消待送的 R 回應並清零回應碼及資料。
        end else begin // 離開重置後執行正常的讀寫流程。
            // START 預設在下一拍清除。寫入提交時才可能再次拉高。
            start_pulse <= 0; // 每拍預設拉低 START，寫入觸發條件可覆寫此值。

            // AW 握手時鎖存寫入的 byte offset。
            if (S_AXI_AWVALID && S_AXI_AWREADY) begin // AWVALID 和 AWREADY 同時為高時接收位址。
                awaddr_buf <= S_AXI_AWADDR; // 將本次握手的位址存進 AW 緩衝。
                aw_pending <= 1; // 標記已收到位址並等待寫入提交。
            end // 結束 AW 位址擷取。
            // W 握手時一併鎖存寫入資料與 WSTRB。
            if (S_AXI_WVALID && S_AXI_WREADY) begin // WVALID 和 WREADY 同時為高時接收資料。
                wdata_buf <= S_AXI_WDATA; // 將本次握手的資料存進 W 緩衝。
                wstrb_buf <= S_AXI_WSTRB; // 將同一筆資料的 byte enable 一併存下。
                w_pending <= 1; // 標記已收到資料並等待寫入提交。
            end // 結束 W 資料擷取。
            // 位址和資料都已緩衝後，提交寫入、建立 B 回應並釋放緩衝。
            if (aw_pending && w_pending && !S_AXI_BVALID) begin // 兩個緩衝皆有資料且 B 通道空閒時提交寫入。
                S_AXI_BVALID <= 1; // 拉高 BVALID，表示寫入回應已備妥。
                S_AXI_BRESP <= 2'b00; // 回傳 OKAY，保留位址的寫入也使用這個回應碼。
                // 寫 CONTROL.bit0 = 1 且啟用最低 byte 時，產生一拍 START。
                // CONTROL 的讀回值仍保留。加速器依 busy 決定是否接受 START。
                if (awaddr_buf == 0 && wstrb_buf[0] && wdata_buf[0]) start_pulse <= 1; // 寫入 0x00 的最低 byte 且 bit 0 為 1 時觸發 START。

                // 每個 WSTRB 位元控制一個 byte。STATUS、SUM 及未映射位址的寫入忽略。
                case (awaddr_buf) // 依緩衝中的位址選擇寫入目標。
                    8'h00: for (k=0; k<4; k=k+1) // 位址 0x00 選擇 CONTROL，依序檢查四個 byte。
                        if (wstrb_buf[k]) control_reg[k*8 +: 8] <= wdata_buf[k*8 +: 8]; // 只更新對應 WSTRB 位元為 1 的 CONTROL byte。
                    8'h08: for (k=0; k<4; k=k+1) // 位址 0x08 選擇 BIAS，依序檢查四個 byte。
                        if (wstrb_buf[k]) data_reg[k*8 +: 8] <= wdata_buf[k*8 +: 8]; // 只更新對應 WSTRB 位元為 1 的 BIAS byte。
                    default: ; // 忽略唯讀暫存器和未映射位址的寫入。
                endcase // 結束寫入位址解碼。
                aw_pending <= 0; // 釋放已消耗的 AW 位址。
                w_pending <= 0; // 釋放已消耗的 W 資料與 byte enable。
            end // 結束本次寫入提交。
            // BVALID 保持到 B 通道握手。
            if (S_AXI_BVALID && S_AXI_BREADY) S_AXI_BVALID <= 0; // 主端接收 B 回應後清除 BVALID。

            // AR 握手時鎖存讀回值。STATUS（0x04）和 SUM（0x0C）來自加速器。
            // 未映射位址讀回 0。
            if (S_AXI_ARVALID && S_AXI_ARREADY) begin // 讀取位址完成 AR 握手時產生一筆 R 回應。
                S_AXI_RVALID <= 1; // 拉高 RVALID，表示讀取回應已備妥。
                S_AXI_RRESP <= 2'b00; // 讀取回應碼設為 OKAY。
                case (S_AXI_ARADDR) // 依這次握手的 AR 位址選擇讀回資料。
                    8'h00: S_AXI_RDATA <= control_reg; // 位址 0x00 讀回已保存的 CONTROL。
                    8'h04: S_AXI_RDATA <= accel_status; // 位址 0x04 讀取加速器當下的 STATUS。
                    8'h08: S_AXI_RDATA <= data_reg; // 位址 0x08 讀回已設定的 BIAS。
                    8'h0c: S_AXI_RDATA <= accel_sum; // 位址 0x0C 讀取加速器當下的 SUM。
                    default: S_AXI_RDATA <= 0; // 未映射位址讀回零。
                endcase // 結束讀取位址解碼。
            end // 結束 R 回應的建立。
            // RVALID、RDATA 和 RRESP 在等待 RREADY 時保持穩定。
            if (S_AXI_RVALID && S_AXI_RREADY) S_AXI_RVALID <= 0; // 主端接收 R 回應後清除 RVALID。
        end // 結束正常讀寫流程。
    end // 結束時序區塊。
endmodule // 結束 AXI4-Lite 暫存器模組。
