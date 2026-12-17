// ulx3s_sdram_test.v - the SDRAM bring-up test (../../tangnano20k/sdram_test/sdram_test_core.v, which says what it
// reports) on the ULX3S's W9825G6KH-6, 16 bits wide: 2M words (8 MB) of its 32 MB. BTN0 (PWR) restarts
// it. LEDs: 0 pass parity, 1 an error, 2 writing, 3 reading, 5 SDRAM ready. Built by build.sh.
module ulx3s_sdram_test #(parameter CLK_KHZ = 50000, CAP_T = 3, CAP_NEG = 0, BURST = 0, PLL_CLKI = 1, PLL_FB = 2, PLL_OP = 12) (
  input clk25, input btn0_n, output uart_tx, output [7:0] led, output wifi_en,
  output sdram_clk, output sdram_cke, output sdram_cs_n, output sdram_ras_n, output sdram_cas_n,
  output sdram_we_n, output [12:0] sdram_addr, output [1:0] sdram_ba, output [1:0] sdram_dqm, inout [15:0] sdram_dq);
  assign wifi_en = 1'b0;
  wire clk, locked;
  ulx3s_pll #(.CLKI(PLL_CLKI), .FB(PLL_FB), .OP(PLL_OP)) pll(.clk25(clk25), .clk(clk), .locked(locked));
  reg [7:0] por = 8'h0;
  reg [1:0] ok = 2'b0;
  always @(posedge clk) begin
    ok <= {ok[0], locked && btn0_n};
    if (!ok[1]) por <= 8'h0; else if (!(&por)) por <= por + 8'h1;
  end
  assign led[7:6] = 2'b0;
  sdram_test_core #(.DIV((CLK_KHZ * 10 + 576) / 1152), .CLK_KHZ(CLK_KHZ), .RATIO(1), .CAP_T(CAP_T), .CAP_NEG(CAP_NEG),
                    .BURST(BURST), .DQW(16), .AW(13), .REF_NS(7000)) core(.clk(clk), .rst_n(&por), .tx(uart_tx), .leds(led[5:0]),
    .sdram_clk(sdram_clk), .sdram_cke(sdram_cke), .sdram_cs_n(sdram_cs_n), .sdram_ras_n(sdram_ras_n),
    .sdram_cas_n(sdram_cas_n), .sdram_we_n(sdram_we_n), .sdram_addr(sdram_addr), .sdram_ba(sdram_ba),
    .sdram_dqm(sdram_dqm), .sdram_dq(sdram_dq));
endmodule
