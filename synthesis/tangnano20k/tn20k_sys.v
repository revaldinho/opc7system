// tn20k_sys.v - the OPC7 system (opc7hsys.v) on the Tang Nano 20K: 27 MHz in, CLK_KHZ from the PLL
// (the SDRAM at CLK_KHZ / RATIO, capturing read data CAP_T cycles after a READ: all set by build_sys.sh,
// by default 72 MHz and 36),
// UART on the onboard USB serial bridge (115200 baud), the RAM in the in-package SDRAM (1M words; its
// pins are the GW2AR-18's internal ones, known to the tools by these port names), or with BRAM_ONLY
// defined, 16K words of block RAM as before (22/11/2026). Reset is a power-on
// reset released after the PLL locks, and button S1 resets the system while held. The button's level
// is sampled during the power-on reset and a press is any change from it, so its polarity does not
// matter. The RAM keeps what the program left in it, not the loaded image. LEDs (active low): LED5
// lit when the CPU has halted, LEDs 0-4 GPIO output bits 0-4. With VIDEO 1 the display (opc7_video.v)
// drives a VGA connector through five pins (a Pmod VGA with each colour's bits tied): VMODE 1, 1024 x 768,
// its pixel clock 64.8 MHz from the second PLL; VMODE 0, 800 x 600, the system clock and an enable one
// cycle in two (36 MHz at 72); VMODE 3 (a trial, 13/12/2026), 720 x 400 at 70 Hz, 28.35 MHz from the
// second PLL's divided output. Built by build_sys.sh with the
// program's rom.hex and ram.hex in the working directory.
module tn20k_sys #(parameter CLK_KHZ = 54000, RATIO = 1, CAP_T = 3 * RATIO, PLL_IDIV = 0, PLL_FBDIV = 1, PLL_ODIV = 16, VIDEO = 0, VMODE = 1) (input clk27, input btn, input uart_rx, output uart_tx, output [5:0] led,
`ifdef VIDEO_PINS
  output vga_r, output vga_g, output vga_b, output vga_hs, output vga_vs,
`endif
  inout ps2_clk, inout ps2_dat,
  output sd_sck, output sd_mosi, input sd_miso, output sd_cs_n,     // the TF slot in SPI mode (tn20k_sys.cst)
  output O_sdram_clk, output O_sdram_cke, output O_sdram_cs_n, output O_sdram_cas_n, output O_sdram_ras_n,
  output O_sdram_wen_n, output [3:0] O_sdram_dqm, output [10:0] O_sdram_addr, output [1:0] O_sdram_ba,
  inout [31:0] IO_sdram_dq);
`ifdef BRAM_ONLY
  localparam SDRAM = 0;
`else
  localparam SDRAM = 1;
`endif
  wire clk, locked;
  tn20k_pll #(.IDIV_SEL(PLL_IDIV), .FBDIV_SEL(PLL_FBDIV), .ODIV_SEL(PLL_ODIV)) pll(.clock_in(clk27), .clock_out(clk), .locked(locked));
  localparam UART_DIV = (CLK_KHZ * 10 + 576) / 1152;      // 115200 baud, rounded
  reg [7:0] por = 8'h0;
  reg [1:0] btn_s = 2'b0;                 // the button, synchronised
  reg btn_idle = 1'b0;                    // its level when not pressed
  wire pressed = btn_s[1] != btn_idle;
  wire rst_n = &por;
  always @(posedge clk) begin
    btn_s <= {btn_s[0], btn};
    if (!rst_n) btn_idle <= btn_s[1];
    if (!locked || (rst_n && pressed)) por <= 8'h0; else if (!rst_n) por <= por + 8'h1;
  end
  // the display's clock
  wire pclk, pce, v_r, v_g, v_b, v_hs, v_vs;
  generate if (VIDEO && VMODE == 3) begin : vid_pll3
    // 28.35 MHz = 27 x 42 / 5 / 8, for the 28.322 MHz of 720 x 400 at 70 Hz (CLKOUT 226.8, VCO 907.2 MHz)
    tn20k_pll #(.IDIV_SEL(4), .FBDIV_SEL(41), .ODIV_SEL(4), .SDIV(8)) pll(.clock_in(clk27), .clock_out(), .clock_outd(pclk), .locked());
    assign pce = 1'b1;
  end else if (VIDEO && VMODE) begin : vid_pll
    // 64.8 MHz = 27 x 12 / 5, for the 65 MHz of 1024 x 768 at 60 Hz (VCO 518.4 MHz)
    tn20k_pll #(.IDIV_SEL(4), .FBDIV_SEL(11), .ODIV_SEL(8)) pll(.clock_in(clk27), .clock_out(pclk), .locked());
    assign pce = 1'b1;
  end else begin : vid_sys
    reg half = 1'b0;
    always @(posedge clk) half <= !half;
    assign {pclk, pce} = {clk, half};
  end endgenerate
`ifdef VIDEO_PINS
  assign {vga_r, vga_g, vga_b, vga_hs, vga_vs} = {v_r, v_g, v_b, v_hs, v_vs};
`endif
  wire [31:0] gpio_out, gpio_oe;
  wire halted;
  // the PS/2 keyboard's lines: open collector, pulled up (tn20k_sys.cst), driven only low
  wire ps2_clk_oe, ps2_dat_oe;
  assign ps2_clk = ps2_clk_oe ? 1'b0 : 1'bz;
  assign ps2_dat = ps2_dat_oe ? 1'b0 : 1'bz;
  opc7hsys #(.RAM_AW(14), .ROM_FILE("rom.hex"), .RAM_FILE("ram.hex"), .UART_DIV(UART_DIV), .SDRAM(SDRAM),
             .CLK_KHZ(CLK_KHZ), .SDRAM_RATIO(RATIO), .SDRAM_CAP_T(CAP_T), .VIDEO(VIDEO), .VMODE(VMODE)) sys(
    .clk(clk), .rst_n(rst_n), .uart_rx(uart_rx), .uart_tx(uart_tx),
    .gpio_in(32'h0), .gpio_out(gpio_out), .gpio_oe(gpio_oe), .int2_n(1'b1), .halted(halted),   // (int_b[1]: no source yet)
    .pclk(pclk), .pce(pce), .vid_r(v_r), .vid_g(v_g), .vid_b(v_b), .vid_hs(v_hs), .vid_vs(v_vs),
    .ps2_clk(ps2_clk), .ps2_dat(ps2_dat), .ps2_clk_oe(ps2_clk_oe), .ps2_dat_oe(ps2_dat_oe),
    .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_miso(sd_miso), .sd_cs_n(sd_cs_n),
    .sdram_clk(O_sdram_clk), .sdram_cke(O_sdram_cke), .sdram_cs_n(O_sdram_cs_n), .sdram_ras_n(O_sdram_ras_n),
    .sdram_cas_n(O_sdram_cas_n), .sdram_we_n(O_sdram_wen_n), .sdram_addr(O_sdram_addr), .sdram_ba(O_sdram_ba),
    .sdram_dqm(O_sdram_dqm), .sdram_dq(IO_sdram_dq));
  assign led = ~{halted, gpio_out[4:0]};
endmodule
