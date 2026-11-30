// ps2_tb.v - test of opc7_ps2.v (30/11/2026): a keyboard model sends frames at about 12 kHz (a bit every
// 80 us, as real keyboards do: 10-16.7 kHz) into the receiver at 81 MHz, and the CPU side reads them
// back. Checks good bytes in order (with the data changing just after the rising edge, as keyboards
// do), a frame with bad parity and one with a bad stop bit (dropped, status bit 1), a glitch on the
// idle clock line (filtered out), a frame cut short (timed out, then the next byte whole), the FIFO
// full (16 bytes kept, status bit 2) and its emptying by a write. Prints PASS or the failures.
// Run (in system/): iverilog -o build/ps2_sim hardware/ps2_tb.v hardware/opc7_ps2.v && vvp -n build/ps2_sim
`timescale 1ns / 1ps
module ps2_tb;
  reg clk = 0, rst = 1, rd = 0, wr = 0, a = 0;
  reg [7:0] wdata = 0;
  wire [31:0] rdata;
  reg kclk = 1, kdat = 1;
  wire clk_oe, dat_oe, rx_ready;
  opc7_ps2 #(.CLK_KHZ(81000)) dut(.clk(clk), .rst(rst), .rd(rd), .wr(wr), .a(a), .wdata(wdata), .rdata(rdata),
    .ps2_clk(kclk), .ps2_dat(kdat), .clk_oe(clk_oe), .dat_oe(dat_oe), .rx_ready(rx_ready));
  always #6.1728 clk = !clk;                    // 81 MHz

  integer errors = 0;
  task check(input [8*24-1:0] what, input [31:0] got, input [31:0] want);
    if (got !== want) begin $display("FAIL %0s: %h, expected %h", what, got, want); errors = errors + 1; end
  endtask

  // the keyboard: one bit, data set a little after the clock rises, the clock low for half the bit
  task bit_out(input v); begin
    #5000 kdat = v; #15000 kclk = 0; #40000 kclk = 1; #20000;
  end endtask
  // a frame: start, 8 bits LSB first, parity (odd, or wrong if bad_par), stop (or a 0 if bad_stop)
  task frame(input [7:0] b, input bad_par, input bad_stop);
    integer i; begin
      bit_out(0);
      for (i = 0; i < 8; i = i + 1) bit_out(b[i]);
      bit_out(~^b ^ bad_par);
      bit_out(!bad_stop);
      kdat = 1; #100000;                        // the line idle between frames
    end endtask

  // the CPU side: read a register (the value at the edge of rd, as the system takes it)
  reg [31:0] v;
  task rdreg(input aa); begin
    @(negedge clk) begin a = aa; rd = 1; end
    @(posedge clk) v = rdata;
    @(negedge clk) rd = 0;
  end endtask
  task wrreg(input [7:0] d); begin
    @(negedge clk) begin a = 0; wr = 1; wdata = d; end
    @(negedge clk) wr = 0;
  end endtask

  integer i;
  reg [7:0] codes [0:7];
  initial begin
    codes[0] = 8'h1C; codes[1] = 8'hF0; codes[2] = 8'h1C; codes[3] = 8'hE0;
    codes[4] = 8'h75; codes[5] = 8'h00; codes[6] = 8'hFF; codes[7] = 8'hAA;
    repeat (10) @(posedge clk); rst = 0;
    rdreg(0); check("status at reset", v, 0);

    // good bytes, in order
    for (i = 0; i < 8; i = i + 1) frame(codes[i], 0, 0);
    check("rx_ready", rx_ready, 1);
    for (i = 0; i < 8; i = i + 1) begin rdreg(1); check("byte", v, codes[i]); end
    rdreg(0); check("status after", v, 0);
    rdreg(1); check("empty read", v, 0);

    // bad parity, then a bad stop bit: dropped, status bit 1, which a write clears
    frame(8'h5A, 1, 0);
    rdreg(0); check("bad parity", v, 2);
    wrreg(8'h02); rdreg(0); check("cleared", v, 0);
    frame(8'h5A, 0, 1);
    rdreg(0); check("bad stop", v, 2);
    wrreg(8'h02);

    // a 100 ns glitch on the idle clock: filtered out (no bit counted), so the next frame, 20 us later
    // (well within the timeout, which would otherwise hide a counted glitch), is whole
    kclk = 0; #100; kclk = 1; #20000;
    frame(8'h33, 0, 0);
    rdreg(0); check("after glitch", v, 1);
    rdreg(1); check("after glitch byte", v, 8'h33);

    // a frame cut short after 4 bits, a pause longer than the timeout, then a whole one
    bit_out(0); bit_out(1); bit_out(0); bit_out(1); kdat = 1;
    #500000;
    frame(8'h66, 0, 0);
    rdreg(0); check("after cut", v, 1);
    rdreg(1); check("after cut byte", v, 8'h66);

    // 17 bytes unread: 16 kept, the last lost (status bit 2)
    for (i = 0; i < 17; i = i + 1) frame(i + 8'h40, 0, 0);
    rdreg(0); check("full", v, 5);
    for (i = 0; i < 16; i = i + 1) begin rdreg(1); check("full byte", v, i + 8'h40); end
    rdreg(0); check("emptied", v, 4);
    wrreg(8'h04); rdreg(0); check("lost cleared", v, 0);

    // emptied by a write of bit 3
    frame(8'h11, 0, 0); frame(8'h22, 0, 0);
    wrreg(8'h08); rdreg(0); check("flushed", v, 0);

    check("lines not driven", {clk_oe, dat_oe}, 0);
    if (errors == 0) $display("ps2_tb: PASS"); else $display("ps2_tb: %0d failures", errors);
    $finish;
  end
endmodule
