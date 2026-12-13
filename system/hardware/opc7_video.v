// opc7_video.v - monochrome display for the OPC7 system (24/11/2026): a 512 x 256 frame in block RAM (8
// of the GW2A's), in I/O space, and the VGA timing that shows it. Not a cached address: OUT and IN reach
// the frame directly.
//
// CPU side (clk, the system's registered I/O: io_v for one cycle with io_we, io_a and io_wd):
//   0x0040         control: bit 0 display on, bit 1 cursor shown, bits 6-4 foreground, 10-8 background,
//                  14-12 border, each {R, G, B}; reads the same, and bit 31 set during the vertical blanking. Reset: 0x0071
//                  (on, white on black, border black)
//   0x0041         cursor: col + 256 * row (13 bits), 8 x 8 cells: the text software's place, and where the
//                  cursor is shown, a cell inverted, blinking (2**BLINK frames on, as many off); a col of 64
//                  (a full line, see opc7sys_screen.s) shows as 63. Reset: 0
//   0x1000-0x1FFF  the frame by words, 16 words a line: the word at 16 * y + x / 32 has pixel x in bit
//                  31 - x % 32 (the leftmost pixel in the top bit)
//   0x4000-0x7FFF  the frame by bytes, 64 bytes a line: the byte at 64 * y + x / 8 (bits 7-0 of the word
//                  written or read; the leftmost pixel in bit 7). Byte 0 of a word is its bits 31-24.
// sel is high in a cycle of an I/O address of this module. A read's word is in rdata in the next cycle
// (the cycle after io_v), as the block RAM gives it, for the system to register: a frame IN takes a
// cycle more than other I/O.
//
// Display side (pclk, with pce a clock enable: pclk may be clk, or another clock, as the frame is a dual
// clock RAM; the control bits cross through synchronisers). MODE 1: 1024 x 768 at 60 Hz, 65 MHz pixel
// clock (64.8 from the Tang Nano's PLL), each frame pixel 2 x 3, filling the screen; syncs negative.
// MODE 0: 800 x 600 at 56 Hz, 36 MHz, each frame pixel 1 x 2, with a border, syncs positive. MODE 3
// (13/12/2026, a trial, for the ECP5's 640-wide modes): 720 x 400 at 70 Hz, 28.322 MHz (28.35 from the
// Tang Nano's PLL), each frame pixel 1 x 1, with a border; horizontal sync negative, vertical positive
// (the VGA text mode). Monitors take 640 x 400 at 70 Hz to be this too, and sample it at 720 a line;
// tried on both: a true 720 x 400 is much sharper. VESA timings in all; the vertical sync changes at the leading edge of a horizontal sync. Every output is from a register
// and all are delayed alike.
module opc7_video #(parameter MODE = 1, BLINK = 4) (
  input clk, input rst, input io_v, input io_we, input [15:0] io_a, input [31:0] io_wd,
  output sel, output [31:0] rdata,
  input pclk, input pce,
  output reg vid_r, output reg vid_g, output reg vid_b, output reg vid_hs, output reg vid_vs);

  // the timing: active, front porch, sync, back porch; the syncs' level when active; the frame's pixel
  // size and place
  localparam M3 = MODE == 3, M1 = MODE == 1;
  localparam HA = M3 ? 720 : M1 ? 1024 : 800, HF = M3 ? 18 : 24, HS = M3 ? 108 : M1 ? 136 : 72, HB = M3 ? 54 : M1 ? 160 : 128;
  localparam VA = M3 ? 400 : M1 ? 768 : 600,  VF = M3 ? 12 : M1 ? 3 : 1, VS = M3 ? 2 : M1 ? 6 : 2, VB = M3 ? 35 : M1 ? 29 : 22;
  localparam HPOL = M1 || M3 ? 1'b0 : 1'b1, VPOL = M1 ? 1'b0 : 1'b1;
  localparam SX = M1 ? 2 : 1, SY = M3 ? 1 : M1 ? 3 : 2;
  localparam X0 = (HA - 512 * SX) / 2, X1 = X0 + 512 * SX, Y0 = (VA - 256 * SY) / 2, Y1 = Y0 + 256 * SY;
  localparam HT = HA + HF + HS + HB, VT = VA + VF + VS + VB;

  // the CPU side
  wire        a_ctl = io_a == 16'h0040, a_cur = io_a == 16'h0041, a_word = io_a[15:12] == 4'h1, a_byte = io_a[15:14] == 2'b01;
  assign      sel = a_ctl || a_cur || a_word || a_byte;
  wire [11:0] fa = a_byte ? io_a[13:2] : io_a[11:0];
  wire        f_wr = io_v && io_we && (a_word || a_byte);
  wire [3:0]  lane = a_byte ? 4'b1000 >> io_a[1:0] : 4'b1111;        // lane 3 is bits 31-24
  wire [31:0] fd = a_byte ? {4{io_wd[7:0]}} : io_wd;
  reg  [14:0] ctl = 15'h0071;
  reg  [12:0] cur = 13'h0;
  reg  [1:0]  vb_s = 2'b0, r_byte = 2'b0;
  reg         r_ctl = 1'b0, r_cur = 1'b0, r_isb = 1'b0;
  always @(posedge clk) begin
    if (rst) ctl <= 15'h0071;
    else if (io_v && io_we && a_ctl) ctl <= {io_wd[14:12], 1'b0, io_wd[10:8], 1'b0, io_wd[6:4], 2'b0, io_wd[1:0]};
    if (rst) cur <= 13'h0;
    else if (io_v && io_we && a_cur) cur <= io_wd[12:0];
    vb_s <= {vb_s[0], vblank};
    {r_ctl, r_cur, r_isb, r_byte} <= {a_ctl, a_cur, a_byte, io_a[1:0]};
  end

  // the frame: four byte lanes, each a 4K x 8 RAM, one port for the CPU and one for the display
  wire [31:0] cq, dq;
  wire [11:0] da;
  genvar i;
  generate for (i = 0; i < 4; i = i + 1) begin : fr
    (* no_rw_check *) reg [7:0] ram [0:4095];
    reg  [7:0] c = 0, d = 0;
`ifndef SYNTHESIS
    integer k;
    initial for (k = 0; k < 4096; k = k + 1) ram[k] = 8'h0;    // as block RAM starts
`endif
    always @(posedge clk)
      if (f_wr && lane[i]) ram[fa] <= fd[8*i+:8];
      else c <= ram[fa];
    always @(posedge pclk) if (pce) d <= ram[da];
    assign cq[8*i+:8] = c;
    assign dq[8*i+:8] = d;
  end endgenerate
  assign rdata = r_ctl ? {vb_s[1], 16'h0, ctl} : r_cur ? {19'h0, cur} : r_isb ? {24'h0, cq[8*(3 - r_byte)+:8]} : cq;

  // the display side: the counters, then registers in step: 1 the place in the frame, 2 the frame's word
  // (from the RAM), 3 the shift register, 4 the outputs
  reg  [14:0] ct0 = 15'h0, ct = 15'h0;         // the control bits in pclk's domain
  reg  [10:0] hc = 0;
  reg  [9:0]  vc = 0;
  reg  [12:0] cu0 = 13'h0, cu = 13'h0;         // and the cursor
  reg  [BLINK:0] fcnt = 0;                     // frames
  reg         cm2 = 0, cm3 = 0;
  reg         hs1 = 0, vs1 = 0, de1 = 0, w1 = 0, hs2 = 0, vs2 = 0, de2 = 0, w2 = 0, ld2 = 0, sf2 = 0;
  reg         hs3 = 0, vs3 = 0, de3 = 0, w3 = 0, vblank = 0;
  reg  [8:0]  xp = 0;
  reg  [7:0]  ln = 0;
  reg  [1:0]  xs = 0, ys = 0;
  reg  [31:0] sh = 0;
  assign      da = {ln, xp[8:5]};
  wire [2:0]  col = !de3 || !ct[0] ? 3'b0 : !w3 ? ct[14:12] : sh[31] ^ cm3 ? ct[6:4] : ct[10:8];
  always @(posedge pclk) if (pce) begin
    {ct, ct0} <= {ct0, ctl};
    {cu, cu0} <= {cu0, cur};
    if (hc == 0 && vc == 0) fcnt <= fcnt + 1'b1;
    if (hc == HT - 1) begin hc <= 0; vc <= vc == VT - 1 ? 10'd0 : vc + 1'b1; end
    else hc <= hc + 1'b1;
    vblank <= vc >= VA;
    // 1
    hs1 <= hc >= HA + HF && hc < HA + HF + HS;
    if (hc == HA + HF) vs1 <= vc >= VA + VF - 1 && vc < VA + VF + VS - 1;
    de1 <= hc < HA && vc < VA;
    w1  <= hc >= X0 && hc < X1 && vc >= Y0 && vc < Y1;
    if (hc == X0) {xp, xs} <= 0;
    else if (xs == SX - 1) begin xs <= 0; xp <= xp + 1'b1; end
    else xs <= xs + 1'b1;
    if (hc == 0) begin
      if (vc == Y0) {ln, ys} <= 0;
      else if (ys == SY - 1) begin ys <= 0; ln <= ln + 1'b1; end
      else ys <= ys + 1'b1;
    end
    // 2
    {hs2, vs2, de2, w2} <= {hs1, vs1, de1, w1};
    ld2 <= xs == 0 && xp[4:0] == 0;
    sf2 <= xs == 0;
    cm2 <= ct[1] && !fcnt[BLINK] && ln[7:3] == cu[12:8] && xp[8:3] == (cu[6] ? 6'd63 : cu[5:0]);
    // 3
    {hs3, vs3, de3, w3, cm3} <= {hs2, vs2, de2, w2, cm2};
    if (ld2) sh <= dq; else if (sf2) sh <= {sh[30:0], 1'b0};
    // 4
    {vid_r, vid_g, vid_b} <= col;
    vid_hs <= hs3 ? HPOL : !HPOL;
    vid_vs <= vs3 ? VPOL : !VPOL;
  end
endmodule
