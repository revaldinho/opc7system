// opc7_memsys.v - the memory side of the OPC7 system's caches (23/11/2026): the SDRAM controller
// (sdram_ctrl.v), a write buffer and the arbiter that shares the SDRAM between them.
//
// Line fills (one each for the instruction and data caches): hold i_req or d_req high with an
// address in the line; the line's LINE words then come in address order from the line's start, each
// with a one-cycle i_valid or d_valid and the word in rdata, and i_done or d_done with the last. Drop
// the request after it (or hold it for the next fill).
// Writes: w_push puts a word (w_addr, w_data) into the write buffer, WB_DEPTH entries; w_full is
// high when it has no room, and w_push must then be low. The buffer is written to the SDRAM in order,
// in the background, one word an access.
// Order: a fill starts only when the write buffer is empty, so it reads what every earlier store
// wrote (the data cache doesn't allocate on a store, and the instruction cache never sees stores);
// then the data cache's fill before the instruction cache's. The SDRAM's word addresses are the
// system's, 20 bits (the low 1M words of the 2M word part).
// Nothing here is reset by a system reset (a break), only by rst_n: what has been started finishes,
// and what is in the write buffer is still written.
module opc7_memsys #(parameter CLK_KHZ = 54000, RATIO = 1, CAP_T = 3 * RATIO, INIT_US = 200,
                     LINE = 8, WB_DEPTH = 4) (
  input clk, input rst_n,
  input i_req, input [19:0] i_addr, output i_valid, output i_done,
  input d_req, input [19:0] d_addr, output d_valid, output d_done,
  output [31:0] rdata,
  input w_push, input [19:0] w_addr, input [31:0] w_data, output w_full, output w_empty,
  output ready,
  output sdram_clk, output sdram_cke, output sdram_cs_n, output sdram_ras_n, output sdram_cas_n,
  output sdram_we_n, output [10:0] sdram_addr, output [1:0] sdram_ba, output [3:0] sdram_dqm,
  inout [31:0] sdram_dq);

  // the write buffer: a FIFO in distributed RAM
  localparam WBW = $clog2(WB_DEPTH);
  reg  [51:0]  wb [0:WB_DEPTH-1];
  reg  [WBW-1:0] wb_rd = 0, wb_wr = 0;
  reg  [WBW:0] wb_n = 0;
  wire         wb_pop;
  reg          wb_full = 1'b0;                 // wb_n == WB_DEPTH, in a register (w_full is in dwait)
  assign w_full = wb_full;
  assign w_empty = wb_n == 0;
  always @(posedge clk) begin
    if (w_push) begin wb[wb_wr] <= {w_addr, w_data}; wb_wr <= wb_wr + 1'b1; end
    if (wb_pop) wb_rd <= wb_rd + 1'b1;
    if (!rst_n) {wb_rd, wb_wr, wb_n, wb_full} <= 0;
    else begin
      wb_n <= wb_n + w_push - wb_pop;
      wb_full <= wb_n + w_push - wb_pop == WB_DEPTH;
    end
  end
  wire [51:0]  wb_head = wb[wb_rd];

  // the arbiter: g is the access the controller is doing
  localparam G_NONE = 2'd0, G_I = 2'd1, G_D = 2'd2, G_W = 2'd3;
  reg  [1:0]   g = G_NONE;
  wire         ack, rvalid, c_ready;
  sdram_ctrl #(.CLK_KHZ(CLK_KHZ), .RATIO(RATIO), .CAP_T(CAP_T), .INIT_US(INIT_US), .BURST(LINE)) ctrl(
    .clk(clk), .rst_n(rst_n), .req(g != G_NONE), .we(g == G_W), .burst(g != G_W),
    .addr({1'b0, g == G_W ? wb_head[51:32] : g == G_D ? d_addr : i_addr}), .wdata(wb_head[31:0]),
    .ack(ack), .rvalid(rvalid), .rdata(rdata), .rdata_e(), .rdata_l(), .rdata_h(), .rdata_i(), .ready(c_ready),
    .sdram_clk(sdram_clk), .sdram_cke(sdram_cke), .sdram_cs_n(sdram_cs_n), .sdram_ras_n(sdram_ras_n),
    .sdram_cas_n(sdram_cas_n), .sdram_we_n(sdram_we_n), .sdram_addr(sdram_addr), .sdram_ba(sdram_ba),
    .sdram_dqm(sdram_dqm), .sdram_dq(sdram_dq));
  assign wb_pop = g == G_W && ack;
  assign ready = c_ready;
  always @(posedge clk)
    if (!rst_n) g <= G_NONE;
    else if (g == G_NONE) begin
      if (c_ready) g <= !w_empty ? G_W : d_req ? G_D : i_req ? G_I : G_NONE;
    end else if (ack) g <= G_NONE;
  assign i_valid = g == G_I && rvalid, i_done = g == G_I && ack;
  assign d_valid = g == G_D && rvalid, d_done = g == G_D && ack;
endmodule
