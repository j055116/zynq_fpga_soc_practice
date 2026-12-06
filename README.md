# zynq_fpga_soc_practice

> **聲明：** 本專案內容由 AI 產生，僅供個人學習與參考。內容可能存在錯誤或疏漏，歡迎指正與交流。
>
> **Disclaimer:** The content in this project is AI-generated and intended solely for personal learning and reference. It may contain errors or omissions. Corrections and feedback are welcome.

Zynq / FPGA / SoC 練習專案。

A practice repository for Zynq, FPGA, and SoC development.

## Lessons

- [Lesson 01 — AXI4-Lite Register Slave](lesson01/README.md)
- [Lesson 01 互動動畫 / Interactive Waveform Explorer](lesson01/waveform_explorer.html)
- [Lesson 02 — AXI4-Lite 控制 AXI4-Stream 加速器 / AXI4-Lite-Controlled AXI4-Stream Accelerator](lesson02/README.md)
  - [RTL 與 testbench 導覽 / RTL and Testbench Guide (HTML)](lesson02/README.html)
  - [AXI4-Lite 與 AXI4-Stream 入門 / Interface Primer (HTML)](lesson02/axi_interfaces.html)
  - [國語教學影片 / Mandarin Tutorial Video (MP4)](lesson02/lesson02_axi_tutorial_zh-TW_natural.mp4)
- [Lesson 03 — AXI4-Stream 加一模擬 / Increment Simulation (HTML)](lesson03/README.html)
  - [國語教學影片 / Mandarin Tutorial Video (MP4)](lesson03/lesson03_axis_increment_zh-TW.mp4)
- [Lesson 04 — AXI4-Stream FIFO 模擬 (HTML)](lesson04/README.html)
  - [國語教學影片 / Mandarin Tutorial Video (MP4)](lesson04/lesson04_axis_fifo_zh-TW.mp4)

## 執行 Lesson 01 / Run Lesson 01

在儲存庫根目錄開啟 PowerShell：

Open PowerShell in the repository root:

```powershell
cd lesson01
iverilog -g2012 -s tb_axi_lite_regs -o sim.vvp axi_lite_regs.v tb_axi_lite_regs.v
vvp sim.vvp
```

只有編譯成功後才執行模擬。波形與模擬執行檔由本機產生，不納入版本控制。

Run the simulation only after compilation succeeds. Waveforms and simulation executables are generated locally and are excluded from version control.

## 執行 Lesson 02 / Run Lesson 02

透過 AXI4-Lite 設定 `BIAS` 並啟動加速器，再用 AXI4-Stream 傳送資料。整合 testbench 驗證背壓、封包結尾 `TLAST` 和輸出總和。無需 FPGA 開發板。

Configure `BIAS` and start the accelerator over AXI4-Lite, then send data over AXI4-Stream. The integration testbench checks backpressure, the `TLAST` packet boundary, and the output sum. No FPGA board is required.

在儲存庫根目錄以 PowerShell 執行。需要 Icarus Verilog 與 Python 3。

Run from the repository root in PowerShell with Icarus Verilog and Python 3 installed.

```powershell
& .\lesson02\run.ps1
python .\lesson02\check_results.py .\lesson02\build\results.csv
```

第一組測試以 `BIAS = 10` 將輸入 `0～7` 轉為 `10～17`，總和為 `108`（`0x6C`）。成功時會看到 `ALL TESTS PASSED` 與 `PYTHON CHECK PASSED: 15 output beats`。

The first test uses `BIAS = 10` to transform inputs `0–7` into `10–17`, with a sum of `108` (`0x6C`). A successful run prints `ALL TESTS PASSED` and `PYTHON CHECK PASSED: 15 output beats`.

若已安裝 GTKWave，可從儲存庫根目錄執行以下指令，載入波形及訊號配置。

With GTKWave installed, run the following from the repository root to load the waveform and saved signal layout.

```powershell
gtkwave .\lesson02\build\wave.vcd .\lesson02\axi_stream_accel.gtkw
```

## 專案技能 / Project Skills

`.agents/skills/` 放置儲存庫共用的 Codex skills。

`.agents/skills/` contains shared Codex skills for this repository.
