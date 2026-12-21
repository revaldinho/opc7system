// opc7hsys.v - OPC7 system: opc7hpcpu with a boot ROM, main memory in block RAM or SDRAM (with caches
// or without), and I/O. Board independent; a board top adds the clock, reset and pins.
//
// Memory (word addresses):
//   0x00000-0x01FFF  instruction port: the boot ROM, 2**ROM_AW words (8K since 05/12/2026; 4K before):
//                    ROM_FILE (with caches, behind the instruction cache: its lines are filled from it;
//                    else read by the instruction port). Since 14/12/2026 the ROM holds code only and the
//                    data port never reads it: its tables are in the table ROM (I/O, below), which the
//                    loader copies to RAM from 0 at reset.
//   0x00000-0xFFFFF  data port, and the instruction port from 0x02000: RAM. With SDRAM 0: block RAM,
//                    2**RAM_AW words repeated through the space, loaded from RAM_FILE. With SDRAM 1 (added
//                    22/11/2026): the SDRAM, through sdram_ctrl.v, all of it (the low 1M words of a 2M word
//                    part). RAM below 0x02000 is data only (instructions there come from the ROM).
// I/O (IN/OUT, qualified by vio; undecoded addresses read 0, writes ignored):
//   0x00-0x01  UART: 0 status (read: bit 0 TX room, bit 1 RX data; write: empty the FIFOs), 1 data
//   0x10-0x12  GPIO: 0x10 input pins (read), 0x11 output register, 0x12 direction (1 = drive)
//   0x20-0x21  CPC-CPLINK (not yet: reads 0)
//   0x30       cache control: write bit 0 to invalidate the instruction cache, bit 1 the data cache;
//              reads bit 0 set if there is an instruction cache, bit 1 a data cache (0 without)
//   0x31       the last reset: bit 0 set if it was a break on the UART (04/12/2026; see brk_rst)
//   0x32       write protection (14/12/2026): bit 0 WP, read and write: while set, data stores to
//              0x00000-0x01FFF (the tables' RAM) are ignored; bit 1 set when one was (sticky: write 1
//              to clear it). Both 0 at reset (jb_init sets WP after copying the tables). See wp.
//   0x33       the second interrupt line (14/12/2026): bit 0 its enable, read and write, 0 at reset;
//              read bit 1: the input int2_n is low (wanted). The CPU's int_b[1] (vector 0x0004, ahead of
//              int_b[0]) is low while both are: the enable stops a source without a handler from
//              interrupting for ever, as the controller's mask does for its sources.
//   0x50-0x52  the interrupt controller (opc7_int.v, 26/11/2026): pending, mask, which; on the CPU's
//              int_b[0] (vector 0x0002). Sources: 0 UART RX data, 1 timer 1, 2 timer 2, 3 UART TX room,
//              4 the PS/2 receiver.
//              int_b[1] (vector 0x0004): the input int2_n, enabled at 0x33
//   0x60-0x6A  the cycle counter, the clock in kHz (TIMER_KHZ) and two timers (opc7_int.v)
//   0x70-0x71  the PS/2 keyboard receiver (opc7_ps2.v, 30/11/2026): status, data; interrupt source 4
//              (a byte waiting). ps2_clk and ps2_dat are the lines; the _oe outputs would pull them low
//   0x80-0x81  the SPI master for the SD card (opc7_spi.v, 03/12/2026): data, control (busy, chip
//              select, the clock divider)
//   0x90-0x9F  the multiply and divide co-processor (opc7_mdc.v, 20/12/2026): 0x90 A, 0x91-0x92 multiply,
//              0x93-0x96 divide, 0x98-0x99 LO and HI (a read waits while it is busy), 0x9A A's leading
//              zeros, 0x9F status
//   0x2000-     the table ROM (14/12/2026), 2**IOROM_AW words from 0x2000 (1K: to 0x23FF), read only:
//              IOROM_FILE, the firmware's tables (the font, the keyboard's, the jump block's defaults, the
//              loader's strings). An IN of it takes a cycle more than others, as the display's do.
//   with VIDEO 1 (24/11/2026), opc7_video.v's display: 0x40 its control, 0x41 the cursor, 0x1000-0x1FFF the 512 x 256
//              frame by words, 0x4000-0x7FFF by bytes. An IN of these takes a cycle more than others.
//              pclk is the pixel clock and pce its enable (VMODE 1: 64.8 MHz and 1; VMODE 0: clk and
//              one cycle in two); without VIDEO they and the vid outputs aren't used.
//   with VIDEO 2 (21/12/2026), opc7_video_col.v's instead, the ULX3S's colour modes: those ports, 0x42-0x48, the inks
//              at 0xA0-0xBF and the window at 0x8000-0xFFFF. An IN of these takes two cycles more, and an OUT one
//              more while the pen's action is EOR or invert. Its colour is vid_rgb; pclk is 65 MHz, or 28.3 with vid_sig.
// With SDRAM and CACHE (the default, 23/11/2026) each port has a cache in front of the SDRAM
// (opc7_cache.v: 8 word lines; 2**IC_AW words for instructions, 2-way set associative (IC_WAYS 2,
// 05/12/2026; 1 for direct mapped), 2**DC_AW for data, direct mapped,
// write-through with a 4 word write buffer: opc7_memsys.v). A hit answers in one cycle; a miss fills
// the line (after the write buffer is empty), about 13 SDRAM cycles, or an instruction line from the ROM in
// 8 cycles of clk and a few more (since 23/11/2026 the ROM is read only by line fills, which keeps it off
// the CPU's paths; since 14/12/2026 only by the instruction cache's). A system reset invalidates
// both caches, and so must a program that writes code before running it (OUT to 0x30).
// Without CACHE (uncached SDRAM), the ROM (to the instruction port), the block RAM and I/O answer in one cycle. An SDRAM access holds its port's wait input
// (iwait, dwait) high until the word is read or written (about 7 SDRAM cycles); the two ports share the SDRAM,
// the data port first if both are waiting. Each port takes a request only when its wait is low, and
// keeps its reply (and where it came from) until it takes the next, as opc7hpcpu.v needs.
// A halt instruction stops the CPU until reset (halted); I/O and memory writes are blocked from then on.
// Reset is rst_n, or a break on the UART's RX line: held low for BRK_BITS bit times (a character is at
// most 9 low bits), it resets the system until the line goes high again (added 22/11/2026). With the
// boot loader in the ROM (opc7sys_loader.s), a host gets back to the loader that way, whatever the
// program is doing. A break does not reset the SDRAM controller (only rst_n does), so the SDRAM keeps
// being refreshed and keeps its contents.
// Clocks: one clock, clk (CLK_KHZ). The SDRAM runs at clk / SDRAM_RATIO (1 or 2), on a clock enable
// in the controller, so with 2 the CPU can run at twice the SDRAM's clock (added 23/11/2026).
// SDRAM_CAP_T is the read capture in cycles of clk (sdram_ctrl.v's CAP_T): it depends on the SDRAM's
// clock, as measured on the board (the Tang Nano 20K: 3 SDRAM cycles at 54 MHz, 2.5 at 40.5).
module opc7hsys #(parameter RAM_AW = 14, ROM_AW = 13, ROM_FILE = "rom.hex", RAM_FILE = "ram.hex", IOROM_AW = 10, IOROM_FILE = "iorom.hex", UART_DIV = 469,
                  BRK_BITS = 20, SDRAM = 0, CACHE = 1, IC_AW = 12, IC_WAYS = 2, DC_AW = 12, DC_WAYS = 1, IC_HASH = 0, DC_HASH = 0, IC_HIT2 = 0, DC_HIT2 = 0, DC_TAG_LUTRAM = 0, IC_TAG_LUTRAM = 0, WB_DEPTH = 4, CLK_KHZ = 54000, SDRAM_RATIO = 1, SDRAM_CAP_T = 3 * SDRAM_RATIO,
                  SDRAM_INIT_US = 200, VIDEO = 0, VMODE = 1, VRAM_KB = 64, MDC = 1,
                  SDRAM_DQW = 32, SDRAM_AW = 11, SDRAM_REF_NS = 13000, SDRAM_CAP_NEG = 0,   // the part: 32 bits wide, or 16 (sdram_ctrl.v)
                  TIMER_KHZ = CLK_KHZ) (
  input clk, input rst_n,
  input uart_rx, output uart_tx,
  input [31:0] gpio_in, output [31:0] gpio_out, output [31:0] gpio_oe,
  input int2_n,                               // the CPU's second interrupt line (int_b[1]), low: wanted
  output halted,
  input pclk, input pce, output vid_r, output vid_g, output vid_b, output vid_hs, output vid_vs,
  output [11:0] vid_rgb, output vid_sig,      // VIDEO 2: the colour, and which pixel clock is wanted
  input ps2_clk, input ps2_dat, output ps2_clk_oe, output ps2_dat_oe,
  output sd_sck, output sd_mosi, input sd_miso, output sd_cs_n,
  output sdram_clk, output sdram_cke, output sdram_cs_n, output sdram_ras_n, output sdram_cas_n,
  output sdram_we_n, output [SDRAM_AW-1:0] sdram_addr, output [1:0] sdram_ba, output [SDRAM_DQW/8-1:0] sdram_dqm,
  inout [SDRAM_DQW-1:0] sdram_dq);
  wire [31:0] din, dout, idin;
  wire [19:0] address, iaddr;
  wire        rnw, vda, vio, ird, hlt, iwait, dwait;
  reg         halted_q = 1'b0;
  assign halted = halted_q;

  // a break on the RX line resets the system: rst_i_n is the reset used everywhere below
  localparam  BRK_CYCLES = BRK_BITS * UART_DIV, BW = $clog2(BRK_CYCLES + 1);
  reg  [1:0]    rx_s = 2'b11;
  reg  [BW-1:0] brk_cnt = 0;
  reg           brk = 1'b0;
  always @(posedge clk) begin
    rx_s <= {rx_s[0], uart_rx};
    if (rx_s[1]) {brk_cnt, brk} <= 0;
    else if (brk_cnt == BRK_CYCLES) brk <= 1'b1;
    else brk_cnt <= brk_cnt + 1'b1;
  end
  wire        rst_i_n = rst_n && !brk;
  // which reset came last (04/12/2026): set by a break, cleared by rst_n (power-on, the button), read
  // at I/O 0x31 bit 0. The ROM boots the SD card's CLI after rst_n, the loader after a break
  // (sysload.py's), so loading over the UART works whatever the card holds
  reg         brk_rst = 1'b0;
  always @(posedge clk) if (!rst_n) brk_rst <= 1'b0; else if (brk) brk_rst <= 1'b1;

  always @(posedge clk)
    if (!rst_i_n) halted_q <= 1'b0; else if (hlt) halted_q <= 1'b1;

  // the second interrupt line (14/12/2026): int2_n synchronised, and its enable (I/O 0x33)
  reg  [1:0]  int2_s = 2'b11;
  reg         int2_en = 1'b0;
  always @(posedge clk) int2_s <= {int2_s[0], int2_n};
  wire        int2 = !int2_s[1];
  opc7hpcpu cpu(.idin(idin), .din(din), .clk(clk), .reset_b(rst_i_n), .int_b({!(int2 && int2_en), !irq}), .clken(!halted_q),
                .iwait(iwait), .dwait(dwait), .vda(vda), .vio(vio), .dout(dout), .address(address), .rnw(rnw),
                .iaddr(iaddr), .ird(ird), .hlt(hlt));

  // requests taken at this clock edge, and where they go
  wire        i_take = ird && !iwait && !halted_q;
  wire        d_take = (vda || vio) && !dwait && !halted_q;
  wire        i_rom = iaddr[19:ROM_AW] == 0;   // the data port's requests go to RAM or I/O, never the ROM
  reg         d_src_io = 1'b0;
  reg         i_src_rom = 1'b1;
  always @(posedge clk) begin
    if (i_take) i_src_rom <= i_rom;
    if (d_take) d_src_io <= vio;
  end

  // the boot ROM, one read port: with caches the memory side's instruction line fills (rom_fa), else the
  // instruction port
  localparam  CACHED = SDRAM && CACHE;
  wire [ROM_AW-1:0] rom_fa;
  reg  [31:0] rom [0:(1 << ROM_AW) - 1];
  initial $readmemh(ROM_FILE, rom);
  // read at every edge (the takes come late in the cycle, too late for a block RAM's enable); the
  // word read just after a take is kept (rom_ih) for a reply that a wait delays
  reg  [31:0] rom_q = 0, rom_ih = 0;
  reg         i_new = 1'b0;                    // the cycle after a take
  always @(posedge clk) rom_q <= rom[CACHED ? rom_fa : iaddr[ROM_AW-1:0]];
  always @(posedge clk) begin
    i_new <= i_take;
    if (i_new) rom_ih <= rom_q;
  end
  wire [31:0] rom_ir = i_new ? rom_q : rom_ih;

  // the RAM
  wire [31:0] ram_rd, ram_ri;                 // the RAM's replies to the data and instruction ports
  // I/O is done in the cycle after its take, from registers (the take comes late in the cycle); an
  // IN then answers a cycle later, so the data port waits for one cycle (io_w)
  reg         io_v = 1'b0, io_we = 1'b0;
  reg  [15:0] io_a = 0;
  reg  [31:0] io_wd = 0;
  always @(posedge clk) begin
    io_v <= d_take && vio && rst_i_n;
    if (d_take && vio) {io_a, io_we, io_wd} <= {address[15:0], !rnw, dout};
  end
  reg         vid_w = 1'b0;                   // a display or table ROM IN's second wait cycle (its block RAM's read)
  wire        vid_sel, vid_more, vid_rmw;     // VIDEO 2 (0 otherwise): an IN waits once more; an OUT waits a cycle
  wire        ior_sel = io_a[15:IOROM_AW] == (16'h2000 >> IOROM_AW);   // the table ROM
  reg         mdc_w = 1'b0;                   // an IN of the co-processor's LO or HI waiting for its result
  wire        mdc_busy;
  wire        mdc_res = io_a[15:1] == (16'h0098 >> 1);   // LO or HI
  // the data port's I/O wait, io_w: an IN's first cycle (io_rv, which is io_v && !io_we), then vid_w's or
  // mdc_w's, each from a register of its own (io_hold, 20/12/2026: dwait was too deep with three inputs here)
  reg         io_rv = 1'b0, io_hold = 1'b0;
  wire        vid_w_d = ((io_v && !io_we && (vid_sel || ior_sel)) || vid_more) && rst_i_n;
  wire        mdc_w_d = rst_i_n && ((io_v && !io_we && mdc_res) || mdc_w) && mdc_busy;
  always @(posedge clk) {io_rv, vid_w, mdc_w, io_hold} <= {d_take && vio && (rnw || vid_rmw) && rst_i_n, vid_w_d, mdc_w_d, vid_w_d || mdc_w_d};
  wire        io_w = io_rv || io_hold;
  // the table ROM (14/12/2026): read at every edge at io_a, which stays for the IN's wait cycle
  reg  [31:0] iorom [0:(1 << IOROM_AW) - 1];
  initial $readmemh(IOROM_FILE, iorom);
  reg  [31:0] ior_q = 0;
  always @(posedge clk) ior_q <= iorom[io_a[IOROM_AW-1:0]];
  // cache control, an OUT to 0x30: bit 0 invalidates the instruction cache, bit 1 the data cache
  wire        cc_wr = io_v && io_we && io_a == 16'h0030;
  // the write protection (14/12/2026), I/O 0x32: a store taken while wp_t is high, to a word below
  // 2**ROM_AW, is ignored (wp_drop). wp_t is WP as a store taken now must see it: an OUT to 0x32 is
  // done in the cycle after its take (from io_v), the cycle in which the next store can be taken, so
  // its new value is used then. Each build checks the address from a register, not from the CPU's
  // late address: the data cache and the write buffer keep wp_t with each store; the uncached SDRAM
  // keeps it with its pending request; only the block RAM checks the address at the take.
  reg         wp = 1'b0, wp_drop = 1'b0;
  wire        wp_wr = io_v && io_we && io_a == 16'h0032;
  wire        wp_t = wp_wr ? io_wd[0] : wp;
  wire        wp_dropped;                     // a store ignored, from the RAM side
  always @(posedge clk)
    if (!rst_i_n) int2_en <= 1'b0; else if (io_v && io_we && io_a == 16'h0033) int2_en <= io_wd[0];
  always @(posedge clk)
    if (!rst_i_n) {wp, wp_drop} <= 0;
    else begin
      if (wp_wr) wp <= io_wd[0];
      if (wp_dropped) wp_drop <= 1'b1;
      else if (wp_wr && io_wd[1]) wp_drop <= 1'b0;
    end
  wire        m_dwait;                        // the memory's data port wait (dwait: or io_w)
  generate if (SDRAM && CACHE) begin : cached_ram
    wire        i_freq, d_freq, i_fv, i_fd, d_fv, d_fd, w_push, w_full, w_empty;
    wire [19:0] i_fa, d_fa, w_a;
    wire [31:0] f_data, w_d;
    opc7_cache #(.SIZE_AW(IC_AW), .WAYS(IC_WAYS), .HASH(IC_HASH), .WRITE(0), .HIT2(IC_HIT2), .TAG_LUTRAM(IC_TAG_LUTRAM), .RO_AW(0)) icache(.clk(clk), .rst_n(rst_n), .cpu_rst(!rst_i_n),
      .inv(cc_wr && io_wd[0]), .xwait(1'b0), .take(i_take), .addr(iaddr), .we(1'b0), .wdata(32'h0), .prot(1'b0),
      .wait_o(iwait), .rdata(ram_ri), .f_req(i_freq), .f_addr(i_fa), .f_valid(i_fv), .f_done(i_fd),
      .f_data(f_data), .w_push(), .w_addr(), .w_data(), .w_full(1'b0));
    opc7_cache #(.SIZE_AW(DC_AW), .WAYS(DC_WAYS), .HASH(DC_HASH), .WRITE(1), .HIT2(DC_HIT2), .TAG_LUTRAM(DC_TAG_LUTRAM), .RO_AW(ROM_AW)) dcache(.clk(clk), .rst_n(rst_n), .cpu_rst(!rst_i_n),
      .inv(cc_wr && io_wd[1]), .xwait(io_w), .take(d_take && vda), .addr(address), .we(!rnw), .wdata(dout), .prot(wp_t),
      .wait_o(dwait), .rdata(ram_rd), .f_req(d_freq), .f_addr(d_fa), .f_valid(d_fv), .f_done(d_fd),
      .f_data(f_data), .w_push(w_push), .w_addr(w_a), .w_data(w_d), .w_full(w_full));
    opc7_memsys #(.CLK_KHZ(CLK_KHZ), .RATIO(SDRAM_RATIO), .CAP_T(SDRAM_CAP_T), .INIT_US(SDRAM_INIT_US), .ROM_AW(ROM_AW), .WP_AW(ROM_AW), .DQW(SDRAM_DQW), .AW(SDRAM_AW), .REF_NS(SDRAM_REF_NS), .CAP_NEG(SDRAM_CAP_NEG), .WB_DEPTH(WB_DEPTH)) mem(
      .clk(clk), .rst_n(rst_n), .i_req(i_freq), .i_addr(i_fa), .i_valid(i_fv), .i_done(i_fd),
      .d_req(d_freq), .d_addr(d_fa), .d_valid(d_fv), .d_done(d_fd), .rdata(f_data),
      .w_push(w_push), .w_addr(w_a), .w_data(w_d), .w_prot(wp_t), .w_drop(wp_dropped), .w_full(w_full), .w_empty(w_empty), .rom_addr(rom_fa), .rom_data(rom_q), .ready(),
      .sdram_clk(sdram_clk), .sdram_cke(sdram_cke), .sdram_cs_n(sdram_cs_n), .sdram_ras_n(sdram_ras_n),
      .sdram_cas_n(sdram_cas_n), .sdram_we_n(sdram_we_n), .sdram_addr(sdram_addr), .sdram_ba(sdram_ba),
      .sdram_dqm(sdram_dqm), .sdram_dq(sdram_dq));
  end else if (SDRAM) begin : sdram_ram
    // each port: a RAM request taken makes it pending (its wait high) until the SDRAM has done it
    reg         i_pend = 1'b0, d_pend = 1'b0, d_we = 1'b0, d_p = 1'b0;
    wire        d_mask = d_p && d_a[19:ROM_AW] == 0;   // a protected store: written with every byte masked
    reg  [19:0] i_a = 0, d_a = 0;
    reg  [31:0] d_wd = 0, i_rep = 0, d_rep = 0;
    reg  [1:0]  g = 0;                          // the port with the SDRAM: 0 none, 1 instruction, 2 data
    wire        ack, ready;
    wire [31:0] rdata;
    sdram_ctrl #(.CLK_KHZ(CLK_KHZ), .RATIO(SDRAM_RATIO), .CAP_T(SDRAM_CAP_T), .INIT_US(SDRAM_INIT_US), .DQW(SDRAM_DQW), .AW(SDRAM_AW), .REF_NS(SDRAM_REF_NS), .CAP_NEG(SDRAM_CAP_NEG)) ctrl(.clk(clk), .rst_n(rst_n), .req(g != 0), .we(g == 2 && d_we),
      .burst(1'b0), .addr({1'b0, g == 2 ? d_a : i_a}), .wdata(d_wd), .wmask(d_mask), .ack(ack), .rvalid(), .rdata(rdata), .rdata_e(), .rdata_l(),
      .rdata_h(), .rdata_i(), .ready(ready),
      .sdram_clk(sdram_clk), .sdram_cke(sdram_cke), .sdram_cs_n(sdram_cs_n), .sdram_ras_n(sdram_ras_n),
      .sdram_cas_n(sdram_cas_n), .sdram_we_n(sdram_we_n), .sdram_addr(sdram_addr), .sdram_ba(sdram_ba),
      .sdram_dqm(sdram_dqm), .sdram_dq(sdram_dq));
    always @(posedge clk)
      if (!rst_i_n) {i_pend, d_pend, g} <= 0;
      else begin
        if (i_take && !i_rom) begin i_pend <= 1'b1; i_a <= iaddr; end
        if (d_take && vda) begin d_pend <= 1'b1; d_a <= address; d_we <= !rnw; d_wd <= dout; d_p <= wp_t; end
        if (g == 0 && ready) begin
          if (d_pend) g <= 2; else if (i_pend) g <= 1;
        end else if (ack) begin
          if (g == 1) begin i_rep <= rdata; i_pend <= 1'b0; end
          if (g == 2) begin d_rep <= rdata; d_pend <= 1'b0; end
          g <= 0;
        end
      end
    assign {iwait, dwait} = {i_pend, d_pend || io_w};
    assign {ram_ri, ram_rd} = {i_rep, d_rep};
    assign wp_dropped = g == 2 && ack && d_we && d_mask;
  end else begin : bram_ram
    // no_rw_check: the CPU never uses din in a write cycle (see top_opc7hp.v)
    (* no_rw_check *) reg [31:0] ram [0:(1 << RAM_AW) - 1];
    reg  [31:0] ram_d = 0, ram_i = 0;
    integer i;
    initial begin
`ifndef SYNTHESIS
      for (i = 0; i < (1 << RAM_AW); i = i + 1) ram[i] = 32'h0;   // as block RAM starts (and the emulators)
`endif
      $readmemh(RAM_FILE, ram);
    end
    wire        d_prot = wp_t && address[19:ROM_AW] == 0;   // (this build's write path is not the critical one)
    assign wp_dropped = d_take && vda && !rnw && d_prot;
    always @(posedge clk)
      if (d_take && vda) begin
        if (!rnw && !d_prot) ram[address[RAM_AW-1:0]] <= dout;
        ram_d <= ram[address[RAM_AW-1:0]];
      end
    always @(posedge clk) if (i_take) ram_i <= ram[iaddr[RAM_AW-1:0]];
    assign {iwait, dwait} = {1'b0, io_w};
    assign {ram_ri, ram_rd} = {ram_i, ram_d};
    assign {sdram_clk, sdram_cke, sdram_cs_n, sdram_ras_n, sdram_cas_n, sdram_we_n} = 6'b011111;
    assign {sdram_addr, sdram_ba} = 0;
    assign sdram_dqm = ~0;
    assign sdram_dq = {SDRAM_DQW{1'bz}};
  end endgenerate

  // I/O
  wire        io    = io_v && io_a[15:8] == 8'h0;
  wire        io_rd = io && !io_we, io_wr = io && io_we;
  wire [3:0]  dev   = io_a[7:4];
  wire [31:0] uart_rdata, intc_rdata, tim_rdata, ps2_rdata, spi_rdata, mdc_rdata;
  wire        uart_rxr, uart_txr, ps2_rxr, irq;
  wire [1:0]  tim_ev;
  opc7_uart #(.DIV(UART_DIV)) uart(.clk(clk), .rst(!rst_i_n), .rd(io_rd && dev == 4'h0), .wr(io_wr && dev == 4'h0),
                                   .a(io_a[0]), .wdata(io_wd[7:0]), .rdata(uart_rdata), .rx(uart_rx), .tx(uart_tx),
                                   .rx_ready(uart_rxr), .tx_room(uart_txr));
  opc7_ps2 #(.CLK_KHZ(CLK_KHZ)) ps2(.clk(clk), .rst(!rst_i_n), .rd(io_rd && dev == 4'h7), .wr(io_wr && dev == 4'h7),
                                   .a(io_a[0]), .wdata(io_wd[7:0]), .rdata(ps2_rdata), .ps2_clk(ps2_clk), .ps2_dat(ps2_dat),
                                   .clk_oe(ps2_clk_oe), .dat_oe(ps2_dat_oe), .rx_ready(ps2_rxr));
  opc7_spi spi(.clk(clk), .rst(!rst_i_n), .rd(io_rd && dev == 4'h8), .wr(io_wr && dev == 4'h8), .a(io_a[0]),
               .wdata(io_wd[15:0]), .rdata(spi_rdata), .sck(sd_sck), .mosi(sd_mosi), .miso(sd_miso), .cs_n(sd_cs_n));
  generate if (MDC) begin : mdc_on               // MDC 0: no co-processor (its addresses read 0)
    opc7_mdc mdc(.clk(clk), .rst(!rst_i_n), .wr(io_wr && dev == 4'h9), .a(io_a[3:0]), .wdata(io_wd),
                 .rdata(mdc_rdata), .busy(mdc_busy));
  end else begin : mdc_off
    assign {mdc_rdata, mdc_busy} = 0;
  end endgenerate
  opc7_intc #(.N(5), .EDGE(5'b00110)) intc(.clk(clk), .rst(!rst_i_n), .wr(io_wr && dev == 4'h5), .a(io_a[3:0]),
    .wdata(io_wd), .rdata(intc_rdata), .src({ps2_rxr, uart_txr, tim_ev, uart_rxr}), .irq(irq));
  // TIMER_KHZ: the clock the timers report, CLK_KHZ but for sys_tb's runs with a faster tick
  opc7_timer #(.CLK_KHZ(TIMER_KHZ)) tim(.clk(clk), .rst(!rst_i_n), .wr(io_wr && dev == 4'h6), .a(io_a[3:0]),
    .wdata(io_wd), .rdata(tim_rdata), .ev(tim_ev));
  reg  [31:0] gpio_o = 0, gpio_d = 0, gpio_s0 = 0, gpio_s1 = 0;
  assign {gpio_out, gpio_oe} = {gpio_o, gpio_d};
  always @(posedge clk) begin
    {gpio_s1, gpio_s0} <= {gpio_s0, gpio_in};    // synchroniser
    if (!rst_i_n) {gpio_o, gpio_d} <= 0;
    else if (io_wr && dev == 4'h1) begin
      if (io_a[1:0] == 2'd1) gpio_o <= io_wd;
      if (io_a[1:0] == 2'd2) gpio_d <= io_wd;
    end
  end
  wire [31:0] gpio_rdata = io_a[1:0] == 2'd0 ? gpio_s1 : io_a[1:0] == 2'd1 ? gpio_o :
                           io_a[1:0] == 2'd2 ? gpio_d : 32'h0;
  // 0x30 read: bit 0 an instruction cache, bit 1 a data cache
  wire [31:0] cc_rdata = io_a[3:0] == 4'h0 ? (SDRAM && CACHE ? 32'h3 : 32'h0) : io_a[3:0] == 4'h1 ? {31'h0, brk_rst} :
                         io_a[3:0] == 4'h2 ? {30'h0, wp_drop, wp} : io_a[3:0] == 4'h3 ? {30'h0, int2, int2_en} : 32'h0;
  wire [31:0] io_rdata = dev == 4'h0 ? uart_rdata : dev == 4'h1 ? gpio_rdata : dev == 4'h3 ? cc_rdata :
                           dev == 4'h5 ? intc_rdata : dev == 4'h6 ? tim_rdata : dev == 4'h7 ? ps2_rdata :
                           dev == 4'h8 ? spi_rdata : dev == 4'h9 ? mdc_rdata : 32'h0;
  // the display
  wire [31:0] vid_rdata;
  generate if (VIDEO == 2) begin : video2      // the ULX3S's colour modes (21/12/2026)
    opc7_video_col #(.AW(VRAM_KB == 128 ? 15 : 14)) vid(.clk(clk), .rst(!rst_i_n), .io_v(io_v), .io_we(io_we), .io_a(io_a), .io_wd(io_wd),
      .sel(vid_sel), .more(vid_more), .rmw(vid_rmw), .rdata(vid_rdata), .sig(vid_sig), .pclk(pclk),
      .vid_rgb(vid_rgb), .vid_hs(vid_hs), .vid_vs(vid_vs));
    assign {vid_r, vid_g, vid_b} = {vid_rgb[11], vid_rgb[7], vid_rgb[3]};
  end else if (VIDEO) begin : video
    assign {vid_more, vid_rmw, vid_rgb, vid_sig} = 0;
    opc7_video #(.MODE(VMODE)) vid(.clk(clk), .rst(!rst_i_n), .io_v(io_v), .io_we(io_we), .io_a(io_a), .io_wd(io_wd),
      .sel(vid_sel), .rdata(vid_rdata), .pclk(pclk), .pce(pce),
      .vid_r(vid_r), .vid_g(vid_g), .vid_b(vid_b), .vid_hs(vid_hs), .vid_vs(vid_vs));
  end else begin : no_video
    assign {vid_more, vid_rmw, vid_rgb, vid_sig} = 0;
    assign {vid_sel, vid_rdata, vid_r, vid_g, vid_b, vid_hs, vid_vs} = 0;
  end endgenerate
  reg  [31:0] io_q = 0;
  always @(posedge clk)
    if (io_v) io_q <= io_rd ? io_rdata : 32'h0;   // 0 outside the decoded range
    else if (vid_w) io_q <= ior_sel ? ior_q : vid_rdata;
    else if (mdc_w && !mdc_busy) io_q <= mdc_rdata;

  // the replies, from where each port's last request went
  assign din  = d_src_io ? io_q : ram_rd;
  assign idin = !CACHED && i_src_rom ? rom_ir : ram_ri;
endmodule
