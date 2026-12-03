// spi_tb.v - test of opc7_spi.v with the SD card model, sdcard_model.v (03/12/2026): the SD start-up
// in SPI mode and block reads, through the SPI master's registers as a driver would. The image is a
// pattern (byte i = (i * 7 + i / 512 * 13) & 255, from python, build/spi_image.hex). Checks: a CMD0
// before the 74 clocks and one with a bad CRC get no or an error answer; CMD0, CMD8 (the pattern
// echoed), ACMD41 until ready, CMD58 (CCS set); then at the fast clock three blocks read and compared
// byte for byte. Prints PASS or the failures.
// Run (in system/): python3 -c "print('\n'.join('%02x' % ((i*7 + i//512*13) & 255) for i in range(65536)))"
//   > build/spi_image.hex && iverilog -o build/spi_sim hardware/spi_tb.v hardware/opc7_spi.v
//   hardware/sdcard_model.v && cd build && vvp -n spi_sim
`timescale 1ns / 1ps
module spi_tb;
  reg clk = 0, rst = 1, rd = 0, wr = 0, a = 0;
  reg [15:0] wdata = 0;
  wire [31:0] rdata;
  wire sck, mosi, miso, cs_n;
  opc7_spi dut(.clk(clk), .rst(rst), .rd(rd), .wr(wr), .a(a), .wdata(wdata), .rdata(rdata),
    .sck(sck), .mosi(mosi), .miso(miso), .cs_n(cs_n));
  sdcard_model #(.IMAGE("spi_image.hex"), .SIZE(65536)) card(.sck(sck), .mosi(mosi), .cs_n(cs_n), .miso(miso));
  always #6.1728 clk = !clk;                    // 81 MHz

  integer errors = 0;
  task check(input [8*24-1:0] what, input [31:0] got, input [31:0] want);
    if (got !== want) begin $display("FAIL %0s: %h, expected %h", what, got, want); errors = errors + 1; end
  endtask

  reg [31:0] v;
  task rdreg(input aa); begin
    @(negedge clk) begin a = aa; rd = 1; end
    @(posedge clk) v = rdata;
    @(negedge clk) rd = 0;
  end endtask
  task wrreg(input aa, input [15:0] d); begin
    @(negedge clk) begin a = aa; wr = 1; wdata = d; end
    @(negedge clk) wr = 0;
  end endtask
  // a byte each way: write it, wait while busy, read what came back
  task xfer(input [7:0] b, output [7:0] r); begin
    wrreg(0, {8'h00, b});
    rdreg(1);
    while (v[0]) rdreg(1);
    rdreg(0); r = v[7:0];
  end endtask
  reg [7:0] r;
  reg [15:0] ctl;                               // the divider and chip select as last set
  task setcs(input on); begin ctl[1] = on; wrreg(1, ctl); end endtask
  // a command: its 6 bytes, then up to 8 bytes for an answer other than 0xFF
  task cmd(input [5:0] c, input [31:0] arg, input [7:0] crc, output [7:0] r1);
    integer k; begin
      r = 8'h00;
      for (k = 0; k < 100 && r != 8'hFF; k = k + 1) xfer(8'hFF, r);   // idle clocks until the card is ready
      cmd_now(c, arg, crc, r1);
    end endtask
  // a command without the idle byte before it
  task cmd_now(input [5:0] c, input [31:0] arg, input [7:0] crc, output [7:0] r1);
    integer k; begin
      xfer({2'b01, c}, r); xfer(arg[31:24], r); xfer(arg[23:16], r); xfer(arg[15:8], r); xfer(arg[7:0], r);
      xfer(crc, r);
      r1 = 8'hFF;
      for (k = 0; k < 8 && r1 == 8'hFF; k = k + 1) xfer(8'hFF, r1);
    end endtask

  integer i, k, blk, tries;
  reg [7:0] r1, want;
  reg [31:0] ocr;
  integer blocks [0:2];
  initial begin
    blocks[0] = 0; blocks[1] = 1; blocks[2] = 77;
    repeat (4) @(posedge clk); rst = 0;
    ctl = {8'd100, 8'h00};                      // about 400 kHz, chip select off
    wrreg(1, ctl);
    rdreg(1); check("control", v, {16'h0, 8'd100, 8'h00});

    // too early: CMD0 before the 74 clocks gets nothing
    setcs(1);
    cmd(0, 0, 8'h95, r1); check("CMD0 too early", r1, 8'hFF);
    setcs(0);
    for (i = 0; i < 10; i = i + 1) xfer(8'hFF, r);   // 80 clocks, chip select off
    setcs(1);
    cmd(0, 0, 8'h00, r1); check("CMD0 bad CRC", r1, 8'h09);
    cmd(0, 0, 8'h95, r1); check("CMD0", r1, 8'h01);
    cmd_now(0, 0, 8'h95, r1); check("CMD0 too soon", r1, 8'hC1);        // no idle byte: out of step
    for (i = 0; i < 4; i = i + 1) xfer(8'hFF, r);
    cmd(0, 0, 8'h95, r1); check("CMD0 again", r1, 8'h01);
    cmd(8, 32'h1AA, 8'h87, r1); check("CMD8", r1, 8'h01);
    for (i = 0; i < 4; i = i + 1) xfer(8'hFF, r);    // R7's other bytes (the last one 0xAA)
    check("CMD8 pattern", r, 8'hAA);
    tries = 0;
    r1 = 8'h01;
    while (r1 == 8'h01 && tries < 20) begin
      cmd(55, 0, 8'h01, r1);
      cmd(41, 32'h40000000, 8'h01, r1);
      tries = tries + 1;
    end
    check("ACMD41 ready", r1, 8'h00);
    check("ACMD41 tries", tries > 1, 1);
    cmd(58, 0, 8'h01, r1); check("CMD58", r1, 8'h00);
    ocr = 0;
    for (i = 0; i < 4; i = i + 1) begin xfer(8'hFF, r); ocr = {ocr[23:0], r}; end
    check("OCR ready, CCS", ocr[31:30], 2'b11);
    setcs(0); xfer(8'hFF, r);

    // the fast clock, then three blocks
    ctl = {8'd1, ctl[7:0]}; wrreg(1, ctl);
    for (blk = 0; blk < 3; blk = blk + 1) begin
      setcs(1);
      cmd(17, blocks[blk], 8'h01, r1); check("CMD17", r1, 8'h00);
      r = 8'hFF;
      for (k = 0; k < 100 && r == 8'hFF; k = k + 1) xfer(8'hFF, r);
      check("data token", r, 8'hFE);
      for (i = 0; i < 512; i = i + 1) begin
        xfer(8'hFF, r);
        k = blocks[blk] * 512 + i;
        want = (k * 7 + k / 512 * 13) & 255;
        if (r !== want) begin
          if (errors < 10) $display("FAIL block %0d byte %0d: %h, expected %h", blocks[blk], i, r, want);
          errors = errors + 1;
        end
      end
      xfer(8'hFF, r); xfer(8'hFF, r);           // the CRC
      setcs(0); xfer(8'hFF, r);
    end
    check("reads", card.n_cmd17, 3);
    check("MOSI idle", mosi, 1);
    if (errors == 0) $display("spi_tb: PASS"); else $display("spi_tb: %0d failures", errors);
    $finish;
  end
endmodule
