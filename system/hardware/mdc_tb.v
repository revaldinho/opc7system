// mdc_tb.v - random test of the multiply and divide co-processor (opc7_mdc.v), against Verilog's own
// 64-bit arithmetic: multiplies, 64/32 and 32/32 divides, signed and unsigned, with operands of random
// sizes and the edge cases (0, 1, -1, -2^31, division by zero, overflow), the leading zero count and
// the status. Also counts the divides' cycles.
// Run (in system/): iverilog -o build/mdc_sim hardware/mdc_tb.v hardware/opc7_mdc.v && vvp -n build/mdc_sim [+n=N] [+seed=S]
`timescale 1ns / 1ps
module mdc_tb;
  reg         clk = 0, rst = 1, wr = 0;
  reg  [3:0]  a = 0;
  reg  [31:0] wdata = 0;
  wire [31:0] rdata;
  wire        busy;
  opc7_mdc dut(.clk(clk), .rst(rst), .wr(wr), .a(a), .wdata(wdata), .rdata(rdata), .busy(busy));
  always #5 clk = !clk;

  integer seed = 1, n = 200000, i, errors = 0, ndiv = 0, dcycles = 0, maxc = 0, c;
  reg  [31:0] x, y, z, hi, lo, eh, el, ef;
  reg  [63:0] u, uq, ur;
  reg  signed [63:0] s, sq, sr;
  reg  [2:0]  op;

  task out(input [3:0] ad, input [31:0] v);
    begin @(negedge clk) {wr, a, wdata} = {1'b1, ad, v}; @(negedge clk) wr = 0; end
  endtask
  task rd(input [3:0] ad, output [31:0] v);
    begin a = ad; #1 v = rdata; end
  endtask
  function [31:0] rnd(input integer dummy);            // a word of a random size, or an edge value
    reg [31:0] r; integer k;
    begin
      k = $urandom(seed) % 40; seed = seed + 1;
      r = $random(seed);
      case (k)
        0: rnd = 0;  1: rnd = 1;  2: rnd = 32'hFFFFFFFF;  3: rnd = 32'h80000000;  4: rnd = 32'h7FFFFFFF;
        default: rnd = k < 37 ? r >> (k % 32) : -(r >> (k % 32));
      endcase
    end
  endfunction
  task check(input [8*24-1:0] what);
    begin
      rd(4'd9, hi); rd(4'd8, lo); rd(4'd15, ef);
      if (hi !== eh || lo !== el || (op >= 3 && ef[1] !== ef_want)) begin
        errors = errors + 1;
        if (errors < 10) $display("ERROR %0s x %h y %h u %h: got %h:%h flag %b, want %h:%h flag %b",
                                  what, x, y, u, hi, lo, ef[1], eh, el, ef_want);
      end
    end
  endtask
  reg ef_want;

  initial begin
    if ($value$plusargs("seed=%d", seed)) ;
    if ($value$plusargs("n=%d", n)) ;
    repeat (3) @(negedge clk); rst = 0;
    for (i = 0; i < n; i = i + 1) begin
      op = $urandom(seed) % 7; seed = seed + 1;
      x = rnd(0); y = rnd(0);
      if (op == 0) op = 1;                             // (op: 1 mulu, 2 muls, 3 divu 64, 4 divs 64, 5 divu 32, 6 divs 32)
      case (op)
        1, 2: begin
          out(4'd0, x); out(op, y);
          u = op == 1 ? {32'h0, x} * {32'h0, y} : $signed({{32{x[31]}}, x}) * $signed({{32{y[31]}}, y});
          {eh, el} = u;
          while (busy) @(negedge clk);
          check(op == 1 ? "mulu" : "muls");
        end
        3, 4, 5, 6: begin
          // the dividend: 64 bits (often a product of two words, as muldiv's), or 32
          if (op <= 4) begin
            z = rnd(0);
            if ($urandom(seed) % 2) u = {rnd(0), z};
            else if (op == 4) u = $signed({{32{x[31]}}, x}) * $signed({{32{z[31]}}, z});
            else u = {32'h0, x} * {32'h0, z};
            seed = seed + 1;
            out(4'd9, u[63:32]); out(4'd8, u[31:0]);
          end else begin
            u = op == 6 ? {{32{x[31]}}, x} : {32'h0, x};
            out(4'd0, x);
          end
          ef_want = 0;
          if (y == 0) begin ef_want = 1; {eh, el} = {u[31:0], 32'h0}; end
          else if (op == 3 || op == 5) begin
            uq = u / {32'h0, y}; ur = u % {32'h0, y};
            if (uq[63:32] != 0) begin ef_want = 1; {eh, el} = {u[31:0], 32'h0}; end
            else {eh, el} = {ur[31:0], uq[31:0]};
          end else begin
            s = u; sq = s / $signed({{32{y[31]}}, y}); sr = s % $signed({{32{y[31]}}, y});
            uq = sq < 0 ? -sq : sq;
            if (uq[63:32] != 0) begin ef_want = 1; {eh, el} = {u[31:0], 32'h0}; end   // beyond 32 bits
            else begin
              {eh, el} = {sr[31:0], sq[31:0]};
              ef_want = sq > 64'sh7FFFFFFF || sq < -64'sh80000000;
            end
          end
          out(op, y);
          c = 1;
          while (busy) begin @(negedge clk); c = c + 1; end
          ndiv = ndiv + 1; dcycles = dcycles + c; if (c > maxc) maxc = c;
          check("div");
        end
      endcase
      // the leading zero count
      out(4'd0, x); rd(4'd10, hi);
      begin : clz
        integer k; reg [31:0] w; w = 32;
        for (k = 0; k < 32; k = k + 1) if (x[k]) w = 31 - k;
        if (hi !== w) begin errors = errors + 1; if (errors < 10) $display("ERROR clz %h: %0d", x, hi); end
      end
    end
    rd(4'd15, ef);
    if (ef[31:16] !== 16'h4D44) begin errors = errors + 1; $display("ERROR status %h", ef); end
    $display("mdc_tb: %0d operations, %0d divides of %0d cycles on average, at most %0d", n, ndiv, dcycles / ndiv, maxc);
    $display("mdc_tb: %0s", errors ? "FAIL" : "PASS");
    $finish;
  end
endmodule
