// video_col_tb.v - test of opc7_video_col.v (21/12/2026), its eight modes one after another, clk 60 MHz and pclk 65 or
// 28.26 MHz as the module's sig asks.
// - CPU side: random writes and reads of the frame by all three windows, the drawing kinds and actions, the drawing
//   start, and every register, one after another as closely as the system can (a cycle without io_v after an OUT
//   taken with rmw high, two after an IN), against a model: the frame as one stream of pixels, the leftmost first.
// - Display side: a monitor that sees only the outputs, as video_tb.v's: the line, frame and sync lengths and
//   polarity, and every pixel of the checked frames, with the cursor, two-coloured inks, a border, and the display start
//   changed in the middle of a frame (it must take effect in the next).
// Run (in system/): verilator --binary --timing -Wno-fatal -Mdir build/vcol --top-module video_col_tb
//   hardware/video_col_tb.v hardware/opc7_video_col.v && build/vcol/Vvideo_col_tb [+seed=S] [+part=P] [+ppm]
// (or iverilog -g2005-sv, slower; the parameter AW 15 for the 128 KB frame). +part=0 to 3: two of the modes only, to run
// the four side by side. +ppm writes a test picture of each mode, modeN.hex (a pixel a line, RRGGBB).
`timescale 1ns / 1ps
module video_col_tb;
  parameter AW = 14;
  reg clk = 0; always #8.333 clk = !clk;
  wire sig;
  reg pclk = 0; always begin if (sig) #17.693; else #7.692; pclk = !pclk; end
  reg rst = 1, io_v = 0, io_we = 0; reg [15:0] io_a = 0; reg [31:0] io_wd = 0;
  wire sel, more, rmw, hs, vs; wire [31:0] rdata; wire [11:0] rgb;
  opc7_video_col #(.AW(AW), .BLINK(0)) dut(.clk(clk), .rst(rst), .io_v(io_v), .io_we(io_we), .io_a(io_a), .io_wd(io_wd),
    .sel(sel), .more(more), .rmw(rmw), .rdata(rdata), .sig(sig), .pclk(pclk), .vid_rgb(rgb), .vid_hs(hs), .vid_vs(vs));

  integer errors = 0, seed = 1, n_wr = 0, n_rd = 0, npix = 0, n_vis = 0, n_ph = 0, n_fr = 0;
  task fail(input [8*32-1:0] what, input integer a, input integer got, input integer exp); begin
    errors = errors + 1;
    if (errors <= 12) $display("video_col_tb: ERROR %0t mode %0d %0s at %0d: got %0x, expected %0x", $time, mode, what, a, got, exp);
  end endtask
  // the random numbers: xorshift32 (Verilator 5.032's $random(seed) soon gives only a few different values)
  reg [31:0] rs = 1;
  function [31:0] rand32(input integer unused); begin
    rs = rs ^ (rs << 13); rs = rs ^ (rs >> 17); rs = rs ^ (rs << 5); rand32 = rs;
  end endfunction
  function [31:0] rnd(input integer n); rnd = rand32(0) % n; endfunction

  // ---- the model
  localparam FB = 32 << AW;                             // the frame's bits
  reg fm [0:FB-1];
  integer mode = 0, wd8 = 64, lines = 256, bpp = 1, dst = 0, dshown = 0, dfine = 0, dfshown = 0, wst = 0, pen = 1, paper = 0, kind = 0, act = 0;
  integer cur = 0, fl = 16'h1919, bord = 0; reg [14:0] ctl = 15'h0071; reg [11:0] pal [0:31];
  integer HA, HF, HSW, HB, VA, VF, VSW, VB, HT, VT, X0, SX, SY, VPOL;
  task setmode(input integer n); begin
    mode = n;
    case (n)
      0: begin wd8 = 64; lines = 256; bpp = 1; SX = 2; SY = 3; end
      1: begin wd8 = 64; lines = 256; bpp = 4; SX = 2; SY = 3; end
      2: begin wd8 = 40; lines = 256; bpp = 2; SX = 3; SY = 3; end
      3: begin wd8 = 40; lines = 256; bpp = 4; SX = 3; SY = 3; end
      4: begin wd8 = 20; lines = 256; bpp = 4; SX = 6; SY = 3; end
      5: begin wd8 = 80; lines = 400; bpp = 1; SX = 1; SY = 1; end
      6: begin wd8 = 80; lines = 400; bpp = 2; SX = 1; SY = 1; end
      7: begin wd8 = 80; lines = 200; bpp = 4; SX = 1; SY = 2; end
    endcase
    if (n < 5) begin HA = 1024; HF = 24; HSW = 136; HB = 160; VA = 768; VF = 3; VSW = 6; VB = 29; VPOL = 0; end
    else begin HA = 720; HF = 18; HSW = 108; HB = 54; VA = 400; VF = 12; VSW = 2; VB = 35; VPOL = 1; end
    HT = HA + HF + HSW + HB; VT = VA + VF + VSW + VB; X0 = (HA - 8 * wd8 * SX) / 2;
  end endtask
  function integer getpx(input integer g, input integer x);          // pixel x of the eight at g
    integer b; begin getpx = 0; for (b = 0; b < bpp; b = b + 1) getpx = getpx * 2 + fm[((g * 8 + x) * bpp + b) % FB]; end
  endfunction
  task setpx(input integer g, input integer x, input integer v); integer b;
    for (b = 0; b < bpp; b = b + 1) fm[((g * 8 + x) * bpp + b) % FB] = (v >> (bpp - 1 - b)) & 1;
  endtask
  integer cov [0:63];                                  // window writes: 16 * log2 of the depth + 0 pixels, 1 both, 8 + the pen's action
  task m_write(input [15:0] a, input [31:0] v); integer x, o, n; reg one; begin
    if (a[15] && kind < 3) begin x = (bpp / 2) * 16 + (kind == 2 ? 8 + act : kind); cov[x] = cov[x] + 1; end
    if (a[15]) for (x = 0; x < 8; x = x + 1) begin
      o = getpx(a[14:0] + wst, x); one = v[7 - x]; n = o;
      if (kind == 0) n = v >> ((7 - x) * bpp);
      else if (kind == 1) n = one ? pen : paper;
      else if (kind == 2 && one) case (act) 0: n = pen; 1: n = o | pen; 2: n = o & pen; 3: n = o ^ pen; 4: n = ~o; default: ; endcase
      setpx(a[14:0] + wst, x, n);
    end
    else if (a[14]) for (x = 0; x < 8; x = x + 1) fm[a[13:0] * 8 + x] = v[7 - x];
    else if (a[15:12] == 1) for (x = 0; x < 32; x = x + 1) fm[a[11:0] * 32 + x] = v[31 - x];
    else if (a[15:5] == 5) pal[a[4:0]] = v[11:0];
    else case (a)
      16'h40: begin
        if (v[6:4] != ctl[6:4]) begin pal[1] = {{4{v[6]}}, {4{v[5]}}, {4{v[4]}}}; pal[17] = pal[1]; end
        if (v[10:8] != ctl[10:8]) begin pal[0] = {{4{v[10]}}, {4{v[9]}}, {4{v[8]}}}; pal[16] = pal[0]; end
        if (v[14:12] != ctl[14:12]) bord = {{4{v[14]}}, {4{v[13]}}, {4{v[12]}}};
        ctl = v & 15'h7773;
      end
      16'h41: cur = v & 14'h3fff;
      16'h43: begin pen = v[3:0]; paper = v[11:8]; kind = v[17:16]; act = v[22:20]; end
      16'h44: begin dst = v[16:0]; dfine = v[22:20]; end  16'h45: bord = v[11:0];  16'h47: wst = v[16:0];  16'h48: fl = v[15:0];
      default: ;
    endcase
  end endtask
  function [31:0] m_read(input [15:0] a); integer x; begin
    m_read = 0;
    if (a[15]) for (x = 0; x < 8; x = x + 1) m_read = (m_read << bpp) | getpx(a[14:0] + wst, x);
    else if (a[14]) for (x = 0; x < 8; x = x + 1) m_read = m_read * 2 + fm[a[13:0] * 8 + x];
    else if (a[15:12] == 1) for (x = 0; x < 32; x = x + 1) m_read = m_read * 2 + fm[a[11:0] * 32 + x];
    else if (a[15:5] == 5) m_read = pal[a[4:0]];
    else case (a)
      16'h40: m_read = ctl;  16'h41: m_read = cur;  16'h42: m_read = mode;
      16'h43: m_read = pen | paper << 8 | kind << 16 | act << 20;
      16'h44: m_read = dfine * 1048576 + dst;  16'h45: m_read = bord;  16'h46: m_read = (FB / 8192) * 65536 + 8;  16'h47: m_read = wst;  16'h48: m_read = fl;
    endcase
  end endfunction

  // ---- the CPU side
  // (the system decides on an OUT's wait as it takes it, in the cycle before its io_v: rmw then is rmw_q)
  reg rmw_q = 0; always @(posedge clk) rmw_q <= rmw;
  task wr(input [15:0] a, input [31:0] v); reg w; begin
    w = rmw_q; io_v = 1; io_we = 1; io_a = a; io_wd = v; #1 if (!sel) fail("sel", a, sel, 1);
    m_write(a, v); n_wr = n_wr + 1; @(posedge clk); #1 io_v = 0; io_we = rand32(0); io_a = rand32(0); io_wd = rand32(0);
    if (w) begin @(posedge clk); #1; end
  end endtask
  task rd(input [15:0] a); reg [31:0] e; begin
    e = m_read(a); io_v = 1; io_we = 0; io_a = a; n_rd = n_rd + 1;
    @(posedge clk); #1 io_v = 0; if (!more) fail("more", a, more, 1);
    @(posedge clk); #1 if (more) fail("more's end", a, more, 0);
    if ((a == 16'h40 ? rdata & 32'h7fffffff : rdata) !== e) fail("read", a, rdata, e);
    @(posedge clk); #1;
  end endtask
  // an address: the same few often, so that one access follows another to the same place
  function [15:0] addr(input integer far); integer k; begin
    k = rnd(8);
    addr = far ? rand32(0) : 16'h20 + rnd(3) - wst;
    addr = k < 5 ? addr | 16'h8000 : k < 7 ? {2'b01, addr[13:0]} : {4'h1, addr[11:0]};
  end endfunction
  task traffic(input integer n); integer j, k; begin
    for (j = 0; j < n; j = j + 1) begin
      k = rnd(20);
      if (k < 11) wr(addr(k < 8), rand32(0));
      else if (k < 16) rd(addr(k < 14));
      else if (k < 18) wr(16'h43, (rand32(0) & 32'h770f0f & ~(32'h30000)) | (rnd(8) == 0 ? 32'h0 : (1 + rnd(2)) << 16) & 32'h30000);
      else if (k == 18) wr(16'h47, rnd(4) ? rnd(64) : rand32(0));
      else rd(rnd(2) ? 16'h40 + rnd(9) : 16'hA0 + rnd(32));
      if (rnd(4) == 0) begin @(posedge clk); #1; end
    end
  end endtask

  // ---- the monitor
  integer pt = 0, hs_t = -1, vs_t = -1, hk = -1, x, y, fx, fy, ink, seen = 0, frames = 0, ppmf = 0, runs = 0, runl = 0;
  reg check = 0, hsa = 0, vsa = 0, hsa_q = 0, vsa_q = 0, vis = 0, ph = 0, ppm = 0; reg [11:0] want;
  always @(posedge pclk) begin
    #0.2; pt = pt + 1; hsa = hs == 0; vsa = vs == VPOL;
    if (hsa && !hsa_q) begin
      if (check && pt - hs_t != HT) fail("line length", 0, pt - hs_t, HT);
      hs_t = pt; if (hk >= 0) hk = hk + 1;
    end
    if (!hsa && hsa_q && check && pt - hs_t != HSW) fail("hsync width", 0, pt - hs_t, HSW);
    if (vsa && !vsa_q) begin
      if (check && pt != hs_t) fail("vsync not at an hsync", 0, pt, hs_t);
      if (check && seen > 0 && pt - vs_t != HT * VT) fail("frame length", 0, pt - vs_t, HT * VT);
      vs_t = pt; seen = seen + 1; dshown = dst; dfshown = dfine;   // the display start, taken in the blanking before this
    end
    if (!vsa && vsa_q) begin
      if (check && pt - vs_t != HT * VSW) fail("vsync width", 0, pt - vs_t, HT * VSW);
      hk = 0; frames = frames + 1;
    end
    hsa_q = hsa; vsa_q = vsa;
    x = pt - hs_t - HSW - HB; y = hk - VB;
    if (hk >= 0 && y == 0 && x == 0) begin
      vis = !dut.fcnt[0];
      if (check) begin n_vis = n_vis + vis; n_fr = n_fr + 1; n_ph = n_ph + (dut.ph != ph); end
      ph = dut.ph;
    end
    if (check && hk >= 0) begin
      want = 0;
      if (x >= 0 && x < HA && y >= 0 && y < VA && ctl[0]) begin
        want = bord; fx = (x - X0) / SX; fy = y / SY;
        if (x >= X0 && fx < 8 * wd8) begin
          ink = getpx(dshown + fy * wd8 + (fx + dfshown) / 8, (fx + dfshown) % 8);   // (fine scroll: further along)
          if (ctl[1] && vis && fy / 8 == cur[13:8] && (fx + dfshown) / 8 == (cur[6:0] >= wd8 ? wd8 - 1 : cur[6:0]))
            ink = ink ^ (bpp == 1 ? 1 : bpp == 2 ? 3 : 7);
          want = pal[ink + (ph ? 16 : 0)];
        end
      end
      npix = npix + 1;
      if (rgb !== want) fail("pixel", y * 10000 + x, rgb, want);
      if (ppm && x >= 0 && x < HA && y >= 0 && y < VA) $fwrite(ppmf, "%02x%02x%02x\n", rgb[11:8] * 17, rgb[7:4] * 17, rgb[3:0] * 17);
    end
  end
  task sync; begin @(posedge pclk); while (!(hk == 1 && hs_t == pt)) @(posedge pclk); #1; end endtask  // just after a vertical sync
  task show(input integer n); integer f; begin sync; seen = 0; check = 1; f = frames; while (frames < f + n) begin @(posedge clk); #1; end check = 0; end endtask

  integer m, j, k, t0, part = -1;
  reg [8*12-1:0] name;
  initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    rs = seed * 32'h9E3779B1 + 32'd12345; if (rs == 0) rs = 1; repeat (8) rs = rand32(0);
    if (!$value$plusargs("part=%d", part)) part = -1;
    for (j = 0; j < FB; j = j + 1) fm[j] = 0;
    for (j = 0; j < 64; j = j + 1) cov[j] = 0;
    for (j = 0; j < 32; j = j + 1) pal[j] = j % 16 == 1 ? 12'hfff : 0;
    setmode(0); repeat (4) @(posedge clk); #1 rst = 0;
    for (j = 0; j < 9; j = j + 1) rd(16'h40 + j);         // as reset leaves them
    for (j = 0; j < 32; j = j + 1) rd(16'hA0 + j);
    show(1);
    for (k = 0; k < 8; k = k + 1) if (part < 0 || k / 2 == part) begin
      m = (k * 5) % 8;                                    // 0 5 2 7 4 1 6 3: each change but one switches the signal
      setmode(m); wr(16'h42, m); hk = -1; repeat (200) @(posedge clk); #1 hk = -1;
      traffic(30000);
      for (j = 0; j < 32; j = j + 1) wr(16'hA0 + j, rand32(0));
      wr(16'h40, rand32(0) | 32'h3); wr(16'h45, rand32(0));
      wr(16'h41, k % 2 == 0 ? {rnd(lines / 8), 8'd0} + wd8 : {rnd(lines / 8), 8'd0} + rnd(wd8));
      wr(16'h44, rand32(0)); wr(16'h48, 16'h0201);
      for (j = 0; j < 32; j = j + 1) rd(16'hA0 + j);
      sync; seen = 0; check = 1;                         // a frame, then the start changed during the next
      repeat (2) begin
        while (hk < 200) begin @(posedge clk); #1; end
        wr(16'h44, rand32(0)); if (rnd(2)) wr(16'h40, ctl ^ 2);    // (the cursor turned off or on alters no ink)
        check = 0; while (hk >= 200) begin @(posedge clk); #1; end check = 1; seen = 0;
      end
      while (hk < VB + VA + 1) begin @(posedge clk); #1; end check = 0;
      show(3);
    end
    // as reset leaves it, then off
    wr(16'h40, ctl & ~1); show(1);
    for (j = 0; j < 3; j = j + 1) begin
      t0 = 0; for (k = 0; k < 16; k = k + 1) t0 = t0 + cov[16 * j + k];
      if (t0 > 0) for (k = 0; k < 16; k = k + 1) if ((k < 2 || k > 7) && cov[16 * j + k] < 100) fail("too few of an access", 16 * j + k, cov[16 * j + k], 100);
    end
    if (part < 4 && (n_vis == 0 || n_vis == n_fr)) fail("cursor blinking", 0, n_vis, n_fr);
    if (part < 4 && n_ph < 3) fail("flashing", 0, n_ph, 3);
    if ($test$plusargs("ppm")) for (m = 0; m < 8; m = m + 1) begin          // bars of every ink, and a frame round the edge
      setmode(m); wr(16'h42, m); wr(16'h40, 32'h1); wr(16'h45, 12'h333); wr(16'h44, 0); wr(16'h47, 0); wr(16'h43, 32'h0);
      for (j = 0; j < 16; j = j + 1) begin
        t0 = bpp == 1 ? (j[0] ? 12'hfff : 0) : bpp == 2 ? (j[1:0] == 0 ? 0 : j[1:0] == 1 ? 12'hf00 : j[1:0] == 2 ? 12'hff0 : 12'hfff) :
             j < 8 ? {{4{j[0]}}, {4{j[1]}}, {4{j[2]}}} : j * 12'h111;
        wr(16'hA0 + j, t0); wr(16'hB0 + j, t0);
      end
      for (j = 0; j < lines; j = j + 1) for (k = 0; k < wd8; k = k + 1) begin
        wr(16'h43, 32'h10000 | ((k * 16 / wd8) % (1 << bpp)) | (((j / 8) % (1 << bpp)) << 8));
        wr(16'h8000 + j * wd8 + k, 32'hf0 >> (j % 8 > 3 ? 4 : 0));
        wr(16'h43, 32'h20000 | ((1 << bpp) - 1));
        if (j == 0 || j == lines - 1) wr(16'h8000 + j * wd8 + k, 32'hff);
        else if (k == 0) wr(16'h8000 + j * wd8, 32'h80); else if (k == wd8 - 1) wr(16'h8000 + j * wd8 + k, 32'h1);
      end
      sync; name = {"mode", 8'h30 + m[7:0], ".hex"}; ppmf = $fopen(name, "w"); ppm = 1; seen = 0; check = 1;
      while (hk < VB + VA + 1) begin @(posedge clk); #1; end check = 0; ppm = 0; $fclose(ppmf);
    end
    $display("video_col_tb: AW %0d seed %0d: %0d writes, %0d reads, %0d pixels checked in %0d frames (cursor in %0d, %0d flashes)", AW, seed, n_wr, n_rd, npix, n_fr, n_vis, n_ph);
    if (errors == 0) $display("video_col_tb: PASS"); else $display("video_col_tb: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
