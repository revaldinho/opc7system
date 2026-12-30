// sys_tb.v - testbench for the OPC7 system (opc7hsys.v), run in a directory holding rom.hex and ram.hex
// (see sysimg.py). The RAM covers the whole address space (RAM_AW 20) and the UART runs at DIV clocks
// a bit (default 8, for speed). Characters the UART sends are decoded and written, except carriage
// returns, to uart.out (as the claude-tests .expected files are) and to stdout. Bytes in uart.in, if
// there is one, are sent to the UART's RX pin, each when its RX FIFO is empty. The run ends a few
// character times after the CPU halts with the TX FIFO empty, or after +maxcycles (default 200M).
// +resets=N then resets the system N more times, as the Tang Nano's button does, and runs the program
// again from the RAM it left (not from the image), with uart.in sent again from its start.
// +break_at=N holds the RX line low for 30 bit times from cycle N (after any byte being sent), a break,
// which resets the system into the boot loader; then uart.in is sent again from its start.
// With SDRAM 1 (iverilog -P sys_tb.SDRAM=1) the RAM is the SDRAM, through sdram_ctrl.v, with the model
// sdram_model.v (its clock delayed 4 ns, as on the Tang Nano 20K), loaded from ram.hex at the start;
// VIDEO 1 (and VMODE) adds the display; its picture is not checked here (video_tb.v does that), but
// +frame writes the frame at the end to frame.hex. A PS/2 keyboard sends ps2.in's bytes, if there is one.
// The CPU's second interrupt line (int2_n) is GPIO output bit 30, inverted: a program raises it by setting the
// bit and its handler clears it (int2test.s, 14/12/2026).
// An SD card (sdcard_model.v) holds the image sd.hex (SD_MB megabytes).
// with RATIO 2 (-P sys_tb.RATIO=2) the SDRAM runs at half the system clock (CLK_KHZ: by default
// 54000 x RATIO), capturing read data CAP_T system cycles after a READ (as the board build does).
// Everything here (rst_n, rx, the TX decoder, the cycle count and the end) works on the clock's falling
// edge, so that the design, on its rising edge, sees the inputs half a cycle after they change in any
// simulator: Icarus and Verilator (sysrun.sh SIM=verilator), which orders processes at an edge
// differently, then run a program to the same cycle.
`timescale 1ns / 1ps
module sys_tb;
  parameter DIV = 8, SDRAM = 0, CACHE = 1, RATIO = 1, CLK_KHZ = 54000 * RATIO, CAP_T = 3 * RATIO, VIDEO = 0, VMODE = 1;
  parameter MDC = 1;                             // the multiply/divide unit (0: none, 21/12/2026)
  parameter TICK_KHZ = CLK_KHZ;                  // the clock the timers report: lower for a faster tick
  parameter SD_MB = 8;                           // the SD card image's size (sd.hex)
  parameter DC_WAYS = 1;                         // the data cache's ways
  parameter IC_HASH = 0, DC_HASH = 0;           // hashed cache sets (opc7_cache.v's HASH: an experiment)
  parameter IC_WAYS = 2;                         // the instruction cache's ways (1: direct mapped, as before 05/12/2026)
  parameter IC_AW = 12, DC_AW = 12;              // the caches' sizes, 2**AW words
  parameter SD_TYPE = 0;                         // the card: 0 SDHC, 1 SDSC, 2 SDSC version 1 (sdcard_model.v)
  parameter SDW = 32, CAP_NEG = 0, WB = 4;                // the SDRAM's width: 16 for the ULX3S's part (17/12/2026), and sdram_ctrl.v's CAP_NEG
  localparam SAW = SDW == 16 ? 13 : 11;
  reg clk = 0, rst_n = 0;
  wire tx, halted;
  reg  rx = 1'b1;
  wire vid_sig;                                  // VIDEO 2: the slower pixel clock is wanted
  reg  pclk1 = 1'b0, half = 1'b0;                // the display's clock: 64.8 MHz, or with VMODE 0 clk and an enable
  generate if (VIDEO && VMODE) begin : pc always begin if (vid_sig) #17.693; else #7.716; pclk1 = !pclk1; end end endgenerate
  always @(posedge clk) half <= !half;
  wire pclk = VMODE ? pclk1 : clk, pce = VMODE ? 1'b1 : half;
  wire [31:0] gpio_out, gpio_oe;
  reg  kclk = 1'b1, kdat = 1'b1;                 // the PS/2 keyboard's lines (below)
  wire sd_sck, sd_mosi, sd_miso, sd_cs_n;        // the SD card (sdcard_model.v, its image sd.hex: sysrun.sh)
  sdcard_model #(.IMAGE("sd.hex"), .SIZE(SD_MB * 1048576), .TYPE(SD_TYPE)) sdcard(.sck(sd_sck), .mosi(sd_mosi), .cs_n(sd_cs_n), .miso(sd_miso));
  wire k_clk_oe, k_dat_oe;
  wire rtc_low;                                  // the ULX3S's calendar clock (mcp7940_model.v): GPIO bits 28 SCL, 29 SDA
                                                 // (the inputs otherwise 0x02345678, 0x12345678 before 30/12/2026),
  wire i2c_scl = !gpio_oe[28], i2c_sda = !gpio_oe[29] && !rtc_low;   // open drain: a direction bit set pulls low
  mcp7940_model rtc(.clk(clk), .scl(i2c_scl), .sda(i2c_sda), .sda_low(rtc_low));
  wire sclk, scke, scs_n, sras_n, scas_n, swe_n;
  wire [SAW-1:0] saddr; wire [1:0] sba; wire [SDW/8-1:0] sdqm; wire [SDW-1:0] sdq;
  opc7hsys #(.RAM_AW(20), .UART_DIV(DIV), .SDRAM(SDRAM), .CACHE(CACHE), .CLK_KHZ(CLK_KHZ), .SDRAM_RATIO(RATIO),
             .SDRAM_CAP_T(CAP_T), .SDRAM_DQW(SDW), .SDRAM_AW(SAW), .SDRAM_REF_NS(SDW == 16 ? 7000 : 13000), .SDRAM_CAP_NEG(CAP_NEG), .WB_DEPTH(WB), .VIDEO(VIDEO), .VMODE(VMODE), .MDC(MDC), .TIMER_KHZ(TICK_KHZ), .IC_AW(IC_AW), .DC_AW(DC_AW), .IC_WAYS(IC_WAYS), .DC_WAYS(DC_WAYS), .IC_HASH(IC_HASH), .DC_HASH(DC_HASH)) sys(.clk(clk), .rst_n(rst_n), .uart_rx(rx), .uart_tx(tx),
    .gpio_in(32'h02345678 | {2'b00, i2c_sda, i2c_scl, 28'h0}), .gpio_out(gpio_out), .gpio_oe(gpio_oe), .int2_n(!gpio_out[30]), .halted(halted),
    .pclk(pclk), .pce(pce), .vid_r(), .vid_g(), .vid_b(), .vid_hs(), .vid_vs(), .vid_rgb(), .vid_sig(vid_sig),
    .ps2_clk(kclk && !k_clk_oe), .ps2_dat(kdat && !k_dat_oe), .ps2_clk_oe(k_clk_oe), .ps2_dat_oe(k_dat_oe),
    .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_miso(sd_miso), .sd_cs_n(sd_cs_n),
    .sdram_clk(sclk), .sdram_cke(scke), .sdram_cs_n(scs_n), .sdram_ras_n(sras_n), .sdram_cas_n(scas_n),
    .sdram_we_n(swe_n), .sdram_addr(saddr), .sdram_ba(sba), .sdram_dqm(sdqm), .sdram_dq(sdq));
  sdram_model #(.T_CLK(4.0), .DQW(SDW), .AW(SAW), .T_REFI(SDW == 16 ? 7810 : 15600)) sdram(.clk(sclk), .cke(scke), .cs_n(scs_n), .ras_n(sras_n), .cas_n(scas_n), .we_n(swe_n),
    .addr(saddr), .ba(sba), .dqm(sdqm), .dq(sdq));
  initial if (SDRAM) begin #1 $readmemh("ram.hex", sdram.mem); end
  always #(500000.0 / CLK_KHZ) clk = !clk;      // 54 MHz by default, as on the Tang Nano
  integer cycles = 0, maxcycles = 200000000, out_f, in_f, ch, nchars = 0, halt_cycle = -1, resets = 0;
  initial begin
    if (!$value$plusargs("maxcycles=%d", maxcycles)) maxcycles = 200000000;
    if (!$value$plusargs("resets=%d", resets)) resets = 0;
    out_f = $fopen("uart.out", "w");
    in_f = $fopen("uart.in", "r");
    repeat (4) @(negedge clk);
    rst_n <= 1;
  end
  // UART TX line decoder: sample each bit in its middle
  integer t, b;
  reg [7:0] byte_in;
  always begin
    @(negedge tx);
    repeat (DIV / 2) @(negedge clk);
    if (tx == 1'b0) begin
      for (b = 0; b < 8; b = b + 1) begin
        repeat (DIV) @(negedge clk);
        byte_in[b] = tx;
      end
      repeat (DIV) @(negedge clk);             // stop bit
      if (tx !== 1'b1) $display("sys_tb: framing error at cycle %0d", cycles);
      nchars = nchars + 1;
      if (byte_in != 8'h0d) begin $fwrite(out_f, "%c", byte_in); $write("%c", byte_in); end
      if (ut_f != 0) $fwrite(ut_f, "%0d %h\n", cycles, byte_in);
    end
  end
  integer ut_f = 0;   // +uarttimes (09/12/2026): each byte sent, with the cycle it arrived, to uarttimes.txt
  initial if ($test$plusargs("uarttimes")) ut_f = $fopen("uarttimes.txt", "w");
  // UART RX line driver: one byte at a time from uart.in, when the RX FIFO is empty
  task send(input [7:0] v); begin
    rx <= 1'b0; repeat (DIV) @(negedge clk);
    for (t = 0; t < 8; t = t + 1) begin rx <= v[t]; repeat (DIV) @(negedge clk); end
    rx <= 1'b1; repeat (DIV) @(negedge clk);
  end endtask
  reg brk_now = 1'b0, sending = 1'b0, in_done = 1'b0;
  integer break_at = -1;
  initial if (in_f != 0) forever begin
    wait (rst_n && !brk_now);
    ch = $rewind(in_f);
    ch = $fgetc(in_f);
    while (ch >= 0 && rst_n && !brk_now) begin
      wait ((sys.uart.rx_empty && !halted) || brk_now);
      if (!brk_now) begin
        repeat (2 * DIV) @(negedge clk);
        sending = 1'b1; send(ch[7:0]); sending = 1'b0;
        ch = $fgetc(in_f);
      end
    end
    if (ch < 0) in_done = 1'b1;
    wait (!rst_n || brk_now);
    wait (rst_n && !brk_now);
  end
  initial if ($value$plusargs("break_at=%d", break_at)) begin
    wait (cycles >= break_at);
    brk_now = 1'b1;
    wait (!sending);
    rx <= 1'b0; repeat (30 * DIV) @(negedge clk); rx <= 1'b1;
    repeat (4 * DIV) @(negedge clk);
    $display("sys_tb: break at cycle %0d", break_at);
    halt_cycle = -1;
    brk_now = 1'b0;
  end
  // +frame: the display's frame at the end, to frame.hex (4096 words, 16 a line, bit 31 the leftmost
  // pixel; ../frame2png.py makes a picture of it). Only with VIDEO: without it the frame isn't there.
  event dump_frame;
  generate if (VIDEO == 2) begin : frame               // the colour display's (opc7_video_col.v): its 16K words (64 KB),
    integer f, k;                                     // then its mode, display start and 32 inks (frame2png.py draws it)
    reg  [31:0] w [0:16383];
    genvar b;
    for (b = 0; b < 32; b = b + 1) begin : fb
      integer n;
      always @(dump_frame) for (n = 0; n < 16384; n = n + 1) w[n][b] = sys.video2.vid.fr[b].ram[n];
    end
    always @(dump_frame) begin
      #0.5 f = $fopen("frame.hex", "w");
      for (k = 0; k < 16384; k = k + 1) $fwrite(f, "%h\n", w[k]);
      $fwrite(f, "%h\n%h\n", sys.video2.vid.mode, sys.video2.vid.dstart);
      for (k = 0; k < 32; k = k + 1) $fwrite(f, "%h\n", sys.video2.vid.pal[k]);
      $fclose(f);
    end
  end else if (VIDEO) begin : frame
    integer f, k;
    always @(dump_frame) begin
      f = $fopen("frame.hex", "w");
      for (k = 0; k < 4096; k = k + 1)
        $fwrite(f, "%h%h%h%h\n", sys.video.vid.fr[3].ram[k], sys.video.vid.fr[2].ram[k], sys.video.vid.fr[1].ram[k],
                sys.video.vid.fr[0].ram[k]);
      $fclose(f);
    end
  end endgenerate
  // the PS/2 keyboard: ps2.in's bytes (hex, apart by white space) as a keyboard sends them, once
  // uart.in has all gone (the loader's g and any input) and PS2_START cycles more: each bit 80 us (half
  // of it the clock low, the data set just after the clock rises), 200 us between bytes
  parameter PS2_START = 20000;
  localparam KQ = CLK_KHZ * 20 / 1000;           // 20 us in cycles
  integer kf, kb, ki;
  task kbit(input v); begin
    kdat <= v; repeat (KQ) @(negedge clk);
    kclk <= 1'b0; repeat (2 * KQ) @(negedge clk);
    kclk <= 1'b1; repeat (KQ) @(negedge clk);
  end endtask
  initial begin
    kf = $fopen("ps2.in", "r");
    if (kf != 0) begin
      repeat (2) @(negedge clk);                 // after uart.in's $fopen
      if (in_f == 0) in_done = 1'b1;
      wait (in_done);
      repeat (PS2_START) @(negedge clk);
      while ($fscanf(kf, "%h", kb) == 1) begin
        kbit(1'b0);
        for (ki = 0; ki < 8; ki = ki + 1) kbit(kb[ki]);
        kbit(~^kb[7:0]);
        kbit(1'b1);
        repeat (10 * KQ) @(negedge clk);
      end
      $fclose(kf);
    end
  end
  // +pcsample=N: every N cycles, the address of the instruction in EX (hex, a line each) to pcs.txt,
  // for pcprof.py (a profile; a stall counts against the instruction waiting in EX)
  integer pcs_n = 0, pcs_f = 0;
  initial if ($value$plusargs("pcsample=%d", pcs_n)) pcs_f = $fopen("pcs.txt", "w");
  always @(negedge clk) if (pcs_n > 0 && cycles % pcs_n == 0) $fwrite(pcs_f, "%h\n", sys.cpu.ex_pc_q - 20'd1);
  // +fetches (21/12/2026): every address the CPU fetches from, those of jumps wrongly predicted too, to fetches.txt,
  // and every address it reads data from to reads.txt (hex, a line each), for the cache model of order/search.py
  integer ft_f = 0, rd_f = 0;
  initial if ($test$plusargs("fetches")) begin ft_f = $fopen("fetches.txt", "w"); rd_f = $fopen("reads.txt", "w"); end
  always @(negedge clk) if (ft_f != 0) begin
    if (sys.i_take) $fwrite(ft_f, "%h\n", sys.iaddr);
    if (!halted && sys.d_take && sys.vda && sys.rnw) $fwrite(rd_f, "%h\n", sys.address);
  end
  // +memstats (06/12/2026): with SDRAM and caches, where the cycles go, at the end: the cycles each CPU
  // port waited, the line fills, the words written and the cycles a store waited for a full buffer
  integer ms_iw = 0, ms_dw = 0, ms_bw = 0, ms_if = 0, ms_df = 0, ms_wr = 0, ms_wf = 0, ms_rd = 0,
          ms_ifc = 0, ms_dfc = 0, ms_iseq = 0, ms_dseq = 0, ms_irom = 0;
  reg [16:0] ms_il = 0, ms_dl = 0;   // the last fill's line, each cache
  integer ms_dlog = 0;   // +dfills: each data fill's address and the PC in EX to dfills.txt
  initial if ($test$plusargs("dfills")) ms_dlog = $fopen("dfills.txt", "w");
  integer ms_ilog = 0;   // +ifills (08/12/2026): each instruction fill's address and the PC in EX to ifills.txt
  initial if ($test$plusargs("ifills")) ms_ilog = $fopen("ifills.txt", "w");
  generate if (SDRAM && CACHE) begin : memstats
    always @(negedge clk) if (!halted) begin
      if (sys.iwait) ms_iw = ms_iw + 1;
      if (sys.dwait) ms_dw = ms_dw + 1;
      if (sys.iwait && sys.dwait) ms_bw = ms_bw + 1;
      if (sys.cached_ram.i_freq) ms_ifc = ms_ifc + 1;
      if (sys.cached_ram.d_freq) ms_dfc = ms_dfc + 1;
      if (sys.cached_ram.i_fd) begin
        if (ms_ilog != 0) $fwrite(ms_ilog, "%h %h\n", sys.cached_ram.i_fa, sys.cpu.ex_pc_q - 20'd1);
        ms_if = ms_if + 1;
        if (sys.cached_ram.i_fa[19:3] == ms_il + 1) ms_iseq = ms_iseq + 1;
        if (sys.cached_ram.i_fa[19:13] == 0) ms_irom = ms_irom + 1;
        ms_il = sys.cached_ram.i_fa[19:3];
      end
      if (sys.cached_ram.d_fd) begin
        if (ms_dlog != 0) $fwrite(ms_dlog, "%h %h\n", sys.cached_ram.d_fa, sys.cpu.ex_pc_q - 20'd1);
        ms_df = ms_df + 1;
        if (sys.cached_ram.d_fa[19:3] == ms_dl + 1) ms_dseq = ms_dseq + 1;
        ms_dl = sys.cached_ram.d_fa[19:3];
      end
      if (sys.cached_ram.w_push) ms_wr = ms_wr + 1;
      if (sys.cached_ram.w_full && sys.dwait) ms_wf = ms_wf + 1;
    end
  end endgenerate
  // +pipestats (13/12/2026): the events a longer fetch (or load) would cost a cycle more each, counted
  // until the halt: instructions completing in EX, jumps taken in EX (with mispredicted backward jumps
  // among them), redirects from EA (early and predicted jumps), interrupts, and loads leaving MEM
  integer ps_cyc = 0, ps_ins = 0, ps_exr = 0, ps_mis = 0, ps_ear = 0, ps_eag = 0, ps_int = 0, ps_ld = 0;
  always @(negedge clk) if (!halted) begin
    ps_cyc = ps_cyc + 1;
    if (sys.cpu.ex_q) ps_ins = ps_ins + 1;
    if (sys.cpu.ex_redir) ps_exr = ps_exr + 1;
    if (sys.cpu.ex_mis) ps_mis = ps_mis + 1;
    if (sys.cpu.ea_early && !sys.cpu.ex_redir && !sys.cpu.ex_int && !sys.cpu.int_q) ps_ear = ps_ear + 1;
    if (sys.cpu.ea_early && sys.cpu.ea_go) ps_eag = ps_eag + 1;
    if (sys.cpu.ex_int) ps_int = ps_int + 1;
    if (sys.cpu.mem_q && (sys.cpu.mem_ir_q == 5'h1B || sys.cpu.mem_ir_q == 5'h1F) && !sys.cpu.mem_hold && !sys.cpu.flush)
      ps_ld = ps_ld + 1;
  end
  // a data read of the reserved RAM below 0x2000 but above the tables (14/12/2026): the boot ROM holds code
  // only since then and the data port never reads it, so such a read was probably meant for the ROM (as
  // KL SET VECTOR's read of a slot was). Reported, not stopped: the loader's r and c commands may do it.
  // The CPU makes loads speculatively, in the shadow of a jump not yet decided, so a read is reported
  // only if its load then leaves MEM without being cancelled (flush); a cancelled one is not the
  // program's (BASIC's PRINT# of an integer reads it as a real's pointer there: 14/12/2026).
  reg         lo_p = 0;                       // such a read taken, its load in MEM
  reg  [19:0] lo_a = 0, lo_pc = 0;
  always @(negedge clk) begin
    if (lo_p && sys.cpu.flush) lo_p = 0;
    else if (lo_p && !sys.cpu.mem_hold) begin
      $display("sys_tb: a data read at 0x%05x, below 0x2000 above the tables (instruction at 0x%05x)", lo_a, lo_pc);
      lo_p = 0;
    end
    if (!halted && sys.d_take && sys.vda && sys.rnw && sys.address < 20'h2000 && sys.address >= 20'h400)
      begin lo_p = 1; lo_a = sys.address; lo_pc = sys.cpu.ea_pc_q - 20'd1; end
  end
  // the end
  always @(negedge clk) begin
    cycles = cycles + 1;
    if (halted && halt_cycle < 0) halt_cycle = cycles;
    if (halted && sys.uart.tx_empty && sys.uart.tx_bits == 0 && cycles > halt_cycle + 30 * DIV && resets > 0) begin
      resets = resets - 1; halt_cycle = -1;
      rst_n <= 1'b0; repeat (4) @(negedge clk); rst_n <= 1'b1;
    end
    else if ((halted && sys.uart.tx_empty && sys.uart.tx_bits == 0 && cycles > halt_cycle + 30 * DIV) || cycles >= maxcycles) begin
      $fclose(out_f);
      if (pcs_f != 0) $fclose(pcs_f);
      if (ft_f != 0) begin $fclose(ft_f); $fclose(rd_f); end
      if (VIDEO && $test$plusargs("frame")) begin -> dump_frame; #1; end
      $display("");
      if ($test$plusargs("memstats"))
        $display("sys_tb memstats: I fills %0d (from the ROM %0d), the line after the last I fill %0d, cycles filling %0d; D fills %0d, the line after the last %0d, cycles filling %0d",
                 ms_if, ms_irom, ms_iseq, ms_ifc, ms_df, ms_dseq, ms_dfc);
        $display("sys_tb memstats: cycles %0d; I waits %0d, D waits %0d (both %0d); I fills %0d, D fills %0d; words written %0d, waits on a full buffer %0d",
                 cycles, ms_iw, ms_dw, ms_bw, ms_if, ms_df, ms_wr, ms_wf);
      if ($test$plusargs("pipestats"))
        $display("sys_tb pipestats: cycles %0d, instructions %0d, EX jumps %0d (mispredicted %0d), EA redirects %0d (%0d leaving EA), interrupts %0d, loads %0d",
                 ps_cyc, ps_ins, ps_exr, ps_mis, ps_ear, ps_eag, ps_int, ps_ld);
      $display("sys_tb: %0s at cycle %0d, %0d characters sent, PC 0x%05x", halted ? "halted" : "stopped (maxcycles)", halt_cycle, nchars, sys.cpu.PC_q);
      $finish;
    end
  end
endmodule
