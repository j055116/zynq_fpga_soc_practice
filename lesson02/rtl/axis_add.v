`timescale 1ns/1ps // 模擬時間單位為 1 ns，精度為 1 ps。
// AXI4-Stream 加偏移值。每拍最多傳一個完整 32-bit word，使用 TLAST 標記封包結尾。
module axis_add ( // 宣告 AXI4-Stream 加偏移值模組。
    input wire clk, rstn, start, // 輸入時脈、同步低有效重置及啟動脈衝。
    input wire [31:0] bias_cfg, // 輸入軟體設定的 32 位元偏移值。
    output reg busy, done, // 輸出運算中與封包完成旗標。
    output reg [31:0] sum, // 輸出已送出資料的 32 位元累計值。
    input wire [31:0] s_data, // 接收本拍的 32 位元輸入資料。
    input wire s_valid, s_last, // s_valid 標記輸入有效，s_last 標記封包最後一筆。
    output wire s_ready, // 向上游表示本拍可接收一筆資料。
    output reg [31:0] m_data, // 輸出槽保存加上偏移值後的資料。
    output reg m_valid, m_last, // m_valid 標記輸出槽有資料，m_last 標記最後一筆。
    input wire m_ready // 下游以 m_ready 表示可接收資料。
); // 結束模組介面宣告。
    // bias 是目前封包的偏移值。end_seen 表示輸入 TLAST 已握手。
    reg [31:0] bias; // 保存本封包開始時鎖存的偏移值。
    reg end_seen; // 記錄本封包的輸入 TLAST 是否已握手。

    // 運算期間，輸出槽為空或本拍會被下游取走時，才能接收一筆輸入。
    // 收到輸入 TLAST 後，封鎖後續輸入，直到下一次啟動。
    assign s_ready = busy && !end_seen && (!m_valid || m_ready); // 只有封包尚可收資料且輸出槽可用時才拉高 s_ready。

    always @(posedge clk) begin // 在 clk 上升緣更新加速器狀態及輸出槽。
        // 同步低有效重置。清除封包狀態、累計值和待送出的資料。
        if (!rstn) begin // 在上升緣取樣到 rstn 為低時執行重置。
            busy <= 0; done <= 0; sum <= 0; bias <= 0; // 清除運算狀態、累計值與封包偏移值。
            end_seen <= 0; m_valid <= 0; m_data <= 0; m_last <= 0; // 清除封包結尾標記與輸出槽內容。
        end else begin // 離開重置後處理啟動及串流握手。
            // 閒置時接受 START，鎖存 BIAS、清零 SUM，並開啟新封包。
            // busy 期間收到的 START 一律忽略，包含最後一筆輸出握手當拍。
            if (start && !busy) begin // 只有閒置時才接受 start 脈衝。
                busy <= 1; done <= 0; sum <= 0; // 開始新封包，並清除前次完成旗標與總和。
                bias <= bias_cfg; end_seen <= 0; // 鎖存目前的偏移設定，允許接收新封包的資料。
            end // 結束新封包初始化。
            // 只有輸出握手才累加 SUM。帶 TLAST 的輸出被接收時，才設定 done。
            // 等待下游期間，輸出槽維持原本的 VALID、DATA 與 LAST。
            if (m_valid && m_ready) begin // m_valid 和 m_ready 同時為高時送出槽內資料。
                m_valid <= 0; // 先標記輸出槽已清空，同拍接收新資料時會再拉高。
                sum <= sum + m_data; // 只累加已送出的資料，保留總和的低 32 位元。
                if (m_last) begin busy <= 0; done <= 1; end // 最後一筆輸出握手後結束忙碌並標記完成。
            end // 結束輸出握手處理。
            // 輸入握手後，把加法結果與 TLAST 一起寫入輸出槽。
            // 若本拍同時送出舊資料並接收新資料，這裡會讓 m_valid 保持為 1。
            if (s_valid && s_ready) begin // s_valid 和 s_ready 同時為高時接收輸入資料。
                m_data <= s_data + bias; // 將輸入加上鎖存的偏移值，保留結果的低 32 位元。
                m_last <= s_last; // 將輸入的 TLAST 隨加法結果一起存入輸出槽。
                m_valid <= 1; // 標記新結果有效，等待下游接收。
                if (s_last) end_seen <= 1; // 收下輸入 TLAST 後停止接收更多輸入。
            end // 結束輸入握手處理。
        end // 結束正常運算流程。
    end // 結束時序區塊。
endmodule // 結束加偏移值模組。
