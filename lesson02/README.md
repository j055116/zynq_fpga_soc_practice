# 第 02 課：AXI4-Lite 控制 AXI4-Stream 加速器

課程日期：2026-11-02。時間：100–120 分鐘。無需 FPGA 開發板。

## 延續依據與目標

前次教材 `zynq_lesson01_axi_lite.zip` 建立了 0x00 CONTROL、0x04 mock STATUS、0x08 DATA，及 AXI4-Lite directed testbench。本課保留其 AW/W 獨立緩衝與 WSTRB 寫入設計，把 DATA 用作偏移值，將 mock STATUS 換成真正的運算狀態。

這是依教材進度安排，沒有把「已提供教材」當成「學員已完成」。如果前次尚未執行，先做下面的回歸再繼續。

本課結束後，你應能：

1. 用 AXI4-Lite 寫入 bias 與 start，讀回 busy/done 與 sum。
2. 解釋串流每筆資料何時真正被接收，及背壓如何往上游傳遞。
3. 用模擬器的 VCD 與自動檢查證明資料、順序、TLAST 都正確。
4. 展示「控制路徑 + 資料路徑」的最小加速器原型。

## RTL 與 testbench 導覽

Lesson 2 把 AXI4-Lite 暫存器介面接到一個 AXI4-Stream 運算核心。控制端設定一次偏移值，資料端逐筆加上偏移值並送出，同時累加下游已接收的輸出。

### 檔案與模組

| 模組 | 檔案 | 用途 |
|---|---|---|
| `axi_lite_regs_accel` | [rtl/axi_lite_regs_accel.v](rtl/axi_lite_regs_accel.v) | 控制介面。接收 MMIO 讀寫，提供 START、BIAS，讀回 STATUS、SUM。 |
| `axis_add` | [rtl/axis_add.v](rtl/axis_add.v) | 串流運算。對每筆資料加上偏移值，處理背壓並回報累計值與完成狀態。 |
| `tb_soc_accel` | [tb/tb_soc_accel.v](tb/tb_soc_accel.v) | 整合模擬頂層。實例化 `regs` 和 `accel`，驅動控制與串流兩側，並檢查輸出。 |
| `axi_lite_regs` | [previous/axi_lite_regs.v](previous/axi_lite_regs.v) | Lesson 1 回歸用 RTL，提供 CONTROL、固定 STATUS 和 DATA。 |
| `tb_axi_lite_regs` | [previous/tb_axi_lite_regs.v](previous/tb_axi_lite_regs.v) | Lesson 1 回歸頂層，檢查讀寫、byte mask 和唯讀 STATUS。 |

範圍為 2026-12-05 工作目錄中的上述 Verilog 檔案。整合頂層是模擬用 testbench。兩個本課 RTL 模組皆為固定寬度，無參數、外部 IP 或 include。整合模擬共用一組 10 ns 週期時脈，兩個核心皆在時脈上升緣取樣低有效同步重置。

### 控制與資料怎麼走

```mermaid
flowchart TD
    subgraph TB["tb_soc_accel"]
        MMIO["MMIO tasks"] <-->|"AXI4-Lite · AW/W/B、AR/R"| REGS["regs · axi_lite_regs_accel"]
        REGS -->|"控制 · start、bias_cfg"| ACCEL["accel · axis_add"]
        ACCEL -.->|"狀態 · done、busy、sum"| REGS
        SOURCE["send_frame"] -->|"輸入 · s_data、s_valid、s_last"| ACCEL
        ACCEL -.->|"s_ready"| SOURCE
        ACCEL -->|"輸出 · m_data、m_valid、m_last"| SINK["下游"]
        SINK -.->|"m_ready"| ACCEL
    end
```

| 介面 | 訊號與方向 | 閱讀重點 |
|---|---|---|
| AXI4-Lite 寫入 | AWADDR 8 位元、WDATA 32 位元、WSTRB 4 位元由主端送入。BRESP 2 位元由 `regs` 回傳。 | AW 和 W 各自握手。兩者皆緩衝後才提交寫入。 |
| AXI4-Lite 讀取 | ARADDR 8 位元由主端送入。RDATA 32 位元、RRESP 2 位元由 `regs` 回傳。 | AR 握手時鎖存讀值。R 回應在下游接收前保持穩定。 |
| 啟動與回報 | `regs → accel` 送 1 位元 `start`、32 位元 `bias_cfg`。`accel → regs` 回傳 1 位元 `busy`、`done` 和 32 位元 `sum`。 | Testbench 將 `done`、`busy` 分別接到 STATUS bit 1、bit 0。 |
| AXI4-Stream | 每側有 32 位元 DATA 及 1 位元 VALID、READY、LAST。READY 朝資料來源返回。 | DATA 與 LAST 在上升緣且 VALID、READY 都為 1 時一起傳輸。 |

### 從程式碼追蹤每個區塊

| 檔案 | 搜尋字串或區塊 | 讀入與更新 |
|---|---|---|
| `axi_lite_regs_accel.v` | `assign S_AXI_AWREADY`、`S_AXI_WREADY`、`S_AXI_ARREADY` | 由緩衝佔用和 B/R 回應狀態決定何時接受新請求。 |
| 同上 | `always @(posedge ACLK)` 內的 AW/W 擷取 | AW 握手保存位址。W 握手保存資料和 WSTRB。各自設定 pending。 |
| 同上 | `aw_pending && w_pending` | 依位址與 WSTRB 更新 CONTROL 或 BIAS，產生 B 回應，並釋放兩個緩衝。CONTROL bit 0 寫 1 且 WSTRB bit 0 有效時會產生一拍 START。 |
| 同上 | `S_AXI_ARVALID && S_AXI_ARREADY` | 讀取 CONTROL、STATUS、BIAS 或 SUM 並鎖存在 RDATA。B/R 的 VALID 各自在握手後清除。 |
| `axis_add.v` | `assign s_ready` | `busy && !end_seen && (!m_valid || m_ready)`。輸出槽可用且本包輸入尚未結束時才收資料。 |
| 同上 | `always @(posedge clk)` 內的 `start && !busy` | 初始化封包。鎖存偏移值、清除總和與完成旗標。 |
| 同上 | `s_valid && s_ready` | 計算 `s_data + bias`，將結果與 LAST 存入輸出槽。輸入 LAST 握手後鎖住本包的輸入端。 |
| 同上 | `m_valid && m_ready` | 將已送出的資料加進 SUM。若是輸出 LAST，同一拍清除 busy 並設定 done。 |
| `previous/axi_lite_regs.v` | `always @(posedge ACLK)` | 同樣分開緩衝 AW/W、支援 WSTRB，並處理 B、AR、R。0x04 固定讀回 1，0x08 是一般 DATA。 |

三個 RTL 的時序區塊都先處理重置。時序賦值用 `<=`，條件判斷使用該上升緣當下的值。同一拍若輸出槽送走舊資料又接收新資料，`sum` 累加舊的 `m_data`，輸入分支則用新資料補滿輸出槽。

### 一個封包的時序

| 當拍事件 | 上升緣更新後 |
|---|---|
| 加速器閒置且接受 START | `busy=1`，`done=0`，`sum=0`，鎖存 BIAS。 |
| 輸入完成握手 | 輸出槽存入加法結果。若這筆是輸入 LAST，`end_seen=1`，停止接受後續輸入。 |
| 輸出有效但下游尚未 READY | `m_valid`、`m_data`、`m_last` 保持，SUM 等待握手。 |
| 帶 LAST 的輸出完成握手 | SUM 加入最後一筆，`busy=0`、`done=1`。done 保持到下次接受 START 或 reset。 |

例如 BIAS 為 10、輸入為 0 到 7，每筆輸出依序為 10 到 17。最後一筆 17 等待接收時，前七筆若都已送出，SUM 為 91。收下最後一筆後，SUM 為 108。每筆加法與總和都只保留低 32 位元。

### Testbench 怎麼驗證

| 區塊 | 作用 |
|---|---|
| `tb_soc_accel` 的 `always #5` | 產生整合模擬時脈。 |
| `write_reg`、`read_check` | 送出 MMIO 交易並檢查回應碼與預期讀值。現有寫入測試讓 AW 和 W 同時送出。 |
| `send_frame` | 在下降緣驅動輸入，等到上升緣握手才換下一筆，最後一筆帶 LAST。 |
| `run_frame` | 設定 BIAS、寫 START，並行驅動來源與下游 READY，最後檢查 STATUS、SUM、筆數及背壓覆蓋。 |
| `always @(posedge clk)` scoreboard | 檢查資料、順序、LAST 與等待期間的輸出穩定性。每次輸出握手寫一行 CSV。 |
| 另一個 `always @(posedge clk)` | 全域 watchdog，避免交易卡住時模擬無限等待。 |
| `initial` | 建立 VCD、CSV，執行四個完成的封包，另測試中途 reset 清除尚未輸出的一筆資料。 |
| `tb_axi_lite_regs` | 時脈產生器、watchdog、讀寫 tasks 與 `initial` 測試流程共同檢查前課暫存器行為。 |

[Python checker](check_results.py) 用參考公式比對 CSV 的資料、順序與 LAST。RTL 的 STATUS、SUM 讀回值則由 testbench 檢查。可直接比對 [模擬紀錄](evidence/simulation.log)、[CSV](evidence/results.csv) 與 [VCD](evidence/wave.vcd)。

### Windows PowerShell 快速開始

從 `lesson02` 目錄執行，輸出會放在 `build`。執行原則設定只套用於這次啟動的 PowerShell。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run.ps1
python .\check_results.py .\build\results.csv
gtkwave .\build\wave.vcd .\axi_stream_accel.gtkw
```

載入 [GTKWave 配置](axi_stream_accel.gtkw) 後，時脈、運算狀態和串流輸入／輸出預設展開。AXI4-Lite 的五個通道、暫存器內部訊號及 testbench 計數器可按需展開。先找 `m_valid=1`、`m_ready=0`，再沿時脈追到最後一筆完成握手。前課回歸則可使用 [previous 的 GTKWave 配置](previous/axi_lite.gtkw)。

## 工具與安裝

必要：Icarus Verilog（iverilog、vvp）、Python 3；GTKWave 僅用於看波形。

Windows 已有原生 Icarus Verilog 時，可用上面的 PowerShell 流程。若選擇 WSL2 Ubuntu，在系統管理員 PowerShell 執行 `wsl --install -d Ubuntu`，依提示重開並建立帳號，再在 Ubuntu 終端機執行：

```bash
sudo apt update
sudo apt install -y iverilog python3 gtkwave
iverilog -V
python3 --version
```

Linux Ubuntu 使用同一組 apt 指令。WSL 的 GTKWave GUI 需要可用的 WSLg；沒有 GUI 仍可跑完全部自動檢查。已有 Vivado 者也可使用 XSim，無需為本課重裝 Vivado、Vitis 或 PetaLinux。

Icarus 官方安裝說明：https://steveicarus.github.io/iverilog/usage/installation.html

本教材在 Icarus 12.0 跑過；XSim 指令有提供，但本次未在 XSim 執行。

## 100–120 分鐘實作流程

| 時間 | 工作 | 過關條件 |
|---|---|---|
| 0–10 分 | 重跑前次測試 | 看到 ALL TESTS PASSED；說明 AW 與 W 可分開握手 |
| 10–25 分 | 理解新暫存器與資料流 | 能說明 CONTROL、STATUS、BIAS、SUM 的關係 |
| 25–45 分 | 讀 axis_add.v、先預測再跑結果 | 算出 0..7 加 10 後總和 108 |
| 45–65 分 | 執行整合 testbench 與 Python checker | 四個 frame、15 個輸出 beat 全通過 |
| 65–90 分 | GTKWave 檢查背壓與 TLAST | 找出至少一段 valid=1、ready=0 的資料保持區間 |
| 90–105 分 | 改測試值、更新參考值後重跑 | 能解釋修改前後的資料與總和 |
| 105–120 分 | 選一個延伸挑戰、錄製展示 | 展示設定、傳輸、背壓、done 與 sum |

如果只有一小時，完成到自動檢查與一段背壓波形；延伸練習留待下次。

### 步驟 1：前次回歸

在解壓後的 `zynq_lesson02` 目錄執行：

```bash
cd previous
iverilog -g2012 -s tb_axi_lite_regs -o sim.vvp axi_lite_regs.v tb_axi_lite_regs.v
vvp sim.vvp
cd ..
```

舊版 STATUS 固定回傳 1；新版 STATUS 有真實 busy/done，reset 值改為 0。不要把舊版的固定 ready 解讀為新版 busy。

### 步驟 2：建立控制與資料路徑的觀念

Testbench 中的 AXI4-Lite tasks 扮演「PS 發出 MMIO 讀寫」的功能角色，並不是 ARM 指令模擬。Stream source/sink 扮演未來 DMA 的兩端；本課還沒有 DMA、AXI memory-mapped 資料介面或 DDR 模型。

| byte offset | 名稱 | 行為 |
|---|---|---|
| 0x00 | CONTROL | WSTRB[0]=1 且寫入 bit0=1，產生一個 start pulse；讀回為上次寫入值，非自動清除 |
| 0x04 | STATUS | bit0=busy，bit1=done；reset=0；唯讀 |
| 0x08 | BIAS（前次 DATA） | 32-bit RW；支援 byte strobe；start 被接受時鎖存 |
| 0x0C | SUM | 已完成輸出握手的 y 總和；32-bit 唯讀；start 清零 |

軟體順序：確認 idle → 寫 BIAS → 寫 CONTROL=1 → 傳送一個 packet → 等 STATUS=2 → 讀 SUM。

設計規則：busy 期間的 start 會忽略；done 保持到下一次接受 start 或 reset；沒有收到 TLAST 就不會 done。start 與最後一筆輸出恰好同週期時仍依舊 busy 忽略，請等 idle 再啟動。正在處理的 packet 使用鎖存的 bias，後續 BIAS 寫入只影響下次 packet。

### 步驟 3：讀 RTL

`rtl/axi_lite_regs_accel.v` 延續前次的暫存器介面；`rtl/axis_add.v` 計算：

```text
y = (x + latched_bias) modulo 2^32
SUM = 所有已被下游接收的 y 相加，取低 32 bit
```

資料在時脈上升緣的 `TVALID && TREADY` 才被傳輸。送端不能等 READY 才提出 VALID；若 VALID=1、READY=0，送端必須保持 VALID 與資料、TLAST，直到握手。參見 Arm AXI-Stream 規格：https://documentation-service.arm.com/static/64819f1516f0f201aa6b963c

本核心有一個輸出暫存槽：槽空或下游本週期會取走資料時，才能再收一筆。輸入 TLAST 被收下後禁止收下一個 packet；只有輸出 TLAST 真正握手才設定 done。這能避免下游停住最後一筆時，軟體過早看見完成。

所有資料都是完整 32-bit word，省略 TKEEP/TUSER；支援 TLAST、單一 clock、同步低有效 reset。加法與總和皆為無號 modulo 運算，沒有飽和或溢位旗標。

### 步驟 4：跑整合模擬

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run.ps1
python .\check_results.py .\build\results.csv
gtkwave .\build\wave.vcd .\axi_stream_accel.gtkw
```

若偏好 XSim，在已設定 Vivado 環境的 shell 執行：

```bash
vivado -mode batch -source run_xsim.tcl
python3 check_results.py build_xsim/results.csv
```

Windows 可以在 Vivado Tcl Console 切換到本目錄後 `source run_xsim.tcl`。不要同時執行兩份模擬去寫同一個輸出目錄。

### 步驟 5：驗證與預期結果

| 測試 | x | bias | y | SUM |
|---|---|---|---|---|
| 下游反覆背壓 | 0..7 | 10 | 10..17 | 108 / 0x6C |
| 重啟、輸入插入空拍 | 10..13 | 1 | 11..14 | 50 / 0x32 |
| 單筆 packet、溢位 | 0xFFFFFFFF | 1 | 0 | 0 |
| 中途 reset 後重新啟動 | 0..1 | 3 | 3..4 | 7 |

另有中途 reset 測試：保留一筆尚未輸出的資料後 reset，檢查 pending output、busy、done、sum 都被清除。這筆被中止資料不應出現在 results.csv。

最後應看到：

```text
ALL TESTS PASSED
PYTHON CHECK PASSED: 15 output beats
```

TB scoreboard 檢查輸出內容、順序、筆數、TLAST、背壓期間 payload 穩定及 timeout；Python 再用獨立公式比對實際 RTL 輸出的 CSV。`evidence/` 保存本次跑出的 log、CSV 和 VCD，執行練習會另外產生你自己的 build 輸出。

波形加入：clk、rstn、start、busy、done、bias_cfg、s_valid/s_ready/s_data/s_last、m_valid/m_ready/m_data/m_last、sum。

觀察並回答：

1. m_ready 拉低後，哪一拍 s_ready 才拉低？為何一個空槽還能接收一筆？
2. m_valid=1 且 m_ready=0 時，m_data/m_last 是否保持？
3. 最後一筆 s_last 已握手但 m_ready=0 時，done 是否仍為 0？
4. sum 為何只在輸出握手增加？模擬波形中 NBA 更新後才看得到新值。

### 步驟 6：做一次實際修改

把第一個 run_frame 的 bias 10 改成 20，SUM 108 改成 188；同時更新 Python frames 第一筆 bias。先預測 y=20..27，再重跑。故意只改一側一次，確認 checker 會報錯；最後恢復一致並通過。

## 延伸挑戰（選一項）

1. 改寫送端 task，連續多拍保持 TVALID，握手後直接換下一筆；下游一直 READY。以週期計數量測 steady-state throughput，目標一拍一筆。現有送端含空拍，因此本課結果不是峰值吞吐量證明。
2. 在 busy 期間修改 BIAS，確認當前 packet 使用舊 bias、下個 packet 使用新 bias。
3. 對 AW-before-W、W-before-AW，以及 BREADY/RREADY 長時間為 0 增加測試。原有 AXI4-Lite TB 主要讓 AW/W 同時抵達，本課未補齊其協定角落案例。
4. 增加 timeout/error 狀態處理遺失 TLAST，先定義錯誤後要不要丟棄 buffered output。

## 驗證範圍與限制

本次實際通過 Icarus 12.0 RTL 行為模擬、前次回歸與 Python 結果比對。沒有執行 XSim、合成、實作、STA、AXI VIP 全面協定檢查，也沒有板上驗證。TB 直接連接兩個 RTL module；尚未包成可匯入 Vivado Block Design 的完整 IP。

保留前次簡化政策：未映射位址讀 0、寫忽略且回 OKAY；STATUS/SUM 的寫入忽略。未涵蓋所有 AXI4-Lite 交錯、非法存取與 reset 中途交易。不得描述為完整 AXI compliance certification。

## 後續週末課程路線

| 課程 | 作品增量 | 無板子時可做的驗證 |
|---|---|---|
| 01（前次教材） | AXI4-Lite 暫存器 | register directed tests |
| 02（本次） | start/busy/done + AXI4-Stream 加偏移值 | RTL、背壓、TLAST、Python reference |
| 03 | 串流 FIFO 與連續傳輸、AXI4-Lite 角落案例 | randomized stalls、吞吐週期、協定檢查 |
| 04 | DMA 概念、memory/descriptor 行為模型 | 模擬 memory→stream→accelerator→memory；明確標註不是 AMD AXI DMA IP |
| 05 | PS/PL 通訊、實際 AXI DMA IP 模擬（依工具環境） | AXI VIP 或 BFM + 記憶體模型；不把模型當真 DDR |
| 06 | Embedded Linux/QEMU、cross compile、device tree | 以 Zynq-7000 為預設軟體學習目標；啟動 Linux 與跑程式，另建 mock device；不自動連接自訂 RTL |
| 07 | Linux 控制加速器的軟硬體介面 | mock backend 或明確架設 QEMU/SystemC/RTL co-simulation |
| 08 | 完整展示、測試矩陣與效能報告 | 模擬週期/模型吞吐量；不宣稱實機加速比 |

真正 AXI DMA 的 MM2S 是 memory-mapped→stream，S2MM 是 stream→memory-mapped；本課的 TB source/sink 不具備這些 memory-mapped 交易。
AMD 參考：https://docs.amd.com/r/en-US/pg021_axi_dma/Core-Overview

QEMU 主要執行 PS 軟體。要把它連到自訂 PL 模型，需要額外 co-simulation 架構與版本相容性處理，不是一般 QEMU 啟動就會模擬 Verilog。
AMD 說明：https://xilinx-wiki.atlassian.net/wiki/spaces/A/pages/862421112

需實體硬體才能驗證：板上 boot、真實 DDR/cache coherency、DMA 實體 buffer/cache 維護效果、中斷實際延遲、時脈/重置與 IO、ILA、功耗與實機效能。合成/STA 本身可離線做，但無法取代實機驗證。

## 下次銜接紀錄

教材狀態：Lesson 02 已產出並由作者環境模擬通過。學員狀態：待你執行確認。
下次預設從 Lesson 03 開始前，確認你自己的兩行 PASS、第一段背壓波形，以及對 done 時機的解釋；若未通過，先排除錯誤再前進。請保留你的 log 與修改版程式作為進度證據。
