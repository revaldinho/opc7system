// video_tb.v - test of opc7_video.v (24/11/2026), MODE 1 (1024 x 768, pclk 64.8 MHz against clk 72, unrelated
// clocks) or MODE 0 (800 x 600, pclk = clk, pce every second cycle): iverilog -P video_tb.MODE=0; or MODE 3
// (720 x 400 at 70 Hz, pclk 28.35 MHz).
// - CPU side: random word and byte writes and reads of the whole frame and the control register, against a
//   reference, with junk addresses when io_v is low, running all the while the display is checked.
// - Display side: a monitor that sees only the outputs. From the sync edges it measures the line and frame
//   lengths, the sync widths, polarity and the coincidence of the vertical sync with a horizontal one, and
//   it rebuilds the picture from the edges and the porches, as a monitor does. Every pixel of a frame is
//   checked: frame pixels (while the CPU leaves the frame alone), border, and black blanking.
// Six frames are checked: a random picture; after random writes, two with other colours and the cursor on
// (blinking every frame, so one with it and one without), two with the cursor at col 64; and display off.
// Run (in system/): iverilog -o build/video_sim hardware/video_tb.v hardware/opc7_video.v && vvp -n build/video_sim [+seed=S]
// +ppm writes the first frame to video.ppm.
`timescale 1ns / 1ps
module video_tb;
  parameter MODE = 1;
  localparam M3 = MODE == 3, M1 = MODE == 1;           // MODE 3 (13/12/2026): 720 x 400 at 70 Hz, 28.35 MHz
  localparam HA = M3 ? 720 : M1 ? 1024 : 800, HF = M3 ? 18 : 24, HSW = M3 ? 108 : M1 ? 136 : 72, HB = M3 ? 54 : M1 ? 160 : 128;
  localparam VA = M3 ? 400 : M1 ? 768 : 600, VF = M3 ? 12 : M1 ? 3 : 1, VSW = M3 ? 2 : M1 ? 6 : 2, VB = M3 ? 35 : M1 ? 29 : 22;
  localparam HT = HA + HF + HSW + HB, VT = VA + VF + VSW + VB, SX = M1 ? 2 : 1, SY = M3 ? 1 : M1 ? 3 : 2;
  localparam X0 = (HA - 512 * SX) / 2, Y0 = (VA - 256 * SY) / 2, HPOL = M1 || M3 ? 0 : 1, VPOL = M1 ? 0 : 1;
  reg clk = 0; always #6.944 clk = !clk;                // 72 MHz
  reg pclk1 = 0; always #(M3 ? 17.637 : 7.716) pclk1 = !pclk1;   // 64.8 MHz (MODE 3: 28.35)
  reg half = 0; always @(posedge clk) half <= !half;
  wire pclk = MODE ? pclk1 : clk, pce = MODE ? 1'b1 : half;
  reg rst = 1, io_v = 0, io_we = 0; reg [15:0] io_a = 0; reg [31:0] io_wd = 0;
  wire sel, r, g, b, hs, vs; wire [31:0] rdata;
  opc7_video #(.MODE(MODE), .BLINK(0)) dut(.clk(clk), .rst(rst), .io_v(io_v), .io_we(io_we), .io_a(io_a), .io_wd(io_wd),
    .sel(sel), .rdata(rdata), .pclk(pclk), .pce(pce), .vid_r(r), .vid_g(g), .vid_b(b), .vid_hs(hs), .vid_vs(vs));

  reg [31:0] fref [0:4095]; reg [14:0] cref = 15'h0071; reg [12:0] curref = 0;
  integer errors = 0, seed = 1, k, n_wr = 0, n_rd = 0, npix = 0, nframes = 0;
  task fail(input [8*44-1:0] what, input integer a, input integer got, input integer exp); begin
    errors = errors + 1;
    if (errors <= 12) $display("video_tb: ERROR %0t %0s at %0d: got %0x, expected %0x", $time, what, a, got, exp);
  end endtask

  // the CPU side: random I/O when traffic is on (frame writes only if fwr)
  reg traffic = 0, fwr = 0, curwr = 1, rd_p = 0, rd_b = 0, rd_c = 0; reg [31:0] rd_exp = 0; reg [13:0] ba;
  integer op; reg [11:0] wa;
  always @(negedge clk) if (traffic) begin
    if (rd_p) begin
      if (rd_c) begin if (rdata[30:0] !== {16'h0, rd_exp[14:0]}) fail("control read", 0, rdata, rd_exp); end
      else if (rdata !== rd_exp) fail("frame read", ba, rdata, rd_exp);
    end
    rd_p = 0; io_v = 0; io_we = 0; io_a = $random(seed); io_wd = $random(seed);
    op = $unsigned($random(seed)) % 10; wa = $random(seed); ba = $random(seed);
    if (op < 3 && fwr) begin                                  // a word
      io_v = 1; io_we = 1; io_a = 16'h1000 + wa; fref[wa] = io_wd; n_wr = n_wr + 1;
    end else if (op < 5 && fwr) begin                         // a byte
      io_v = 1; io_we = 1; io_a = 16'h4000 + ba; n_wr = n_wr + 1;
      fref[ba[13:2]][8*(3 - ba[1:0])+:8] = io_wd[7:0];
    end else if (op == 5) begin io_v = 1; io_a = 16'h1000 + wa; rd_p = 1; rd_c = 0; ba = wa; rd_exp = fref[wa]; n_rd = n_rd + 1; end
    else if (op == 6) begin
      io_v = 1; io_a = 16'h4000 + ba; rd_p = 1; rd_c = 0; n_rd = n_rd + 1;
      rd_exp = fref[ba[13:2]][8*(3 - ba[1:0])+:8];
    end else if (op == 7) begin io_v = 1; io_a = 16'h0040; rd_p = 1; rd_c = 1; rd_exp = cref; end
    else if (op == 8) begin io_v = 1; io_we = 1; io_a = {8'h30, wa[7:0]}; end
    else if (op == 9 && wa[0] && curwr) begin io_v = 1; io_we = 1; io_a = 16'h0041; curref = io_wd[12:0]; end
    else if (op == 9) begin io_v = 1; io_a = 16'h0041; rd_p = 1; rd_c = 0; rd_exp = curref; n_rd = n_rd + 1; end
    if (!io_v && io_a == 16'h0040) io_a = 0;
  end
  // the read's address must be held through the cycle after io_v's edge only: the next negedge checks rdata

  task ctl_write(input [14:0] v); begin
    @(negedge clk); #0.1 io_v = 1; io_we = 1; io_a = 16'h0040; io_wd = {17'h1ffff, v | 15'h0888}; cref = v;
    @(negedge clk); #0.1 io_v = 0; io_we = 0;
  end endtask

  // the monitor: pt counts pixel ticks; edges in ticks
  integer pt = 0, hs_t = -1, hs_prev = -1, vs_t = -1, vs_prev = -1, hk = -1, x, y, fx, fy;
  reg hs_q, vs_q, check = 0; reg [2:0] want;
  reg cur_vis = 0; integer n_vis = 0, n_inv = 0;
  always @(negedge vsa) begin cur_vis = dut.fcnt[0]; if (check) begin n_vis = n_vis + cur_vis; end end
  integer ppm = 0, ppmf; reg ppm_on;
  wire hsa = hs == HPOL, vsa = vs == VPOL;
  initial ppm_on = $test$plusargs("ppm");
  reg hsa_q = 0, vsa_q = 0;
  always @(posedge pclk) if (pce) begin
    #0.2;
    pt = pt + 1;
    if (hsa && !hsa_q) begin
      if (hs_t >= 0 && check && pt - hs_t != HT) fail("line length", 0, pt - hs_t, HT);
      hs_t = pt; if (hk >= 0) hk = hk + 1;
    end
    if (!hsa && hsa_q && check && pt - hs_t != HSW) fail("hsync width", 0, pt - hs_t, HSW);
    if (vsa && !vsa_q) begin
      if (check && pt != hs_t) fail("vsync start not at an hsync", 0, pt, hs_t);
      if (vs_t >= 0 && check && pt - vs_t != HT * VT) fail("frame length", 0, pt - vs_t, HT * VT);
      vs_t = pt;
    end
    if (!vsa && vsa_q) begin
      if (check && pt - vs_t != HT * VSW) fail("vsync width", 0, pt - vs_t, HT * VSW);
      hk = 0; nframes = nframes + 1;                           // this hsync precedes blank line 0
    end
    hsa_q = hsa; vsa_q = vsa;
    if (hk >= 0 && hs_t >= 0 && check) begin
      x = pt - hs_t - HSW - HB; y = hk - VB;
      want = 0;
      if (x >= 0 && x < HA && y >= 0 && y < VA && cref[0]) begin
        want = cref[14:12];
        fx = (x - X0) / SX; fy = (y - Y0) / SY;
        if (x >= X0 && y >= Y0 && fx < 512 && fy < 256)
          want = (fref[16 * fy + fx / 32][31 - fx % 32] ^ (cref[1] && cur_vis && fy / 8 == curref[12:8] && fx / 8 == (curref[6] ? 63 : curref[5:0]))) ? cref[6:4] : cref[10:8];
      end
      npix = npix + 1;
      if ({r, g, b} !== want) fail("pixel", y * 10000 + x, {r, g, b}, want);
      if (ppm_on && ppm == 1 && x >= 0 && x < HA && y >= 0 && y < VA) $fwrite(ppmf, "%c%c%c", r ? 8'd255 : 8'd1, g ? 8'd255 : 8'd1, b ? 8'd255 : 8'd1);
    end
  end
  task frame; begin @(negedge vsa); check = 1; @(negedge vsa); check = 0; end endtask

  task frames2; begin @(negedge vsa); check = 1; @(negedge vsa); @(negedge vsa); check = 0; end endtask

  initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    k = $random(seed);
    for (k = 0; k < 4096; k = k + 1) fref[k] = 0;
    repeat (4) @(posedge clk); rst = 0;
    fwr = 1; traffic = 1; repeat (60000) @(posedge clk);
    fwr = 0; @(negedge clk); #0.1;
    frame;                                                    // a random picture, reads going on
    traffic = 0; repeat (3) @(negedge clk); rd_p = 0; ctl_write({3'b001, 1'b0, 3'b010, 1'b0, 3'b101, 2'b0, 1'b1, 1'b1});
    curwr = 0; traffic = 1; fwr = 1; repeat (20000) @(posedge clk); fwr = 0;
    frames2;                                                  // other colours, a border, and the cursor on: two
                                                              // frames, one with it shown and one without
    traffic = 0; repeat (3) @(negedge clk); rd_p = 0; io_v = 1; io_we = 1; io_a = 16'h0041; io_wd = 32'h1E40; curref = 13'h1E40; @(negedge clk); io_v = 0; io_we = 0;
    traffic = 1; frames2;                                // the cursor at col 64: shown in 63
    traffic = 0; repeat (3) @(negedge clk); rd_p = 0; ctl_write({3'b111, 1'b0, 3'b111, 1'b0, 3'b111, 3'b0, 1'b0});
    frame;                                                    // off: black
    // reset puts the control register back, not the frame
    rst = 1; repeat (2) @(negedge clk); rst = 0; cref = 15'h0071; curref = 0;
    traffic = 1; repeat (2000) @(posedge clk); traffic = 0;
    if (nframes < 4) fail("frames seen", 0, nframes, 4);
    $display("video_tb: cursor shown at %0d of the checked frames' ends", n_vis);
    $display("video_tb: MODE %0d: %0d writes, %0d reads, %0d pixel ticks checked, %0d frames", MODE, n_wr, n_rd, npix, nframes);
    if (errors == 0) $display("video_tb: PASS"); else $display("video_tb: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
