// opc7_mdc.v - the multiply and divide co-processor, an I/O device (20/12/2026). See doc/README.md.
// Registers (a, the I/O address's low 4 bits; the system puts it at 0x90-0x9F):
//   write 0      A, an operand
//   write 1, 2   B: start the 32 x 32 -> 64 bit multiply {HI, LO} := A * B, unsigned (1) or signed (2)
//   write 3, 4   the divisor D: start the divide of {HI, LO} (64 bits) by D, unsigned (3) or signed (4)
//   write 5, 6   the divisor D: start the divide of A by D, unsigned (5) or signed (6)
//   write 8, 9   LO, HI
//   read  0      A
//   read  8, 9   LO, HI: the product's low and high words, or the quotient and the remainder. The system
//                holds the read (dwait) while busy is high, so a result can be read at once
//   read  10     the number of leading zeros in A (32 if A is 0)
//   read  15     status: 0x4D44 ("MD") in bits 31-16; bit 1 the last divide overflowed or divided by zero,
//                bit 0 busy
// A divide leaves the quotient in LO and the remainder in HI. Signed, the quotient is truncated towards
// zero and the remainder takes the dividend's sign (BCPL's / and MOD). Division by zero, or an unsigned
// quotient of more than 32 bits, gives LO = 0 and HI = the dividend's low word, and sets bit 1; a signed
// quotient out of the signed range gives its low 32 bits (as the software did: -2^31 / -1 is -2^31) and
// sets bit 1 too. A multiply takes 2 cycles. A divide runs in the background: 6 cycles and then one for
// each bit of its quotient, counted from the divisor's top bit to the dividend's and rounded up to a
// multiple of 8 (at most 32: 38 cycles, a 16-bit quotient 22), so code between starting it and reading the result is free. Starting an operation, or writing LO or HI,
// while one runs abandons it. Interrupt handlers must not use the unit (or must save and restore it).
// keep_hierarchy: synthesised as a module of its own, so that its long carry chains don't set the depth
// that ABC maps the whole flattened system to (built flat, the CPU's paths on the Tang Nano got 2-3 LUTs
// deeper: 70 MHz, against 84 without the unit)
(* keep_hierarchy *)
module opc7_mdc (
  input             clk, rst,
  input             wr,
  input      [3:0]  a,
  input      [31:0] wdata,
  output     [31:0] rdata,
  output            busy
);
  localparam S_IDLE = 4'd0, S_MUL1 = 4'd1, S_MUL2 = 4'd2, S_DABS = 4'd3, S_DCLZ = 4'd4, S_DTB = 4'd8,
             S_DINIT = 4'd5, S_DRUN = 4'd6, S_DFIX = 4'd7;
  reg  [3:0]  state = S_IDLE;
  reg  [31:0] A = 0, HI = 0, LO = 0;
  reg  [5:0]  clza = 6'd32;                                   // A's leading zeros, counted as A is written
  reg         flag = 1'b0;
  assign busy = state != S_IDLE;

  function [5:0] clz32(input [31:0] v);
    integer i;
    begin
      clz32 = 6'd32;
      for (i = 0; i < 32; i = i + 1) if (v[i]) clz32 = 6'd31 - i;
    end
  endfunction

  // the multiply: four partial products of 17 x 17 bits (signed: the high halves carry the sign, or a 0
  // when unsigned), each one of the FPGA's 18 x 18 multipliers, registered, then added
  reg  [31:0] ma = 0, mb = 0;
  reg         msg = 1'b0;
  wire signed [16:0] ah = {msg & ma[31], ma[31:16]}, bh = {msg & mb[31], mb[31:16]};
  wire signed [16:0] al = {1'b0, ma[15:0]}, bl = {1'b0, mb[15:0]};
  reg  signed [33:0] p_ll = 0, p_lh = 0, p_hl = 0, p_hh = 0;
  wire signed [63:0] prod = $signed(p_ll) + ($signed(p_lh) <<< 16) + ($signed(p_hl) <<< 16) + ($signed(p_hh) <<< 32);

  // the divide: N the dividend as started, then its magnitude, then (Q) the dividend's bits still to
  // come, MSB first, with the quotient's bits shifted in at the bottom; D the divisor, then its
  // magnitude; R the partial remainder; nlo the dividend's low word, for a failed divide. The dividend
  // bits sure to give 0 quotient bits (t, from 32 to 64) are skipped a byte at a time (t a multiple of
  // 8), which keeps the shifts that start the divide to 5 ways each.
  reg  [63:0] N = 0;
  reg  [31:0] D = 0, R = 0, nlo = 0;
  reg         dsg = 1'b0, sq = 1'b0, sr = 1'b0, ovf = 1'b0;
  reg  [2:0]  tb = 0;                                         // t / 8 - 4: 0-4
  reg  [6:0]  cnt = 0;
  reg  [6:0]  clzn = 0, ld = 0;                               // N's leading zeros, D's bits (counted in S_DCLZ)
  wire [6:0]  tt   = clzn + ld - 7'd1;                        // dividend bits sure to give 0 quotient bits
  wire [32:0] r2   = {R, N[63]};
  wire        ge   = r2 >= {1'b0, D};
  wire [31:0] qv   = sq ? -N[31:0] : N[31:0], rv = sr ? -R : R;
  wire        sovf = dsg && (sq ? N[31:0] > 32'h80000000 : N[31]);   // out of the signed range

  always @(posedge clk) begin
    if (rst) begin
      state <= S_IDLE; flag <= 1'b0;
    end else if (wr) begin
      case (a)
        4'd0: begin A <= wdata; clza <= clz32(wdata); end
        4'd1, 4'd2: begin ma <= A; mb <= wdata; msg <= a[1]; state <= S_MUL1; end
        4'd3, 4'd4: begin N <= {HI, LO}; nlo <= LO; D <= wdata; dsg <= a == 4'd4; state <= S_DABS; end
        4'd5, 4'd6: begin N <= {{32{a == 4'd6 && A[31]}}, A}; nlo <= A; D <= wdata; dsg <= a == 4'd6; state <= S_DABS; end
        4'd8: begin LO <= wdata; state <= S_IDLE; end
        4'd9: begin HI <= wdata; state <= S_IDLE; end
        default: ;
      endcase
    end else case (state)
      S_MUL1: begin
        p_ll <= al * bl; p_lh <= al * bh; p_hl <= ah * bl; p_hh <= ah * bh;
        state <= S_MUL2;
      end
      S_MUL2: begin {HI, LO} <= prod; state <= S_IDLE; end
      S_DABS: begin
        if (dsg && N[63]) N <= -N;
        if (dsg && D[31]) D <= -D;
        sq <= dsg && (N[63] ^ D[31]); sr <= dsg && N[63];
        state <= S_DCLZ;
      end
      S_DCLZ: begin
        ovf  <= D == 0 || N[63:32] >= D;                      // (also when D is 0)
        clzn <= N[63:32] != 0 ? {1'b0, clz32(N[63:32])} : 7'd32 + clz32(N[31:0]);
        ld   <= 7'd32 - clz32(D);
        state <= S_DTB;
      end
      S_DTB: begin                                            // (a cycle of its own: the counts are deep)
        tb  <= tt < 7'd32 ? 3'd0 : tt >= 7'd64 ? 3'd4 : tt[5:3] - 3'd4;   // (tt 32-63: tt / 8 - 4, rounded down)
        state <= S_DINIT;
      end
      S_DINIT: begin
        if (ovf) begin
          {HI, LO} <= {nlo, 32'h0}; flag <= 1'b1; state <= S_IDLE;
        end else begin
          case (tb)                                           // R := N >> (64 - t) (its top bits are 0), N := N << t
            3'd0: begin R <= N[63:32];         N <= {N[31:0], 32'h0}; end
            3'd1: begin R <= N[55:24];  N <= {N[23:0], 40'h0}; end
            3'd2: begin R <= N[47:16]; N <= {N[15:0], 48'h0}; end
            3'd3: begin R <= N[39:8]; N <= {N[7:0], 56'h0};  end
            default: begin R <= N[31:0];       N <= 64'h0; end   // t = 64: N < D
          endcase
          cnt <= 7'd32 - {tb, 3'b000};
          state <= tb == 3'd4 ? S_DFIX : S_DRUN;
        end
      end
      S_DRUN: begin
        R <= ge ? r2[31:0] - D : r2[31:0];
        N <= {N[62:0], ge};
        cnt <= cnt - 7'd1;
        if (cnt == 7'd1) state <= S_DFIX;
      end
      S_DFIX: begin
        {HI, LO} <= {rv, qv}; flag <= sovf; state <= S_IDLE;
      end
      default: state <= S_IDLE;
    endcase
  end

  assign rdata = a == 4'd0  ? A :
                 a == 4'd8  ? LO :
                 a == 4'd9  ? HI :
                 a == 4'd10 ? {26'h0, clza} :
                 a == 4'd15 ? {16'h4D44, 14'h0, flag, busy} : 32'h0;
endmodule
