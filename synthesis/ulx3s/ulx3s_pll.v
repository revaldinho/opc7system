// ulx3s_pll.v - a clock from the ULX3S's 25 MHz oscillator: 25 x FB / CLKI MHz; the VCO, that x OP, must be within
// 400-800 MHz (the dividers as ecppll gives them). With OS set, clk2 is a second clock, the VCO / OS.
module ulx3s_pll #(parameter CLKI = 1, FB = 2, OP = 12, OS = 0) (input clk25, output clk, output clk2, output locked);
  (* FREQUENCY_PIN_CLKI="25", ICP_CURRENT="12", LPF_RESISTOR="8", MFG_ENABLE_FILTEROPAMP="1", MFG_GMCREF_SEL="2" *)
  EHXPLLL #(
    .PLLRST_ENA("DISABLED"), .INTFB_WAKE("DISABLED"), .STDBY_ENABLE("DISABLED"), .DPHASE_SOURCE("DISABLED"),
    .OUTDIVIDER_MUXA("DIVA"), .OUTDIVIDER_MUXB("DIVB"), .OUTDIVIDER_MUXC("DIVC"), .OUTDIVIDER_MUXD("DIVD"),
    .CLKI_DIV(CLKI), .CLKFB_DIV(FB), .CLKOP_ENABLE("ENABLED"), .CLKOP_DIV(OP),
    .CLKOP_CPHASE(OP / 2 - 1), .CLKOP_FPHASE(0), .CLKOS_ENABLE(OS ? "ENABLED" : "DISABLED"), .CLKOS_DIV(OS ? OS : 1),
    .CLKOS_CPHASE(OS ? OS / 2 - 1 : 0), .CLKOS_FPHASE(0), .FEEDBK_PATH("CLKOP")
  ) pll (.RST(1'b0), .STDBY(1'b0), .CLKI(clk25), .CLKOP(clk), .CLKOS(clk2), .CLKFB(clk), .CLKINTFB(), .PHASESEL0(1'b0),
    .PHASESEL1(1'b0), .PHASEDIR(1'b1), .PHASESTEP(1'b1), .PHASELOADREG(1'b1), .PLLWAKESYNC(1'b0),
    .ENCLKOP(1'b0), .LOCK(locked));
endmodule
