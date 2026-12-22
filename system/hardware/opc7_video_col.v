// opc7_video_col.v - the colour display for the OPC7 system on the ULX3S (21/12/2026; doc/colour.md): eight modes of
// 1, 2 or 4 bits a pixel, 16 inks of 12 bits each with two colours (flashing), a frame of 2**AW words of block RAM (AW 14: 64 KB,
// 15: 128 KB) in I/O space, and the VGA timing. Mode 0 is opc7_video.v's display, with the same ports.
//
// CPU side (clk, the system's registered I/O: io_v for one cycle with io_we, io_a and io_wd):
//   0x40  control, as opc7_video.v's: bit 0 on, bit 1 cursor shown, bits 6-4 foreground, 10-8 background, 14-12 border,
//         each {R, G, B}; bit 31 reads the vertical blanking. A write that changes one of the three colours sets ink 1,
//         ink 0 or the border to it (so turning the cursor on and off leaves the palette alone). Reset: 0x0071
//   0x41  cursor: col + 256 * row, 8 x 8 cells; a col of the mode's width (a full line) shows in the last
//   0x42  mode, 0-7. Reset 0
//   0x43  drawing: bits 3-0 pen, 11-8 paper, 17-16 kind, 22-20 action
//         kind 0 pixels: the value written is the eight pixels; 1 both: bits 7-0, a 1 the pen, a 0 the paper; 2 the pen
//         only: a 1 the pen by the action (0 store, 1 OR, 2 AND, 3 EOR, 4 invert, else nothing), a 0 left alone
//   0x44  display start: bits 16-0 in eights of pixels, 22-20 the pixel within the eight (fine scroll, 22/12/2026),
//         both taken together at the start of the vertical blanking
//   0x45  border colour, 0xRGB
//   0x46  (read only) bits 31-16 the frame's KB, 7-0 the modes
//   0x47  drawing start, in eights of pixels: added to a window address
//   0x48  flashing: bits 7-0 the frames an ink's first colour is shown, 15-8 its second. Reset 0x1919
//   0xA0-0xAF, 0xB0-0xBF  the inks' first and second colours, 0xRGB
//   0x1000-0x1FFF, 0x4000-0x7FFF  the frame's first 16 KB by words and bytes, as opc7_video.v's; the drawing start isn't added
//   0x8000-0xFFFF  the window: eight pixels a port, that of x, y at (width / 8) * y + x / 8 from 0x8000. Read, the
//         eight pixels, in the low 8, 16 or 32 bits with the leftmost at the top
// A word has its leftmost pixel in the top bits. Each bit of it is a RAM with its own write enable, so nothing needs
// reading before it is written but for EOR and invert. sel is high in a cycle of an I/O address of this module.
// A read's word is in rdata two cycles after io_v: more is high in the cycle between, for the system to wait again.
// rmw: an OUT that the system takes while it is high (its io_v is in the next cycle) must have a cycle without io_v
// after it (EOR and invert use the RAM twice).
//
// Display side (pclk): 1024 x 768 at 60 Hz, 65 MHz, or with sig 720 x 400 at 70 Hz, 28.3 MHz (sig is from clk: a
// glitch-free clock switch outside chooses pclk by it). Every output is from a register, all delayed alike.
module opc7_video_col #(parameter AW = 14, BLINK = 4) (
  input clk, input rst, input io_v, input io_we, input [15:0] io_a, input [31:0] io_wd,
  output sel, output reg more, output rmw, output reg [31:0] rdata, output sig,
  input pclk, output reg [11:0] vid_rgb, output reg vid_hs, output reg vid_vs);
  function [11:0] c12(input [2:0] c); c12 = {{4{c[2]}}, {4{c[1]}}, {4{c[0]}}}; endfunction
  function [1:0] dep(input [2:0] m); dep = m == 0 || m == 5 ? 2'd0 : m == 2 || m == 6 ? 2'd1 : 2'd2; endfunction  // log2 bits a pixel

  // ---------------------------------------------------------------- the CPU side: the registers
  wire        a_reg = io_a[15:4] == 12'h004 && io_a[3:0] <= 4'h8, a_pal = io_a[15:5] == 11'h005;
  wire        a_word = io_a[15:12] == 4'h1, a_byte = io_a[15:14] == 2'b01, a_win = io_a[15];
  wire        a_frame = a_word || a_byte || a_win;
  assign      sel = a_reg || a_pal || a_frame;
  wire        wr = io_v && io_we, r_wr = wr && a_reg;
  reg  [14:0] ctl = 15'h0071;
  reg  [13:0] cur = 0;
  reg  [2:0]  mode = 0;
  reg  [3:0]  pen = 1, paper = 0;
  reg  [1:0]  kind = 0;
  reg  [2:0]  act = 0;
  reg  [16:0] wstart = 0;
  reg  [19:0] dstart = 0;                      // {the pixel within the eight, the eight}
  reg  [11:0] border = 0;
  reg  [15:0] flash = 16'h1919;
  reg         need2 = 1'b0;                    // the pen's action reads first
  reg  [11:0] pal [0:31];
  reg  [1:0]  vb_s = 0;
  reg         vblank = 0;
  integer     k;
  initial for (k = 0; k < 32; k = k + 1) pal[k] = {12{k[3:0] == 4'd1}};
  assign      sig = mode >= 3'd5;
  assign      rmw = need2 || (wr && io_a == 16'h0043);
  wire [14:0] ctl_n = {io_wd[14:12], 1'b0, io_wd[10:8], 1'b0, io_wd[6:4], 2'b0, io_wd[1:0]};
  always @(posedge clk) begin
    vb_s <= {vb_s[0], vblank};
    if (rst) begin
      ctl <= 15'h0071; cur <= 0; mode <= 0; {pen, paper, kind, act, need2} <= {4'd1, 4'd0, 2'd0, 3'd0, 1'b0};
      dstart <= 0; wstart <= 0; border <= 0; flash <= 16'h1919;
      for (k = 0; k < 32; k = k + 1) pal[k] <= {12{k[3:0] == 4'd1}};
    end else begin
      if (r_wr) case (io_a[3:0])
        4'h0: begin
          ctl <= ctl_n;
          if (ctl_n[6:4] != ctl[6:4])     {pal[1], pal[17]} <= {2{c12(ctl_n[6:4])}};
          if (ctl_n[10:8] != ctl[10:8])   {pal[0], pal[16]} <= {2{c12(ctl_n[10:8])}};
          if (ctl_n[14:12] != ctl[14:12]) border <= c12(ctl_n[14:12]);
        end
        4'h1: cur <= io_wd[13:0];
        4'h2: mode <= io_wd[2:0];
        4'h3: begin
          {act, kind, paper, pen} <= {io_wd[22:20], io_wd[17:16], io_wd[11:8], io_wd[3:0]};
          need2 <= io_wd[17:16] == 2'd2 && (io_wd[22:20] == 3'd3 || io_wd[22:20] == 3'd4);
        end
        4'h4: dstart <= {io_wd[22:20], io_wd[16:0]};
        4'h5: border <= io_wd[11:0];
        4'h7: wstart <= io_wd[16:0];
        4'h8: flash <= io_wd[15:0];
        default: ;
      endcase
      if (wr && a_pal) pal[io_a[4:0]] <= io_wd[11:0];
    end
  end

  // ---------------------------------------------------------------- the CPU side: the frame, in three steps
  // 1: the address in eights of pixels (g) or words, and the access, from io_a
  wire [1:0]  d = dep(mode);
  reg         v1 = 0, we1 = 0, reg1 = 0;
  reg  [1:0]  d1 = 0;                          // log2 of the bits a pixel that the access has (a byte's 0)
  reg  [16:0] g1 = 0;
  reg  [31:0] wd1 = 0, rq1 = 0;
  reg         win1 = 0;
  wire [31:0] rq = a_pal ? {20'h0, pal[io_a[4:0]]} :
                   io_a[3:0] == 4'h0 ? {vb_s[1], 16'h0, ctl} : io_a[3:0] == 4'h1 ? {18'h0, cur} :
                   io_a[3:0] == 4'h2 ? {29'h0, mode} : io_a[3:0] == 4'h3 ? {9'h0, act, 2'b0, kind, 4'h0, paper, 4'h0, pen} :
                   io_a[3:0] == 4'h4 ? {9'h0, dstart[19:17], 3'h0, dstart[16:0]} : io_a[3:0] == 4'h5 ? {20'h0, border} :
                   io_a[3:0] == 4'h6 ? (32'h1 << (AW + 8)) + 32'd8 : io_a[3:0] == 4'h7 ? {15'h0, wstart} : {16'h0, flash};
  always @(posedge clk) begin
    v1    <= io_v && a_frame && !rst;
    more  <= io_v && !io_we && sel && !rst;
    we1   <= io_we;
    win1  <= a_win;
    reg1  <= !a_frame;
    d1    <= a_win ? d : a_word ? 2'd2 : 2'd0;
    g1    <= a_win ? {2'b0, io_a[14:0]} + wstart : a_word ? {5'h0, io_a[11:0]} : {3'h0, io_a[13:0]};
    wd1   <= io_wd;
    rq1   <= rq;
  end
  // 2: the RAM: which bits are written, and with what; or the read
  wire [16:0] w1 = d1 == 2'd0 ? g1 >> 2 : d1 == 2'd1 ? g1 >> 1 : g1;
  wire [1:0]  k1 = win1 ? kind : 2'd0;
  wire        pen1 = k1 == 2'd2;
  wire [31:0] en1, val1;                       // the bits to change, and their new values (or, for EOR and invert, a 1 to invert)
  genvar i;
  generate for (i = 0; i < 32; i = i + 1) begin : bitn
    // bit i of the word: as part of a byte, a pair of bytes or a word, its pixel (7 the leftmost) and bit of the pixel
    wire       lane = d1 == 2'd0 ? g1[1:0] == 3 - i / 8 : d1 == 2'd1 ? g1[0] == 1 - i / 16 : 1'b1;
    wire       on = d1 == 2'd0 ? wd1[i % 8] : d1 == 2'd1 ? wd1[(i % 16) / 2] : wd1[i / 4];
    wire       raw = d1 == 2'd0 ? wd1[i % 8] : d1 == 2'd1 ? wd1[i % 16] : wd1[i];
    wire       pb = d1 == 2'd0 ? pen[0] : d1 == 2'd1 ? pen[i % 2] : pen[i % 4];
    wire       qb = d1 == 2'd0 ? paper[0] : d1 == 2'd1 ? paper[i % 2] : paper[i % 4];
    assign en1[i]  = lane && (!pen1 ? k1 != 2'd3 : on && (act == 3'd0 || (act == 3'd1 && pb) || (act == 3'd2 && !pb) ||
                                                           (act == 3'd3 && pb) || act == 3'd4));
    assign val1[i] = k1 == 2'd0 ? raw : k1 == 2'd1 ? (on ? pb : qb) : act == 3'd4 || pb;
  end endgenerate
  // 3: EOR and invert: the write, from what was read. The cycle after has no access in step 2 (rmw)
  reg         two = 1'b0;
  reg  [AW-1:0] a2 = 0;
  reg  [31:0] en2 = 0;
  reg         reg2 = 0;
  reg  [1:0]  d2 = 0, l2 = 0;
  reg  [31:0] rq2 = 0;
  wire        first = v1 && we1 && pen1 && need2;
  wire [AW-1:0] ra = two ? a2 : w1[AW-1:0];
  wire [31:0] cq, dq;
  wire [31:0] wen = two ? en2 : v1 && we1 && !first ? en1 : 32'h0, wval = two ? ~cq : val1;
  always @(posedge clk) begin
    two <= first;
    a2  <= w1[AW-1:0];
    en2 <= en1;
    {reg2, d2, l2, rq2} <= {reg1, d1, g1[1:0], rq1};
  end
  always @* rdata = reg2 ? rq2 : d2 == 2'd0 ? {24'h0, cq[8 * (3 - l2) +: 8]} : d2 == 2'd1 ? {16'h0, l2[0] ? cq[15:0] : cq[31:16]} : cq;

  wire [AW-1:0] da;
  generate for (i = 0; i < 32; i = i + 1) begin : fr
    (* no_rw_check *) reg ram [0:(1 << AW) - 1];
    reg c = 0, q = 0;
`ifndef SYNTHESIS
    integer j;
    initial for (j = 0; j < (1 << AW); j = j + 1) ram[j] = 1'b0;    // as block RAM starts
`endif
    always @(posedge clk)
      if (wen[i]) ram[ra] <= wval[i];
      else c <= ram[ra];
    always @(posedge pclk) q <= ram[da];
    assign cq[i] = c;
    assign dq[i] = q;
  end endgenerate

  // ---------------------------------------------------------------- the display side
  // what crosses from clk: each value is used once it has been sampled the same twice
  reg  [2:0]  m0 = 0, m1 = 0, m = 0;
  reg  [19:0] s0 = 0, s1 = 0, st = 0;          // the display start: st's bits 19-17 the fine scroll
  reg  [13:0] u0 = 0, u = 0;
  reg  [1:0]  on0 = 0, on = 0;
  reg  [11:0] bd0 = 0, bd = 0;
  // the mode: its signal's timing, and its frame's size, scale and place
  wire        g = m >= 3'd5;                   // 720 x 400
  wire [10:0] HA = g ? 11'd720 : 11'd1024, HS0 = g ? 11'd738 : 11'd1048, HS1 = g ? 11'd846 : 11'd1184, HT = g ? 11'd900 : 11'd1344;
  wire [9:0]  VA = g ? 10'd400 : 10'd768, VS0 = g ? 10'd411 : 10'd770, VS1 = g ? 10'd413 : 10'd776, VT = g ? 10'd449 : 10'd806;
  wire [10:0] X0 = g ? 11'd40 : m <= 3'd1 ? 11'd0 : 11'd32, X1 = HA - X0;
  wire [2:0]  SX = g ? 3'd0 : m <= 3'd1 ? 3'd1 : m == 3'd4 ? 3'd5 : 3'd2;     // less 1
  wire [1:0]  SY = m == 3'd7 ? 2'd1 : g ? 2'd0 : 2'd2;                        // less 1
  wire [6:0]  WG = g ? 7'd80 : m <= 3'd1 ? 7'd64 : m == 3'd4 ? 7'd20 : 7'd40; // eights of pixels a line
  wire [1:0]  dm = dep(m);
  reg  [10:0] hc = 0;
  reg  [9:0]  vc = 0;
  // in step: 1 the place in the frame; 2 the frame's word; 2b it registered (22/12/2026: the load's shift, with the fine
  // scroll, from a register rather than the block RAM, for the pixel clock's Fmax); 3 the shift register; 4 the ink's
  // colour; 5 the outputs
  reg         hs1 = 0, vs1 = 0, de1 = 0, wi1 = 0, hs2 = 0, vs2 = 0, de2 = 0, wi2 = 0, hs3 = 0, vs3 = 0, de3 = 0, wi3 = 0;
  reg         hs4 = 0, vs4 = 0, de4 = 0, wi4 = 0;
  reg  [16:0] lb = 0, gx = 0;                  // the line's first eight pixels; the present eight
  reg  [2:0]  xs = 0, px = 0;
  reg         lf = 0;                          // the line's first pixel: its eight loaded at once, px pixels in
  reg  [1:0]  ys = 0;
  reg  [8:0]  ln = 0;
  reg  [6:0]  cx = 0;
  reg         ld2 = 0, sf2 = 0, cm2 = 0, cm3 = 0;
  reg         hsb = 0, vsb = 0, deb = 0, wib = 0, cmb = 0, ldb = 0, sfb = 0;
  reg  [4:0]  sab = 0;
  reg  [31:0] dqb = 0;
  reg  [4:0]  sa2 = 0;                         // the load's shift: the eight's place in the word, and the fine scroll
  reg  [31:0] sh = 0;
  reg  [BLINK:0] fcnt = 0;
  reg  [7:0]  fl = 0;
  reg         ph = 0;                          // the inks' second colours
  reg  [15:0] f0 = 16'h1919;
  reg  [11:0] col = 0;
  reg         vs_took = 0;                     // the display start has been taken in this blanking
  wire [16:0] wx = dm == 2'd0 ? gx >> 2 : dm == 2'd1 ? gx >> 1 : gx;
  assign      da = wx[AW-1:0];
  wire [3:0]  ink = dm == 2'd0 ? {3'h0, sh[31] ^ cm3} : dm == 2'd1 ? {2'h0, sh[31:30] ^ {2{cm3}}} : sh[31:28] ^ {1'b0, {3{cm3}}};
  wire        eol = hc == HT - 11'd1;
  always @(posedge pclk) begin
    {m1, m0} <= {m0, mode};
    {s1, s0} <= {s0, dstart};
    {u, u0} <= {u0, cur};
    {on, on0} <= {on0, ctl[1:0]};
    {bd, bd0} <= {bd0, border};
    f0 <= flash;
    if (m1 == m0 && m1 != m) begin             // another mode: from the top
      m <= m1; {hc, vc} <= 0;
      st <= s0;
    end else begin
      hc <= eol ? 11'd0 : hc + 11'd1;
      if (eol) vc <= vc == VT - 10'd1 ? 10'd0 : vc + 10'd1;
      if (vblank && s1 == s0 && !vs_took) st <= s1;
    end
    vs_took <= vblank && (vs_took || s1 == s0);
    vblank <= vc >= VA;
    if (hc == 0 && vc == 0) begin
      fcnt <= fcnt + 1'b1;
      if (fl <= 8'd1 || fl > (ph ? f0[15:8] : f0[7:0])) begin ph <= !ph; fl <= ph ? f0[7:0] : f0[15:8]; end else fl <= fl - 8'd1;
    end
    // 1
    hs1 <= hc >= HS0 && hc < HS1;
    if (hc == HS0) vs1 <= vc >= VS0 && vc < VS1;
    de1 <= hc < HA && vc < VA;
    wi1 <= hc >= X0 && hc < X1 && vc < VA;
    if (hc == X0) begin xs <= 0; px <= st[19:17]; lf <= 1'b1; cx <= 0; gx <= lb; end
    else if (xs == SX) begin
      xs <= 0; px <= px + 3'd1; lf <= 1'b0;
      if (px == 3'd7) begin gx <= gx + 17'd1; cx <= cx + 7'd1; end
    end else xs <= xs + 3'd1;
    if (m1 == m0 && m1 != m) begin ys <= 0; ln <= 0; lb <= s0[16:0]; end
    else if (eol) begin
      if (vc >= VA) begin ys <= 0; ln <= 0; lb <= st[16:0]; end
      else if (ys == SY) begin ys <= 0; ln <= ln + 9'd1; lb <= lb + {10'd0, WG}; end
      else ys <= ys + 2'd1;
    end
    // 2
    {hs2, vs2, de2, wi2} <= {hs1, vs1, de1, wi1};
    ld2 <= xs == 0 && (px == 0 || lf);
    sf2 <= xs == 0;
    sa2 <= dm == 2'd0 ? {gx[1:0], px} : dm == 2'd1 ? {gx[0], px, 1'b0} : {px, 2'b0};   // (px 0 but for a line's first)
    cm2 <= on[1] && !fcnt[BLINK] && ln[8:3] == u[13:8] && cx == (u[6:0] >= WG ? WG - 7'd1 : u[6:0]);
    // 2b
    {hsb, vsb, deb, wib, cmb, ldb, sfb, sab, dqb} <= {hs2, vs2, de2, wi2, cm2, ld2, sf2, sa2, dq};
    // 3
    {hs3, vs3, de3, wi3, cm3} <= {hsb, vsb, deb, wib, cmb};
    if (ldb) sh <= dqb << sab;
    else if (sfb) sh <= dm == 2'd0 ? sh << 1 : dm == 2'd1 ? sh << 2 : sh << 4;
    // 4
    {hs4, vs4, de4, wi4} <= {hs3, vs3, de3, wi3};
    col <= pal[{ph, ink}];
    // 5
    vid_rgb <= !de4 || !on[0] ? 12'h0 : wi4 ? col : bd;
    vid_hs  <= !hs4;                           // negative in both signals
    vid_vs  <= g ? vs4 : !vs4;                 // positive for 720 x 400
  end
endmodule
