// opc7_cache.v - a cache for one port of opc7hpcpu (23/11/2026): direct mapped, 2**SIZE_AW words in
// lines of 2**LINE_AW words, data and tags in block RAM. WAYS 2 (05/12/2026) makes it 2-way set
// associative: two ways of 2**(SIZE_AW-1) words, each with its RAMs, both read at a take and the
// hit's word chosen after the tag compare; a miss fills an invalid way, else the one not used last
// (a bit a set, in distributed RAM, set at each hit and fill). WRITE 0 makes an instruction cache (reads
// only), WRITE 1 a data cache: write-through with no allocation on a write (a store updates the cached
// word if its line is present, and always goes to the write buffer, w_push).
//
// The CPU side follows opc7hpcpu.v's port rules. take is high at the clock edge that takes a request
// to RAM (the port's request, its wait low, and the address in RAM: the system decides that); addr,
// we and wdata are the request's. The tag and the word are read from block RAM at every edge, at addr
// (with no enable, since take comes late in the cycle); in the cycle after a take the tag is compared.
// A hit answers then (wait low, rdata the word). A miss holds wait high while the line is filled
// (f_req, through opc7_memsys.v), then answers with the word. rdata holds the reply until the next
// request is taken: from the RAM in the compare cycle, then from rep_q, which keeps it. wait comes from the cache's registered state and
// its RAMs only, as the CPU needs; it is also high while the cache is being invalidated, and for the
// data cache while the write buffer is full (w_full), so that every write taken can be pushed.
// The first 2**RO_AW words are read only while prot is high at a store's take: the store doesn't update
// a cached line there (the write protection of the tables, 14/12/2026: the system ignores the store,
// opc7_memsys.v masking it at the SDRAM). prot is registered with the request, so it is off the
// address's path. RO_AW 0: none.
// A store answers at once (the CPU needs no reply); if it hits, its word is written into the line in
// the next cycle, and a load taken at that same edge, of that word, gets the new value (bypass: the
// two registered addresses are compared in the load's compare cycle).
//
// inv (a one-cycle pulse) invalidates every line; so does cpu_rst (the CPU's reset, held), and rst_n
// at the start. The invalidation writes each tag in turn (one line a cycle), with wait high: a request
// taken before it is kept, and once the lines are invalid a read of it is a miss (and is filled). A
// fill under way when an invalidation comes finishes first (the memory side has started it). While
// cpu_rst is high a request taken is dropped. xwait is more wait, from the system's registers.
// HIT2 1 makes a read wait in its compare cycle as well (a hit then answers in two cycles), so that
// wait depends on the cache's registers only, not on its RAMs: a shorter path into the CPU.
module opc7_cache #(parameter SIZE_AW = 13, LINE_AW = 3, WAYS = 1, WRITE = 0, HIT2 = 0, TAG_LUTRAM = 0, RO_AW = 12, HASH = 0) (
  input clk, input rst_n, input cpu_rst, input inv, input xwait,
  input take, input [19:0] addr, input we, input [31:0] wdata, input prot,
  output wait_o, output [31:0] rdata,
  output f_req, output [19:0] f_addr, input f_valid, input f_done, input [31:0] f_data,
  output w_push, output [19:0] w_addr, output [31:0] w_data, input w_full);

  localparam WB = WAYS == 2 ? 1 : 0;           // way-number bits
  localparam WAY_AW = SIZE_AW - WB;             // a way's words
  localparam LINES_AW = WAY_AW - LINE_AW, TAG_W = 20 - WAY_AW;
  localparam S_RUN = 2'd0, S_FILL = 2'd1, S_CLR = 2'd2;
  reg  [1:0]  state = S_CLR;
  reg         run = 1'b0;                     // state == S_RUN, in a register of its own (for wait)
  reg  [LINES_AW-1:0] clr_i = 0;
  // HASH (08/12/2026, an experiment): a line's set is its index bits XOR the address bits above them
  // (the tag's), so code or data a way's size apart (0x1000 words, 0x800) goes to different sets. The
  // tag is still all the upper bits, so an address has one place. Without HASH, the index bits alone
  function [LINES_AW-1:0] set_of(input [19:0] a);
    set_of = HASH ? a[WAY_AW-1:LINE_AW] ^ a[19:WAY_AW] : a[WAY_AW-1:LINE_AW];
  endfunction
  wire [LINES_AW-1:0] q_set;                         // the request's set
  wire [LINES_AW-1:0] a_set = set_of(addr);          // the take's (apart: Icarus refuses a function call in a list)

  // the RAMs, one data and one tag RAM a way: read at a take, written by fills, store hits and
  // invalidation. The tags: in block RAM, or with TAG_LUTRAM in distributed RAM, read into a register
  // (t_q then comes from a flip-flop, not from a block RAM's slower output: wait is on the CPU's
  // critical path). TAG_LUTRAM works on the board but is no faster on the Tang Nano (81.3 MHz against
  // 82.2): not used.
  wire [32*WAYS-1:0]        d_qv;               // each way's word and {valid, tag}
  wire [(TAG_W+1)*WAYS-1:0] t_qv;
  wire                      dw_en, tw_en;
  wire [WAY_AW-1:0]         dw_a;
  wire [31:0]               dw_d;
  wire [LINES_AW-1:0]       tw_a;
  wire [TAG_W:0]            tw_d;
  wire [WAYS-1:0]           dw_way, tw_way;     // which ways a write goes to
  genvar g;
  generate for (g = 0; g < WAYS; g = g + 1) begin : way
    (* no_rw_check *) reg [31:0] dram [0:(1 << WAY_AW) - 1];
    reg [31:0]    d_q = 0;
    reg [TAG_W:0] t_q = 0;
    always @(posedge clk) begin
      d_q <= dram[{a_set, addr[LINE_AW-1:0]}];
      if (dw_en && dw_way[g]) dram[dw_a] <= dw_d;
    end
    if (TAG_LUTRAM) begin : tag_lut
      (* ram_style = "distributed" *) reg [TAG_W:0] tram [0:(1 << LINES_AW) - 1];   // {valid, tag}
`ifdef TAG_LATE
      // TAG_LATE (an experiment, 18/12/2026; HIT2 only, whose wait doesn't depend on the compare): the tag
      // is read in the compare cycle, from the registered request's set, so not on the take's address path
      always @(posedge clk) if (tw_en && tw_way[g]) tram[tw_a] <= tw_d;
      always @(*) t_q = tram[q_set];
`else
      always @(posedge clk) begin
        t_q <= tram[a_set];
        if (tw_en && tw_way[g]) tram[tw_a] <= tw_d;
      end
`endif
    end else begin : tag_bram
      (* no_rw_check *) reg [TAG_W:0] tram [0:(1 << LINES_AW) - 1];   // {valid, tag}
      always @(posedge clk) begin
        t_q <= tram[a_set];
        if (tw_en && tw_way[g]) tram[tw_a] <= tw_d;
      end
    end
    assign d_qv[32*g +: 32] = d_q;
    assign t_qv[(TAG_W+1)*g +: TAG_W+1] = t_q;
  end endgenerate

  // the request being looked up or filled
  reg         q_v = 1'b0, q_we = 1'b0, q_p = 1'b0;
  reg  [19:0] q_a = 0;
  reg  [31:0] q_wd = 0;
  reg         inv_pend = 1'b1;
  // the store hit written into the data RAM in the last cycle (a load read at that same edge, of
  // that word, got the old value from the RAM, and takes the stored one instead: the bypass)
  reg         s_upd_q = 1'b0;
  reg  [19:0] s_a_q = 0;
  reg  [31:0] s_wd_q = 0;
  wire        byp = WRITE && s_upd_q && (WAYS == 2 || HASH ? s_a_q == q_a : s_a_q[SIZE_AW-1:0] == q_a[SIZE_AW-1:0]);
  reg  [31:0] rep_q = 0;
  reg  [LINE_AW-1:0] f_k = 0;
  assign q_set = set_of(q_a);

  wire [WAYS-1:0] hitw;                                            // the way that hits (one at most)
  generate for (g = 0; g < WAYS; g = g + 1) begin : cmp
    assign hitw[g] = t_qv[(TAG_W+1)*g +: TAG_W+1] == {1'b1, q_a[19:WAY_AW]};
  end endgenerate
  wire        hit  = |hitw;
  wire [31:0] d_hit = WAYS == 2 && hitw[WAYS-1] ? d_qv[32*(WAYS-1) +: 32] : d_qv[31:0];
  wire        look = run && q_v && !inv_pend;                      // the tag compare cycle
  wire        miss = look && !q_we && !hit;
  wire        q_ro = RO_AW != 0 && q_p && q_a[19:RO_AW] == 0;     // protected: not written
  wire        upd  = WRITE && look && q_we && hit && !q_ro;       // a store hit: write its word
  // WAYS 2: the way filled (f_way), chosen at a miss: an invalid one, else the one not used last (mru)
  reg  [WAYS-1:0] f_way = 1;
  wire [WAYS-1:0] victim;
  generate if (WAYS == 2) begin : lru
    reg mru [0:(1 << LINES_AW) - 1];                                // the way used last, a set
    integer i;
    initial for (i = 0; i < (1 << LINES_AW); i = i + 1) mru[i] = 1'b0;
    assign victim = !t_qv[TAG_W] ? 2'b01 : !t_qv[2*TAG_W+1] ? 2'b10 : mru[q_set] ? 2'b01 : 2'b10;
    always @(posedge clk)
      if (look && hit) mru[q_set] <= hitw[1];
      else if (state == S_RUN && miss) mru[q_set] <= victim[1];
  end else begin : one
    assign victim = 1'b1;
  end endgenerate
  // HIT2: a read waits in its compare cycle too, so that wait comes from registers only (a hit
  // answers a cycle later): for timing
  assign wait_o = !run || inv_pend || xwait || (HIT2 ? q_v && !q_we : miss) || (WRITE && w_full);
  assign rdata  = !look ? rep_q : byp ? s_wd_q : d_hit;
  assign f_req  = state == S_FILL;
  assign f_addr = q_a;
  assign w_push = WRITE && take && we;
  assign {w_addr, w_data} = {addr, wdata};

  // data RAM writes: a fill's words (to f_way), or a store hit (to the way it hit)
  assign      dw_en = (state == S_FILL && f_valid) || upd;
  assign      dw_a = state == S_FILL ? {q_set, f_k} : {q_set, q_a[LINE_AW-1:0]};
  assign      dw_d = state == S_FILL ? f_data : q_wd;
  assign      dw_way = state == S_FILL ? f_way : hitw;
  // tag RAM writes: a fill's tag at its end (to f_way), or invalidation (every way)
  assign      tw_en = (state == S_FILL && f_done) || state == S_CLR;
  assign      tw_a = state == S_CLR ? clr_i : q_set;
  assign      tw_d = state == S_CLR ? {TAG_W+1{1'b0}} : {1'b1, q_a[19:WAY_AW]};
  assign      tw_way = state == S_CLR ? {WAYS{1'b1}} : f_way;

  always @(posedge clk) begin
    if (inv || cpu_rst) inv_pend <= 1'b1;
    if (look && !q_we && hit) rep_q <= rdata;           // a hit's reply, kept until the next take
    if (!wait_o) {q_a, q_we, q_wd, q_p} <= {addr, we, wdata, prot};   // (the request, if one is taken: q_v says)
    s_upd_q <= upd;
    if (upd) {s_a_q, s_wd_q} <= {q_a, q_wd};
    if (take) q_v <= !cpu_rst;
    else if (look && (q_we || hit)) q_v <= 1'b0;   // answered
    if (cpu_rst) q_v <= 1'b0;
    if (!rst_n) begin
      state <= S_CLR; clr_i <= 0; inv_pend <= 1'b0; q_v <= 1'b0; s_upd_q <= 1'b0;
    end else case (state)
      S_RUN:
        if (inv_pend) begin state <= S_CLR; clr_i <= 0; inv_pend <= 1'b0; end
        else if (miss) begin state <= S_FILL; f_k <= 0; f_way <= victim; end
      S_FILL: begin
        if (f_valid) begin
          f_k <= f_k + 1'b1;
          if (f_k == q_a[LINE_AW-1:0]) rep_q <= f_data;
        end
        if (f_done) begin
          state <= S_RUN;
          if (!cpu_rst && !inv_pend) q_v <= 1'b0;   // answered (an invalidation looks it up again)
        end
      end
      S_CLR: begin
        clr_i <= clr_i + 1'b1;
        if (&clr_i) begin
          state <= S_RUN;
          if (q_v && !q_we) begin state <= S_FILL; f_k <= 0; f_way <= 1; end   // every line is invalid: a miss
          else q_v <= 1'b0;                                       // (a store has nothing to update)
        end
      end
      default: state <= S_RUN;
    endcase
    if (!rst_n) run <= 1'b0;
    else case (state)                             // run follows state's next value
      S_RUN:  run <= !inv_pend && !miss;
      S_FILL: run <= f_done;
      S_CLR:  run <= &clr_i && !(q_v && !q_we);
      default: run <= 1'b1;
    endcase
  end
endmodule
