// sdram_ctrl.v - SDRAM controller for the OPC7 system: one 32-bit word per access, for the Tang Nano
// 20K's in-package SDRAM (GW2AR-18: 64 Mbit as 2M x 32; 4 banks of 2048 rows of 256 columns).
//
// or a 16 bit part (DQW 16, 17/12/2026: the ULX3S's W9825G6KH, 4 banks of 8192 rows of 512 columns; AW 13):
// a word is then two columns, its low half first, so a row is still 256 words and the addresses map
// the same; each READ or WRITE below is two, in successive SDRAM cycles. Its refresh is 8192 rows in 64 ms: REF_NS.
//
// Interface: present addr (a word address, 21 bits), we and, for a write, wdata, and hold req high
// until ack, which is high for one cycle of clk: a write has been sent, or rdata holds the word read.
// Then req may be dropped or held for the next access. ready is high once the SDRAM is initialised.
// With burst high (a read only), the access reads the BURST words of the aligned block holding addr,
// in address order from the block's start: rvalid is high for one cycle with each word in rdata, and
// ack with the last (added 23/11/2026, for cache line fills). A single read has rvalid with its ack.
// A burst is one ACTIVATE, then a READ in each of BURST SDRAM cycles, the last with auto precharge (a
// block never crosses a row).
//
// Clocks: everything is on clk (CLK_KHZ), one clock domain. The SDRAM runs at clk / RATIO (RATIO 1
// or 2): the controller's state machine advances on every RATIO'th clk edge (en), so its commands are
// held for RATIO cycles of clk, and with RATIO 2 the CPU can run at twice the SDRAM's clock. The SDRAM
// timing below is in SDRAM cycles, worked out from CLK_KHZ and RATIO, so it is right at any frequency.
//
// The SDRAM clock: its rising edge comes SCLK_PH half cycles of clk after the enabled edge on which
// the controller sets a command (default RATIO, half an SDRAM cycle: the inverted clock). With GOWIN
// defined (the Tang Nano builds) it comes from an ODDR, a DDR output register in the pin's I/O cell,
// so its phase is set by the I/O cell, not by routing that changes from build to build; its D0 is
// output while clk is high and D1 while it is low, for the cycle after the edge that loads them (with
// RATIO 1 they are constant). Otherwise (simulation) a register pair does the same.
//
// Open-page (06/12/2026; closed-page before, every access an ACTIVATE and an auto precharge): each bank
// keeps its last row open. An access to a bank's open row is its READs or WRITE alone; a write to one
// is sent from idle, a single SDRAM cycle. Another row in the bank precharges the bank and activates
// the row, once the bank's timer (bwait) allows: tRAS and tRC from its ACTIVATE, tWR from its last
// WRITE. A refresh first precharges every bank (if any is open), once all their timers allow. The bank is the word address's bits
// 9:8, so each 256 words (a row's) is in the next bank: code, globals, heap and stack keep rows open
// in different banks. Read data is captured CAP_T
// cycles of clk after the READ command is registered (default 3 SDRAM cycles). With CAS latency 2 the
// SDRAM drives it tAC after its clock edge a cycle after the READ, half a cycle after clk's, plus the
// clock's and data's delays through the pins. On the Tang Nano 20K at 54 MHz (bring-up test,
// 22/11/2026) the data is valid from at most 2.5 cycles after the READ; 3 is used. For bring-up,
// rdata_e and rdata_l are the same word captured one SDRAM cycle earlier and later, and rdata_h and
// rdata_i half an SDRAM cycle earlier and later (with RATIO 1, on clk's falling edge).
//
// With CAP_NEG 1 (17/12/2026) rdata's capture is half a cycle of clk before CAP_T, on clk's falling edge, at no
// cost in cycles: with RATIO 1 bursts need a capture at 2.5 SDRAM cycles.
//
// Timing (ns, rounded up to SDRAM cycles; the values are a little above the usual -6/-7 parts'):
// tRCD and tRP 20 (and at least 2 cycles from ACTIVATE to READ or WRITE), tRC 66, tRAS 45, tRFC 70,
// tWR 15 (at least 2 cycles), tMRD 2 cycles. Refresh every 13 us (against 64 ms / 4096 = 15.6 us).
// Initialisation: INIT_US with NOPs, PRECHARGE ALL, 8 AUTO REFRESH, LOAD MODE (CAS latency CL, burst
// length 1).
module sdram_ctrl #(parameter CLK_KHZ = 54000, RATIO = 1, CL = 2, CAP_T = 3 * RATIO, SCLK_PH = RATIO,
                    INIT_US = 200, BURST = 8, DQW = 32, AW = 11, REF_NS = 13000, CAP_NEG = 0) (
  input clk, input rst_n,
  input req, input we, input burst, input [20:0] addr, input [31:0] wdata, input wmask,
  output reg ack = 1'b0, output reg rvalid = 1'b0, output reg [31:0] rdata = 0, output reg [31:0] rdata_e = 0, output reg [31:0] rdata_l = 0,
  output reg [31:0] rdata_h = 0, output reg [31:0] rdata_i = 0,
  output ready,
  output sdram_clk, output sdram_cke, output sdram_cs_n, output sdram_ras_n, output sdram_cas_n,
  output sdram_we_n, output reg [AW-1:0] sdram_addr = 0, output reg [1:0] sdram_ba = 0, output [DQW/8-1:0] sdram_dqm,
  inout [DQW-1:0] sdram_dq);

  // the SDRAM's timing in its cycles
  localparam integer P_PS = (1000000000 / CLK_KHZ) * RATIO;          // its clock period, ps
  function integer cyc(input integer ns); cyc = (ns * 1000 + P_PS - 1) / P_PS; endfunction
  function integer max2(input integer a, input integer b); max2 = a > b ? a : b; endfunction
  localparam integer T_RCD = max2(2, cyc(20)), T_RP = cyc(20), T_RC = cyc(66), T_RAS = cyc(45),
                     T_RFC = cyc(70), T_WR = max2(2, cyc(15)), T_MRD = 2,
                     CAP_C = (CAP_T + RATIO - 1) / RATIO,             // the capture, in SDRAM cycles
                     REF_CYCLES = REF_NS * 1000 / P_PS,
                     INIT_CYCLES = INIT_US * (CLK_KHZ / RATIO) / 1000;

  localparam [3:0] C_NOP = 4'b0111, C_ACT = 4'b0011, C_READ = 4'b0101, C_WRITE = 4'b0100,
                   C_PRE = 4'b0010, C_REF = 4'b0001, C_MRS = 4'b0000;
  localparam S_INIT = 0, S_PRE = 1, S_IREF = 2, S_MRS = 3, S_IDLE = 4, S_RW = 5, S_WAIT = 6, S_REF = 7,
             S_PRE1 = 8, S_ACT1 = 9, S_PREALL = 10, S_W2 = 11;
  // the SDRAM cycles from a bank's ACTIVATE, and from its last WRITE, to a PRECHARGE
  localparam integer W_ACT = max2(T_RAS, T_RC - T_RP), W_WRP = T_WR + 1;

  reg  [3:0]  cmd = C_NOP;
  reg  [3:0]  state = S_INIT, next = S_INIT;
  reg  [3:0]  bopen = 4'b0000;             // each bank's row is open
  reg  [10:0] brow [0:3];                  // and which
  reg  [3:0]  bwait [0:3];                 // the SDRAM cycles before each bank may be precharged
  initial for (bi = 0; bi < 4; bi = bi + 1) begin bwait[bi] = 0; brow[bi] = 0; end
  wire        pre_ok = bwait[0] == 0 && bwait[1] == 0 && bwait[2] == 0 && bwait[3] == 0;
  reg  [15:0] cnt = 0;                     // init delay, or the wait before next
  reg  [3:0]  irefs = 0;
  integer     bi;
  reg  [11:0] ref_cnt = 0;
  reg         ref_due = 1'b0, inited = 1'b0;
  localparam  W16 = DQW == 16, BW = $clog2(BURST) + W16;   // (a burst's beats: one a word, or two)
  localparam [BW-1:0] LAST1 = W16, LASTB = (BURST << W16) - 1;   // the last beat of a single access and of a burst
  reg         a_we = 1'b0, a_burst = 1'b0;
  reg  [BW-1:0] rd_k = 0, cap_k = 0;     // the burst's READs sent, and words captured (beats)
  reg  [20:0] a_addr = 0;
  reg  [31:0] a_wdata = 0, dq_out = 0;
  reg         dq_oe = 1'b0;
  // wmask (14/12/2026, the write protection): a write with every byte masked (DQM high), which the SDRAM
  // ignores; DQM is set with each WRITE's data and cleared with each READ (whose DQM latency is 2)
  reg         a_wmask = 1'b0, dqm_q = 1'b0;
  reg  [CAP_T+RATIO:0] rd_t = 0;           // bit n: a READ was registered n+1 cycles of clk ago

  // the clock enable: en is high in the last cycle of clk of each SDRAM cycle
  reg  [1:0]  tk = 0;
  wire        en = tk == RATIO - 1;
  wire [1:0]  tk_n = en ? 2'd0 : tk + 1'b1;   // tk in the next cycle
  always @(posedge clk) tk <= tk_n;

  // the SDRAM clock: half cycle h (0 to 2 RATIO - 1) after an enabled edge is high if it is one of the
  // RATIO half cycles from SCLK_PH
  function wave(input integer h); wave = ((h + 2 * RATIO - SCLK_PH) % (2 * RATIO)) < RATIO; endfunction
  wire        ck0 = wave(2 * tk_n), ck1 = wave(2 * tk_n + 1);
`ifdef GOWIN
  ODDR #(.INIT(1'b0)) sdram_clk_oddr(.D0(ck0), .D1(ck1), .TX(1'b0), .CLK(clk), .Q0(sdram_clk), .Q1());
`elsif ECP5
  ODDRX1F sdram_clk_oddr(.D0(ck0), .D1(ck1), .SCLK(clk), .RST(1'b0), .Q(sdram_clk));
`else
  reg         q0 = 1'b0, q1 = 1'b1;
  always @(posedge clk) {q0, q1} <= {ck0, ck1};
  assign sdram_clk = clk ? q0 : q1;
`endif
  assign sdram_cke = 1'b1;
  assign {sdram_cs_n, sdram_ras_n, sdram_cas_n, sdram_we_n} = cmd;
  assign sdram_dqm = {(DQW/8){dqm_q}};
  assign sdram_dq = dq_oe ? dq_out[DQW-1:0] : {DQW{1'bz}};
  assign ready = inited && state == S_IDLE;

  // the word address as bank, row and column: a row is 256 consecutive words, the next 256 in the next bank
  wire [1:0]  a_bank = a_addr[9:8];
  wire [10:0] a_row = a_addr[20:10];
  wire [7:0]  a_col = a_addr[7:0];
  wire [1:0]  r_bank = addr[9:8];          // (the request's, in idle)
  wire [10:0] r_row = addr[20:10];

  // a word's column address for beat k (A10 low: no auto precharge)
  function [10:0] col(input [7:0] c, input [BW-1:0] k);
    col = W16 ? {2'b00, c | (k >> 1), k[0]} : {3'b000, c | k};
  endfunction

  // the read data captures: cap(r) is register r with the bus's word, or its half shifted in from the top
  function [31:0] cap(input [31:0] r, input [DQW-1:0] q); cap = W16 ? {q[DQW-1 -: 16], r[31:16]} : q; endfunction
  generate if (RATIO == 1) begin : half_neg
    always @(negedge clk) begin             // the half-cycle captures, for bring-up
      if (rd_t[CAP_T-1]) rdata_h <= cap(rdata_h, sdram_dq);
      if (rd_t[CAP_T])   rdata_i <= cap(rdata_i, sdram_dq);
    end
  end else begin : half_pos
    always @(posedge clk) begin
      if (rd_t[CAP_T-2]) rdata_h <= cap(rdata_h, sdram_dq);
      if (rd_t[CAP_T])   rdata_i <= cap(rdata_i, sdram_dq);
    end
  end endgenerate
  reg  [DQW-1:0] dq_n = 0;
  always @(negedge clk) dq_n <= sdram_dq;
  wire [DQW-1:0] dq_c = CAP_NEG ? dq_n : sdram_dq;
  always @(posedge clk) begin
    ack <= 1'b0;
    rvalid <= 1'b0;
    rd_t <= {rd_t[CAP_T+RATIO-1:0], en && state == S_RW && !a_we};   // (set as the READ is registered)
    if (rd_t[CAP_T-RATIO-1]) rdata_e <= cap(rdata_e, sdram_dq);
    if (rd_t[CAP_T-1]) begin
      rdata <= cap(rdata, dq_c); rvalid <= !W16 || cap_k[0]; cap_k <= cap_k + 1'b1;
      if (cap_k == (a_burst ? LASTB : LAST1)) ack <= 1'b1;
    end
    if (rd_t[CAP_T+RATIO-1]) rdata_l <= cap(rdata_l, sdram_dq);
    if (!rst_n) begin
      state <= S_INIT; cnt <= 0; inited <= 1'b0; ref_due <= 1'b0; irefs <= 0; ref_cnt <= 0;
      for (bi = 0; bi < 4; bi = bi + 1) bwait[bi] <= 0;
      cmd <= C_NOP; dq_oe <= 1'b0;
    end else if (en) begin
      cmd <= C_NOP;
      dq_oe <= 1'b0;
      for (bi = 0; bi < 4; bi = bi + 1) if (bwait[bi] != 0) bwait[bi] <= bwait[bi] - 1'b1;
      if (ref_cnt == REF_CYCLES - 1) begin ref_cnt <= 0; ref_due <= 1'b1; end else ref_cnt <= ref_cnt + 1'b1;
      case (state)
        S_INIT: if (cnt == INIT_CYCLES) state <= S_PRE; else cnt <= cnt + 1'b1;
        S_PRE: begin                       // PRECHARGE ALL
          cmd <= C_PRE; sdram_addr <= 11'h400; bopen <= 4'b0000;
          cnt <= T_RP; next <= S_IREF; irefs <= 0; state <= S_WAIT;
        end
        S_IREF: begin                      // 8 AUTO REFRESH
          cmd <= C_REF; irefs <= irefs + 1'b1;
          cnt <= T_RFC; next <= irefs == 7 ? S_MRS : S_IREF; state <= S_WAIT;
        end
        S_MRS: begin                       // LOAD MODE: CAS latency CL, burst length 1, sequential
          cmd <= C_MRS; sdram_ba <= 2'b00; sdram_addr <= {4'b0000, CL[2:0], 4'b0000};
          cnt <= T_MRD; next <= S_IDLE; state <= S_WAIT; inited <= 1'b1;
        end
        S_IDLE:
          if (ref_due) begin
            if (bopen != 0) begin if (pre_ok) state <= S_PREALL; end
            else begin
              cmd <= C_REF; ref_due <= 1'b0;
              cnt <= T_RFC; next <= S_IDLE; state <= S_WAIT;
            end
          end else if (req && !ack) begin  // (the cycle of an ack, req is still the last access's)
            a_we <= we; a_burst <= burst && !we; a_wdata <= wdata; a_wmask <= wmask;
            a_addr <= burst && !we ? addr & ~(BURST - 1) : addr; rd_k <= 0; cap_k <= 0;
            if (bopen[r_bank] && brow[r_bank] == r_row) begin
              if (we) begin                // a write to an open row: now
                cmd <= C_WRITE; sdram_ba <= r_bank; sdram_addr <= col(addr[7:0], 0);
                dq_out <= wdata; dqm_q <= wmask; dq_oe <= 1'b1;
                if (W16) state <= S_W2; else ack <= 1'b1;
                if (bwait[r_bank] < W_WRP) bwait[r_bank] <= W_WRP;
              end else state <= S_RW;
            end else if (bopen[r_bank]) begin
              state <= S_PRE1;
            end else begin
              cmd <= C_ACT; sdram_ba <= r_bank; sdram_addr <= r_row;
              bopen[r_bank] <= 1'b1; brow[r_bank] <= r_row; bwait[r_bank] <= W_ACT;
              cnt <= T_RCD - 1; next <= S_RW; state <= S_WAIT;
            end
          end
        S_PRE1: if (bwait[a_bank] == 0) begin   // PRECHARGE the bank, then ACTIVATE the row
          cmd <= C_PRE; sdram_ba <= a_bank; sdram_addr <= 11'h000; bopen[a_bank] <= 1'b0;
          cnt <= T_RP; next <= S_ACT1; state <= S_WAIT;
        end
        S_ACT1: begin
          cmd <= C_ACT; sdram_ba <= a_bank; sdram_addr <= a_row;
          bopen[a_bank] <= 1'b1; brow[a_bank] <= a_row; bwait[a_bank] <= W_ACT;
          cnt <= T_RCD - 1; next <= S_RW; state <= S_WAIT;
        end
        S_PREALL: begin                    // PRECHARGE ALL, before a refresh
          cmd <= C_PRE; sdram_addr <= 11'h400; bopen <= 4'b0000;
          cnt <= T_RP; next <= S_IDLE; state <= S_WAIT;
        end
        S_RW: begin                        // READ or WRITE (the row stays open)
          cmd <= a_we ? C_WRITE : C_READ;
          sdram_ba <= a_bank; sdram_addr <= col(a_col, rd_k);
          if (!a_we) dqm_q <= 1'b0;
          if (a_we) begin dq_out <= a_wdata; dqm_q <= a_wmask; dq_oe <= 1'b1; if (!W16) ack <= 1'b1; if (bwait[a_bank] < W_WRP) bwait[a_bank] <= W_WRP; end
          rd_k <= rd_k + 1'b1;
          if (a_we) state <= W16 ? S_W2 : S_IDLE;
          else if (rd_k == (a_burst ? LASTB : LAST1)) begin
            cnt <= CAP_C + 2; next <= S_IDLE; state <= S_WAIT;   // the words captured, the bus free
          end
        end
        S_W2: begin                        // a 16 bit part: the WRITE of the word's high half
          cmd <= C_WRITE; sdram_ba <= a_bank; sdram_addr <= col(a_col, 1);
          dq_out <= a_wdata >> 16; dqm_q <= a_wmask; dq_oe <= 1'b1; ack <= 1'b1; bwait[a_bank] <= bwait[a_bank] < W_WRP ? W_WRP : bwait[a_bank] - 1'b1;
          state <= S_IDLE;
        end
        S_WAIT: if (cnt <= 1) state <= next; else cnt <= cnt - 1'b1;
        default: state <= S_IDLE;
      endcase
    end
  end
endmodule
