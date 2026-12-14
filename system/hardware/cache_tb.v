// cache_tb.v - random test of the caches (opc7_cache.v) and their memory side (opc7_memsys.v, with
// sdram_ctrl.v and the SDRAM model sdram_model.v), 81 MHz with the SDRAM at 40.5.
// Both cache ports are driven by opc7hpcpu.v's port rules: a request is taken at an edge where its
// wait is low, and the reply is valid in the first later cycle with wait low, and must hold until the
// next request is taken. Every reply is checked against ref, a copy of what memory should hold.
// - The data port does random loads and stores over 3 x 4K words (so lines conflict in the 4K word
//   data cache), often a load of the word just stored (the bypass), and now and then invalidates the
//   data cache.
// - The instruction port reads 3 x 4K words of "code" (the instruction cache is 4K words), which the data port doesn't write, except in
//   a code phase: the instruction port stops, the data port writes new code words, the instruction
//   cache is invalidated (as the loader's g does), and the instruction port reads on, checked against
//   the new words.
// - The instruction port also reads the boot ROM (below 0x1000, filled from a ROM here); the data port
//   reads and writes the RAM there (since 14/12/2026 the ROM is code only), with a random protection
//   bit (prot) at each store: a protected store there is ignored (memsys masks it at the SDRAM, the
//   data cache doesn't update its line). Both ports start before the SDRAM is ready.
// Run (in system/): iverilog -o build/cache_sim hardware/cache_tb.v hardware/opc7_cache.v hardware/opc7_memsys.v hardware/sdram_ctrl.v hardware/sdram_model.v
// (-P cache_tb.IWAYS=1 or -P cache_tb.DWAYS=2 for the other caches: the instruction cache is 2-way, the
// data cache direct mapped, by default), then vvp -n build/cache_sim [+seed=S +drate=P]. +cycles=N (default 300000), +seed=S, +drate=P (the data port's request rate, percent: default 75;
// 35% of requests are stores). Prints the counts and PASS, or the first errors and FAIL.
`timescale 1ns / 1ps
module cache_tb;
  parameter CLK_KHZ = 81000, RATIO = 2, CAP_T = 5, IWAYS = 2, DWAYS = 1;   // ways (opc7_cache.v's WAYS)
  reg clk = 0;
  always #(500000.0 / CLK_KHZ) clk = !clk;
  reg rst_n = 0;
  wire sclk, scke, scs_n, sras_n, scas_n, swe_n;
  wire [10:0] saddr; wire [1:0] sba; wire [3:0] sdqm; wire [31:0] sdq;

  // the two ports
  reg         i_req = 0, d_req = 0, d_we = 0, i_inv = 0, d_inv = 0, d_p = 0;
  reg  [19:0] i_a = 0, d_a = 0;
  reg  [31:0] d_wd = 0;
  wire        iwait, dwait;
  wire [31:0] i_rd, d_rd;
  wire        i_take = i_req && !iwait, d_take = d_req && !dwait;
  wire        i_freq, d_freq, i_fv, i_fd, d_fv, d_fd, w_push, w_full, w_empty, ready;
  wire [19:0] i_fa, d_fa, w_a;
  wire [31:0] f_data, w_d;
  wire [11:0] rom_a;
  reg  [31:0] rom [0:4095], rom_q = 0;
  always @(posedge clk) rom_q <= rom[rom_a];
  opc7_cache #(.SIZE_AW(12), .WAYS(IWAYS), .WRITE(0)) icache(.clk(clk), .rst_n(rst_n), .cpu_rst(1'b0), .inv(i_inv), .xwait(1'b0),
    .take(i_take), .addr(i_a), .we(1'b0), .wdata(32'h0), .prot(1'b0), .wait_o(iwait), .rdata(i_rd),
    .f_req(i_freq), .f_addr(i_fa), .f_valid(i_fv), .f_done(i_fd), .f_data(f_data),
    .w_push(), .w_addr(), .w_data(), .w_full(1'b0));
  opc7_cache #(.SIZE_AW(12), .WAYS(DWAYS), .WRITE(1)) dcache(.clk(clk), .rst_n(rst_n), .cpu_rst(1'b0), .inv(d_inv), .xwait(1'b0),
    .take(d_take), .addr(d_a), .we(d_we), .wdata(d_wd), .prot(d_p), .wait_o(dwait), .rdata(d_rd),
    .f_req(d_freq), .f_addr(d_fa), .f_valid(d_fv), .f_done(d_fd), .f_data(f_data),
    .w_push(w_push), .w_addr(w_a), .w_data(w_d), .w_full(w_full));
  wire        w_drop;
  opc7_memsys #(.CLK_KHZ(CLK_KHZ), .RATIO(RATIO), .CAP_T(CAP_T), .INIT_US(110), .WP_AW(12)) mem(
    .clk(clk), .rst_n(rst_n), .i_req(i_freq), .i_addr(i_fa), .i_valid(i_fv), .i_done(i_fd),
    .d_req(d_freq), .d_addr(d_fa), .d_valid(d_fv), .d_done(d_fd), .rdata(f_data),
    .w_push(w_push), .w_addr(w_a), .w_data(w_d), .w_prot(d_p), .w_drop(w_drop), .w_full(w_full), .w_empty(w_empty), .rom_addr(rom_a), .rom_data(rom_q), .ready(ready),
    .sdram_clk(sclk), .sdram_cke(scke), .sdram_cs_n(scs_n), .sdram_ras_n(sras_n), .sdram_cas_n(scas_n),
    .sdram_we_n(swe_n), .sdram_addr(saddr), .sdram_ba(sba), .sdram_dqm(sdqm), .sdram_dq(sdq));
  sdram_model #(.T_CLK(4.0)) sdram(.clk(sclk), .cke(scke), .cs_n(scs_n), .ras_n(sras_n), .cas_n(scas_n),
    .we_n(swe_n), .addr(saddr), .ba(sba), .dqm(sdqm), .dq(sdq));

  // what memory should hold (the regions used), as the SDRAM model starts: zero
  reg  [31:0] ref [0:(1 << 20) - 1];
  integer k;
  initial begin
    for (k = 0; k < (1 << 20); k = k + 1) ref[k] = 0;
    for (k = 0; k < 4096; k = k + 1) rom[k] = 32'hC0DE0000 ^ (k * 32'h10003);   // (ref: the RAM there, 0)
  end

  localparam D_BASE = 20'h20000, D_SPAN = 3 * 4096, I_BASE = 20'h40000, I_SPAN = 3 * 4096;
  integer cycles = 300000, seed = 1, drate = 75, cyc = 0, errors = 0;
  integer n_ld = 0, n_st = 0, n_if = 0, n_byp = 0, n_dinv = 0, n_code = 0, n_iwait = 0, n_dwait = 0, n_romi = 0, n_romd = 0, n_roms = 0, n_drop = 0;
  // pending replies: the expected word, and the reply held until the next take
  reg         i_pend = 0, d_pend = 0, i_held = 0;
  reg  [31:0] i_exp = 0, d_exp = 0, i_last = 0;
  reg  [19:0] i_pa = 0, d_pa = 0, last_st = D_BASE;
  integer     code_left = 0;                    // > 0: in a code phase, stores to write into the code
  reg         code_inv = 0, i_tk = 0, d_tk = 0;                     // the code is written: invalidate, then fetch again
  task fail(input [8*40-1:0] what, input [19:0] a, input [31:0] got, input [31:0] exp); begin
    errors = errors + 1;
    if (errors <= 10) $display("cache_tb: ERROR cycle %0d %0s at %05x: got %08x, expected %08x", cyc, what, a, got, exp);
  end endtask

  function [19:0] d_addr_rand(input integer r);
    d_addr_rand = D_BASE + (r % D_SPAN);
  endfunction

  initial begin
    if (!$value$plusargs("cycles=%d", cycles)) cycles = 300000;
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    if (!$value$plusargs("drate=%d", drate)) drate = 75;
    k = $random(seed);
    repeat (5) @(posedge clk); rst_n = 1;
    @(negedge clk);
    while (cyc < cycles) begin
      // replies (the outputs of the last edge, seen in this cycle)
      if (i_pend && !iwait) begin
        if (i_rd !== i_exp) fail("ifetch", i_pa, i_rd, i_exp);
        i_pend = 0; i_held = 1; i_last = i_rd;
      end else if (i_held && !i_pend && i_rd !== i_last) fail("ifetch reply not held", i_pa, i_rd, i_last);
      if (d_pend && !dwait) begin
        if (d_rd !== d_exp) fail("load", d_pa, d_rd, d_exp);
        d_pend = 0;
      end
      n_iwait = n_iwait + iwait; n_dwait = n_dwait + dwait;
      // this cycle's requests (taken at the next edge if the wait is low; held while it is high)
      i_inv = 0; d_inv = 0;
      // while a port waits the CPU may put anything on its address lines (and an ignored fetch
      // request; no data request), so the testbench does
      if (iwait) begin i_req = $random(seed) & 1; i_a = $random(seed); end
      if (dwait) begin d_req = 0; d_a = $random(seed); d_we = $random(seed) & 1; d_wd = $random(seed); end
      if (!iwait) begin
        i_req = code_left == 0 && !code_inv && ($random(seed) & 3) != 0;
        i_a = I_BASE + ($unsigned($random(seed)) % I_SPAN);
        if (($random(seed) & 15) != 0) i_a = i_pa + 1;    // mostly sequential
        if (i_a >= 4096 && (i_a >= I_BASE + I_SPAN || i_a < I_BASE)) i_a = I_BASE;
        if (($random(seed) & 63) == 0) i_a = $random(seed) & 12'hFFF;      // the ROM
      end
      if (!dwait) begin
        d_req = $unsigned($random(seed)) % 100 < drate;
        d_we = $unsigned($random(seed)) % 100 < 35;
        d_a = d_addr_rand($unsigned($random(seed)));
        if (($random(seed) & 7) != 0) begin             // mostly near the last access (a frame)
          d_a = d_pa + ($random(seed) % 24);
          if (d_a >= 4096 && d_a < D_BASE || d_a >= D_BASE + D_SPAN) d_a = D_BASE + 100;
        end
        d_wd = $random(seed);
        if (!d_we && ($random(seed) & 3) == 0) d_a = last_st;
        if (($random(seed) & 31) == 0) d_a = $random(seed) & 12'hFFF;      // the low RAM (protected: ignored)
        d_p = $random(seed) & 1;
        if (code_left > 0) begin d_req = 1; d_we = 1; d_a = I_BASE + ($unsigned($random(seed)) % I_SPAN); end
        if (code_inv && !d_pend) begin d_req = 0; end
      end
      // the code phase's invalidation, as the loader's OUT (taken like a data port request)
      if (code_inv && !d_req && !dwait && !i_pend) begin
        i_inv = 1; code_inv = 0;
      end else if (code_left == 0 && !code_inv && !i_pend && !i_req && ($unsigned($random(seed)) % 3000) == 0) begin
        code_left = 1 + $unsigned($random(seed)) % 200; n_code = n_code + 1;
      end
      if (!dwait && !d_req && ($unsigned($random(seed)) % 5000) == 0) begin d_inv = 1; n_dinv = n_dinv + 1; end
      i_tk = i_req && !iwait; d_tk = d_req && !dwait;   // (the waits don't depend on this cycle's requests)
      @(posedge clk); #0.1;
      // what was taken at this edge
      if (i_tk) begin
        i_pend = 1; i_held = 0; i_pa = i_a; i_exp = i_a < 4096 ? rom[i_a] : ref[i_a]; n_if = n_if + 1; n_romi = n_romi + (i_a < 4096);
      end
      if (d_tk) begin
        if (d_we) begin
          if (d_a >= 4096 || !d_p) ref[d_a] = d_wd; if (d_a < 4096) n_roms = n_roms + 1;
          last_st = d_a; n_st = n_st + 1;
          if (code_left > 0) begin code_left = code_left - 1; if (code_left == 0) code_inv = 1; end
        end else begin d_pend = 1; d_exp = ref[d_a]; n_romd = n_romd + (d_a < 4096); n_ld = n_ld + 1; n_byp = n_byp + (d_a == last_st); end
        if (code_left == 0) d_pa = d_a;
      end
      @(negedge clk);
      n_drop = n_drop + w_drop;
      cyc = cyc + 1;
    end
    $display("cache_tb: below 0x1000: %0d ROM fetches; RAM %0d loads, %0d stores (%0d dropped, protected)", n_romi, n_romd, n_roms, n_drop);
    $display("cache_tb: %0d cycles, %0d fetches, %0d loads (%0d of a word just stored), %0d stores, %0d code phases, %0d D invalidations; iwait %0d, dwait %0d cycles; model errors %0d",
             cyc, n_if, n_ld, n_byp, n_st, n_code, n_dinv, n_iwait, n_dwait, sdram.errors);
    if (errors == 0 && sdram.errors == 0) $display("cache_tb: PASS");
    else $display("cache_tb: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
