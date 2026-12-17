// sdram_test_tb.v - sdram_test_core.v with the SDRAM model (../../../system/hardware/sdram_model.v), N_WORDS
// words and a fast UART; prints what the UART sends, and the model's error count, after +passes reports
`timescale 1ns / 1ps
module sdram_test_tb;
  parameter N = 4096, DIV = 8, RATIO = 1, CAP_T = 3 * RATIO, SCLK_PH = RATIO, BURST = 0, DQW = 32, AW = DQW == 16 ? 13 : 11, REF_NS = DQW == 16 ? 7000 : 13000, CAP_NEG = 0, KHZ = 54000;
  parameter real T_CLK = 4.0;
  reg clk = 0, rst_n = 0;
  always #(500000.0 / KHZ / RATIO) clk = !clk;             // 54 MHz, or 108 with RATIO 2: the SDRAM at 54
  wire tx, sclk, cke, cs_n, ras_n, cas_n, we_n;
  wire [AW-1:0] addr; wire [1:0] ba; wire [DQW/8-1:0] dqm; wire [DQW-1:0] dq; wire [5:0] leds;
  sdram_test_core #(.N_WORDS(N), .DIV(DIV), .CLK_KHZ(KHZ * RATIO), .RATIO(RATIO), .CAP_T(CAP_T),
                    .SCLK_PH(SCLK_PH), .BURST(BURST), .DQW(DQW), .AW(AW), .REF_NS(REF_NS), .CAP_NEG(CAP_NEG)) core(.clk(clk), .rst_n(rst_n), .tx(tx), .leds(leds),
    .sdram_clk(sclk), .sdram_cke(cke), .sdram_cs_n(cs_n), .sdram_ras_n(ras_n), .sdram_cas_n(cas_n),
    .sdram_we_n(we_n), .sdram_addr(addr), .sdram_ba(ba), .sdram_dqm(dqm), .sdram_dq(dq));
  sdram_model #(.T_CLK(T_CLK), .DQW(DQW), .AW(AW), .T_REFI(DQW == 16 ? 7810 : 15600)) model(.clk(sclk), .cke(cke), .cs_n(cs_n), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n),
    .addr(addr), .ba(ba), .dqm(dqm), .dq(dq));
  integer passes = 2, lines = 0, b;
  reg [7:0] c;
  initial begin
    if (!$value$plusargs("passes=%d", passes)) passes = 2;
    repeat (10) @(posedge clk); rst_n = 1;
  end
  always begin                                    // the UART: sample each bit in its middle
    @(negedge tx);
    repeat (DIV / 2) @(posedge clk);
    for (b = 0; b < 8; b = b + 1) begin repeat (DIV) @(posedge clk); c[b] = tx; end
    repeat (DIV) @(posedge clk);
    if (c != 8'h0D) $write("%c", c);
    if (c == 8'h0A) begin
      lines = lines + 1;
      if (lines > passes) begin $display("sdram_test_tb: model errors %0d", model.errors); $finish; end
    end
  end
endmodule
