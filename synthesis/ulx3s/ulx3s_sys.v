// ulx3s_sys.v - the OPC7 system (opc7hsys.v) on the ULX3S (LFE5U-85F, v3.0.8; 17/12/2026): its main memory the
// low 1M words of the board's SDRAM (a W9825G6KH-6, 16 bits wide, at the CPU's clock, read data captured 2.5
// cycles after a READ: sdram_test) behind the caches, or with BRAM_ONLY defined, 64K words of block RAM
// (2**RAM_AW, repeated through the address space). 25 MHz in, CLK_KHZ from the PLL (build_sys.sh sets
// the dividers); the UART on the USB serial port (115200 baud). Reset is a power-on reset released after the
// PLL locks, and BTN0 (PWR) while held. LEDs (active high): 7 the CPU has halted, 0-6 GPIO output bits 0-6;
// the buttons 1-6 are GPIO input bits 0-5; GPIO bits 28 and 29 are the calendar clock's I2C SCL and SDA (30/12/2026). The ESP32 is held in reset, as it shares the SD card's pins. The card
// is connected only with SD_CARD defined: the ROM boots CLI.BIN from a card at power-on, and the CLI needs
// more than 64K words. The display is the colour one (opc7_video_col.v, VIDEO 2; 22/12/2026), on header J1 to a
// Pmod VGA (doc/wiring-ulx3s.md): 12 bits of colour and the syncs. Its pixel clock is 65 MHz (1024 x 768) or
// 28.26 MHz (720 x 400), both from a second PLL (VCO 650 MHz / 10 or / 23), chosen by the display's sig through the
// ECP5's glitch-free clock switch (DCSC). PS/2 is on J1 too (pins 13 and 14). Built by build_sys.sh with the program's rom.hex, iorom.hex
// and ram.hex in the working directory. Both caches' tags are in block RAM (IC_TAGL, DC_TAGL 0;
// 18/12/2026): since the caches' waits only gate register enables, they reach 60 MHz with the SD card (a median of
// 60.4 over 16 seeds, the best 62.3) where tags in distributed RAM (1) don't (57.4 the best of 32). The caches
// are 8K words each (IC_AW, DC_AW 13, 19/12/2026): 3.5% fewer cycles than 4K (the data cache's conflicts),
// ClockSP5 122.1 against 114.2, and no slower.
module ulx3s_sys #(parameter IC_AW = 13, DC_AW = 13, IC_TAGL = 0, DC_TAGL = 0, CLK_KHZ = 60000, RAM_AW = 16, PLL_CLKI = 5, PLL_FB = 12, PLL_OP = 10) (
  input clk25, input [6:0] btn, input uart_rx, output uart_tx, output [7:0] led, output wifi_en,
  output sd_sck, output sd_mosi, input sd_miso, output sd_cs_n,
  output [3:0] vga_r, output [3:0] vga_g, output [3:0] vga_b, output vga_hs, output vga_vs, inout ps2_clk, inout ps2_dat,
  inout gpdi_scl, inout gpdi_sda,                       // the calendar clock's I2C (MCP7940N), shared with GPDI's DDC
  output sdram_clk, output sdram_cke, output sdram_cs_n, output sdram_ras_n, output sdram_cas_n,
  output sdram_we_n, output [12:0] sdram_addr, output [1:0] sdram_ba, output [1:0] sdram_dqm, inout [15:0] sdram_dq);
  assign wifi_en = 1'b0;
  wire clk, locked;
  ulx3s_pll #(.CLKI(PLL_CLKI), .FB(PLL_FB), .OP(PLL_OP)) pll(.clk25(clk25), .clk(clk), .locked(locked));
  localparam UART_DIV = (CLK_KHZ * 10 + 576) / 1152;      // 115200 baud, rounded
  reg [7:0] por = 8'h0;
  reg [1:0] lock_s = 2'b0, btn0_s = 2'b11;
  wire rst_n = &por;
  always @(posedge clk) begin
    {lock_s, btn0_s} <= {lock_s[0], locked, btn0_s[0], btn[0]};
    if (!lock_s[1] || !btn0_s[1]) por <= 8'h0; else if (!rst_n) por <= por + 8'h1;
  end
  wire        pclk, p65, p28, v_sig;      // 65 MHz = 25 x 13 / 5, and 28.26 = 650 / 23
  ulx3s_pll #(.CLKI(5), .FB(13), .OP(10), .OS(23)) vpll(.clk25(clk25), .clk(p65), .clk2(p28), .locked());
  DCSC #(.DCSMODE("POS")) vmux(.CLK0(p65), .CLK1(p28), .SEL0(!v_sig), .SEL1(v_sig), .MODESEL(1'b0), .DCSOUT(pclk));
  wire [11:0] v_rgb;
  wire        v_hs, v_vs;
  assign {vga_r, vga_g, vga_b, vga_hs, vga_vs} = {v_rgb, v_hs, v_vs};
  wire        ps2_clk_oe, ps2_dat_oe;
  assign ps2_clk = ps2_clk_oe ? 1'b0 : 1'bz;
  assign ps2_dat = ps2_dat_oe ? 1'b0 : 1'bz;
  wire [31:0] gpio_out, gpio_oe;
  assign gpdi_scl = gpio_oe[28] ? 1'b0 : 1'bz;           // the clock's I2C: GPIO bits 28 SCL, 29 SDA, open drain
  assign gpdi_sda = gpio_oe[29] ? 1'b0 : 1'bz;           // (a direction bit set pulls the line low; devices.b)
  wire        halted, sck, mosi, cs_n;
  assign led = {halted, gpio_out[6:0]};
`ifdef SD_CARD
  assign {sd_sck, sd_mosi, sd_cs_n} = {sck, mosi, cs_n};
  wire        miso = sd_miso;
`else
  assign {sd_sck, sd_mosi, sd_cs_n} = 3'b011;             // not selected, its clock still
  wire        miso = 1'b1;                                // (as with no card)
`endif
`ifdef BRAM_ONLY
  localparam SDRAM = 0;
`else
  localparam SDRAM = 1;
`endif
  opc7hsys #(.RAM_AW(RAM_AW), .ROM_FILE("rom.hex"), .RAM_FILE("ram.hex"), .IOROM_FILE("iorom.hex"),
             .UART_DIV(UART_DIV), .SDRAM(SDRAM), .IC_AW(IC_AW), .DC_AW(DC_AW), .IC_TAG_LUTRAM(IC_TAGL), .DC_TAG_LUTRAM(DC_TAGL), .SDRAM_RATIO(1), .SDRAM_CAP_T(3), .SDRAM_CAP_NEG(1),
             .SDRAM_DQW(16), .SDRAM_AW(13), .SDRAM_REF_NS(7000), .WB_DEPTH(8), .CLK_KHZ(CLK_KHZ), .VIDEO(2), .VMODE(1)) sys(
    .clk(clk), .rst_n(rst_n), .uart_rx(uart_rx), .uart_tx(uart_tx),
    .gpio_in({2'b0, gpdi_sda, gpdi_scl, 22'h0, btn[6:1]}), .gpio_out(gpio_out), .gpio_oe(gpio_oe), .int2_n(1'b1), .halted(halted),
    .pclk(pclk), .pce(1'b1), .vid_r(), .vid_g(), .vid_b(), .vid_hs(v_hs), .vid_vs(v_vs), .vid_rgb(v_rgb), .vid_sig(v_sig),
    .ps2_clk(ps2_clk), .ps2_dat(ps2_dat), .ps2_clk_oe(ps2_clk_oe), .ps2_dat_oe(ps2_dat_oe),
    .sd_sck(sck), .sd_mosi(mosi), .sd_miso(miso), .sd_cs_n(cs_n),
    .sdram_clk(sdram_clk), .sdram_cke(sdram_cke), .sdram_cs_n(sdram_cs_n), .sdram_ras_n(sdram_ras_n),
    .sdram_cas_n(sdram_cas_n), .sdram_we_n(sdram_we_n), .sdram_addr(sdram_addr), .sdram_ba(sdram_ba),
    .sdram_dqm(sdram_dqm), .sdram_dq(sdram_dq));
endmodule
