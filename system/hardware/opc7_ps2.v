// opc7_ps2.v - PS/2 keyboard receiver for the OPC7 system (30/11/2026). The keyboard drives its clock
// (10-16.7 kHz) and data lines, open collector with pull-ups; a frame is a start bit (0), 8 data bits
// LSB first, odd parity and a stop bit (1), each data bit valid at the falling edge of the clock.
// Both lines are synchronised to clk and the clock is filtered (a level must hold FILT cycles), so a
// slow or ringing edge counts once. A frame not finished within TIMEOUT_US of its last edge is dropped
// (a keyboard plugged in mid-frame, a lost edge). Good bytes go into a FIFO of 2**FW entries.
// Two registers (a = I/O address bit 0):
//   0  status   read:  bit 0 a byte waiting, bit 1 a frame was bad (parity, start or stop bit), bit 2
//                      a byte was lost (the FIFO full); bits 1 and 2 stay set until written
//               write: 1s in bits 1 and 2 clear them; bit 3 empties the FIFO
//   1  data     read:  pop a byte (0 if there is none)
// rx_ready is status bit 0, for the interrupt controller (a level). Sending to the keyboard (its LEDs)
// is for later: clk_oe and dat_oe, which pull the lines low, are 0 for now.
module opc7_ps2 #(parameter CLK_KHZ = 81000, FW = 4, FILT = 16, TIMEOUT_US = 200) (
  input clk, input rst, input rd, input wr, input a, input [7:0] wdata, output [31:0] rdata,
  input ps2_clk, input ps2_dat, output clk_oe, output dat_oe, output rx_ready);

  localparam TO = CLK_KHZ * TIMEOUT_US / 1000;          // the timeout in cycles
  assign clk_oe = 1'b0, dat_oe = 1'b0;

  // synchronisers, and the clock's filter: kf follows ks once ks has held FILT cycles
  reg [2:0] cs = 3'b111, ds = 3'b111;
  reg       kf = 1'b1;
  reg [$clog2(FILT+1)-1:0] fc = 0;
  always @(posedge clk) begin
    cs <= {cs[1:0], ps2_clk};
    ds <= {ds[1:0], ps2_dat};
    if (cs[2] == kf) fc <= 0;
    else if (fc == FILT - 1) begin kf <= cs[2]; fc <= 0; end
    else fc <= fc + 1'b1;
  end
  wire fall = kf && cs[2] == 1'b0 && fc == FILT - 1;    // the filtered clock goes low this cycle

  // the frame: n bits so far into sh (LSB first: the start bit ends up in sh[0])
  reg [10:0] sh = 0;
  reg [3:0]  n = 0;
  reg [$clog2(TO+1)-1:0] idle = 0;
  reg        got = 1'b0, bad = 1'b0;
  reg [7:0]  byte_q = 0;
  always @(posedge clk) begin
    got <= 1'b0;
    if (rst) begin n <= 0; idle <= 0; end
    else if (fall) begin
      sh <= {ds[2], sh[10:1]};
      idle <= 0;
      if (n == 10) begin                                  // the stop bit: the frame is complete
        n <= 0;
        // sh[1] is the start bit now, sh[9:2] the data, sh[10] the parity, ds[2] the stop bit
        if (sh[1] == 1'b0 && ds[2] == 1'b1 && ^sh[10:2] == 1'b1) begin got <= 1'b1; byte_q <= sh[9:2]; end
        else bad <= 1'b1;
      end
      else n <= n + 1'b1;
    end
    else if (n != 0) begin
      if (idle == TO) begin n <= 0; idle <= 0; end        // timed out: drop the frame
      else idle <= idle + 1'b1;
    end
    if (rst || (wr && !a && wdata[1])) bad <= 1'b0;
  end

  // the FIFO
  reg [7:0]  mem [0:(1<<FW)-1];
  reg [FW:0] wp = 0, rp = 0;
  reg        lost = 1'b0;
  wire       empty = wp == rp, full = wp == {~rp[FW], rp[FW-1:0]};
  always @(posedge clk) begin
    if (rst || (wr && !a && wdata[3])) begin wp <= 0; rp <= 0; end
    else begin
      if (got && !full) begin mem[wp[FW-1:0]] <= byte_q; wp <= wp + 1'b1; end
      if (rd && a && !empty) rp <= rp + 1'b1;
    end
    if (rst || (wr && !a && wdata[2])) lost <= 1'b0;
    else if (got && full) lost <= 1'b1;
  end
  assign rx_ready = !empty;
  assign rdata = a ? {24'b0, empty ? 8'b0 : mem[rp[FW-1:0]]} : {29'b0, lost, bad, !empty};
endmodule
