// opc7_spi.v - SPI master for the OPC7 system's SD card (03/12/2026; ../../doc/storage.md). Mode 0: the
// clock idles low, MOSI changes on its falling edge (and before the first rising one), the card
// samples it on the rising edge; most significant bit first. MOSI idles high, as SD cards need between commands.
// Two registers (a = I/O address bit 0):
//   0  data     read:  the byte last received
//               write: send the low byte, receiving one at the same time (8 clocks); ignored while busy
//   1  control  read:  bit 0 busy, bit 1 chip select, bits 15-8 the divider
//               write: bit 1 chip select (1: asserted, cs_n low), bits 15-8 the divider d: the SPI clock
//                      is clk / (2 * (d + 1)) (81 MHz: d = 100 about 400 kHz, d = 1 about 20 MHz)
// MISO is sampled late: at the clk edge that lowers SCK, a whole SPI clock period after the falling
// edge that made the card change it, not at the rising edge half a period after (03/12/2026). The round
// trip, the SCK pin's delay, the 22R and traces, the card's output delay (up to 14 ns) and MISO's way
// back, measured on the Tang Nano 20K with a real card, is about 30-35 ns: more than the 25 ns half
// period at 20 MHz (reads failed from 13.5 MHz up), well within the 49 ns period. The bit is still the
// right one: at that clk edge the SCK pin has not yet fallen, so the card cannot have changed MISO.
// (MISO is unsynchronised: it is stable at the sample.) Reset: d = 255, chip select off. A write to the control register while busy waits its turn in the
// program (it should poll busy first); it takes effect at once.
module opc7_spi (
  input clk, input rst, input rd, input wr, input a, input [15:0] wdata, output [31:0] rdata,
  output reg sck = 1'b0, output mosi, input miso, output cs_n);

  reg  [7:0] div = 8'd255, cnt = 8'd0, tx = 8'hFF, rx = 8'hFF;
  reg        cs = 1'b0, busy = 1'b0;
  reg  [3:0] nbit = 4'd0;
  assign mosi = busy ? tx[7] : 1'b1;
  assign cs_n = !cs;
  assign rdata = a ? {16'b0, div, 6'b0, cs, busy} : {24'b0, rx};

  always @(posedge clk) begin
    if (rst) begin
      {div, cs, busy, sck, cnt, tx} <= {8'd255, 1'b0, 1'b0, 1'b0, 8'd0, 8'hFF};
    end else begin
      if (wr && a) {div, cs} <= {wdata[15:8], wdata[1]};
      if (wr && !a && !busy) begin
        {tx, busy, nbit, cnt, sck} <= {wdata[7:0], 1'b1, 4'd0, 8'd0, 1'b0};
      end else if (busy) begin
        if (cnt != div) cnt <= cnt + 1'b1;
        else begin
          cnt <= 8'd0;
          sck <= !sck;
          if (sck) begin                          // falling edge: take MISO (late sampling, see above),
            rx <= {rx[6:0], miso};                // then the next bit out, or done
            tx <= {tx[6:0], 1'b1};
            if (nbit == 4'd7) busy <= 1'b0;
            nbit <= nbit + 1'b1;
          end
        end
      end
    end
  end
endmodule
