// boardtest.v - a first test of the ULX3S (17/12/2026): the 25 MHz clock and a PLL (50 MHz), the USB serial
// port at 115200 through our own opc7_uart, the LEDs and the buttons. Loaded into the FPGA's SRAM only.
//   A banner is sent at reset (BTN0) and for each Return; it ends with the buttons' state in hex, bit n for
//   btn[n] (btn[0] is the reset button, low when pressed, so 01 is none). Any other character is echoed.
//   LEDs: 0-5 count at about 3 Hz, 6 lights while a button (1-6) is held, 7 is the PLL's lock.
// The ESP32 is held in reset: it shares the SD card's pins.
module top (
  input clk, input [6:0] btn, input rx, output tx, output [7:0] led, output wifi_en);
  assign wifi_en = 1'b0;
  wire c50, locked, fb;
  (* FREQUENCY_PIN_CLKI="25", FREQUENCY_PIN_CLKOP="50", ICP_CURRENT="12", LPF_RESISTOR="8", MFG_ENABLE_FILTEROPAMP="1", MFG_GMCREF_SEL="2" *)
  EHXPLLL #(
    .PLLRST_ENA("DISABLED"), .INTFB_WAKE("DISABLED"), .STDBY_ENABLE("DISABLED"), .DPHASE_SOURCE("DISABLED"),
    .OUTDIVIDER_MUXA("DIVA"), .OUTDIVIDER_MUXB("DIVB"), .OUTDIVIDER_MUXC("DIVC"), .OUTDIVIDER_MUXD("DIVD"),
    .CLKI_DIV(1), .CLKFB_DIV(2), .CLKOP_ENABLE("ENABLED"), .CLKOP_DIV(12), .CLKOP_CPHASE(5), .CLKOP_FPHASE(0),
    .FEEDBK_PATH("CLKOP")
  ) pll (.RST(1'b0), .STDBY(1'b0), .CLKI(clk), .CLKOP(c50), .CLKFB(c50), .CLKINTFB(), .PHASESEL0(1'b0),
    .PHASESEL1(1'b0), .PHASEDIR(1'b1), .PHASESTEP(1'b1), .PHASELOADREG(1'b1), .PLLWAKESYNC(1'b0),
    .ENCLKOP(1'b0), .LOCK(locked));

  reg [7:0] rs = 0;                            // reset for a few clocks after the lock, or while BTN0 is held
  wire rst = !rs[7];
  always @(posedge c50) rs <= (!locked || !btn[0]) ? 8'd0 : {rs[6:0], 1'b1};
  reg [6:0] b0 = 1, b = 1;
  always @(posedge c50) {b, b0} <= {b0, btn};
  reg [29:0] n = 0;
  always @(posedge c50) n <= rst ? 30'd0 : n + 30'd1;
  assign led = {locked, |b[6:1], n[29:24]};

  localparam LEN = 45;
  wire [8*LEN-1:0] msg = {8'd13, 8'd10, "OPC7 ULX3S board test, 50 MHz PLL, buttons "};
  function [7:0] hex(input [3:0] d); hex = d < 10 ? 8'h30 + d : 8'h37 + d; endfunction
  reg [5:0] i = 0;                             // the banner's next character; 63 = not sending
  wire [31:0] rd;
  wire ready, room;
  wire send = i != 63;
  wire take = !send && ready && room;
  wire [7:0] ch = i < LEN ? msg[8*(LEN-1-i) +: 8] : i == LEN ? hex({1'b0, b[6:4]}) : i == LEN+1 ? hex(b[3:0]) :
                  i == LEN+2 ? 8'd13 : 8'd10;
  always @(posedge c50)
    if (rst) i <= 0;
    else if (send) begin if (room) i <= i == LEN+3 ? 6'd63 : i + 6'd1; end
    else if (take && rd[7:0] == 13) i <= 0;
  opc7_uart #(.DIV(434)) uart (.clk(c50), .rst(rst), .rd(take), .wr((send && room) || (take && rd[7:0] != 13)),
    .a(1'b1), .wdata(send ? ch : rd[7:0]), .rdata(rd), .rx(rx), .tx(tx), .rx_ready(ready), .tx_room(room));
endmodule
