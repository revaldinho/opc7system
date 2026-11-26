// opc7_int.v - the OPC7 system's interrupt controller and counter/timers (26/11/2026). Both are I/O
// devices of 16 registers (a = I/O address bits 3-0); wr is a one-cycle strobe, acted on at the clock
// edge, and rdata is the value a read at that edge returns. Undefined registers read 0.
//
// opc7_intc: N sources share the CPU's interrupt line (irq, registered; int_b[0] is its inverse).
// A source in EDGE is an event, a one-cycle pulse latched until cleared; the others are levels,
// pending while they are high (a FIFO not empty), so they are cleared by serving the device.
//   0  pending  read: the sources wanting service, masked or not; write: clear the latched events
//               whose bits are 1 (the levels are unaffected)
//   1  mask     read/write: 1 lets a source interrupt (reset: 0, none)
//   2  which    read: the number of the lowest numbered source that is pending and not masked (the
//               highest priority), or 0xFFFFFFFF if there is none
// An event in the same cycle as a write clearing it stays pending. The handler serves sources until
// which reads 0xFFFFFFFF, then returns (rti): irq follows a cleared source a cycle later.
module opc7_intc #(parameter N = 8, parameter [N-1:0] EDGE = 0) (
  input clk, input rst, input wr, input [3:0] a, input [31:0] wdata, output [31:0] rdata,
  input [N-1:0] src, output reg irq = 1'b0);
  reg  [N-1:0] ev = 0, mask = 0;
  wire [N-1:0] pend = ev | (src & ~EDGE), live = pend & mask;
  reg  [31:0]  which;
  integer i;
  always @* begin
    which = 32'hFFFFFFFF;
    for (i = N - 1; i >= 0; i = i - 1) if (live[i]) which = i;
  end
  assign rdata = a == 4'h0 ? pend : a == 4'h1 ? mask : a == 4'h2 ? which : 32'h0;
  always @(posedge clk)
    if (rst) {ev, mask, irq} <= 0;
    else begin
      ev   <= ((wr && a == 4'h0) ? ev & ~wdata[N-1:0] : ev) | (src & EDGE);
      if (wr && a == 4'h1) mask <= wdata[N-1:0];
      irq  <= |live;
    end
endmodule

// opc7_timer: a cycle counter and two timers, counting cycles of clk.
//   0  cycles   read: clk cycles since reset, wrapping (every 53 s at 81 MHz)
//   1  clock    read: CLK_KHZ, the clock in kHz, for setting periods
//   4  period 1   read/write: an event every this many cycles (0: every 2**32); a write also
//                 restarts the count, so the next event is a whole period later
//   5  count 1    read: cycles left until the next event, less one
//   6  control 1  read/write: bit 0 run, bit 1 one-shot (at the event, run is cleared). Reset: 0
//   8-10          timer 2, the same
// ev[n] is a one-cycle pulse at timer n+1's events, for the interrupt controller.
module opc7_timer #(parameter CLK_KHZ = 54000) (
  input clk, input rst, input wr, input [3:0] a, input [31:0] wdata, output [31:0] rdata,
  output [1:0] ev);
  reg [31:0] cycles = 0;
  reg [31:0] period [0:1], count [0:1];
  reg [1:0]  run = 0, oneshot = 0, ev_q = 0;
  assign ev = ev_q;
  wire       t = a[3];                       // timer 2 at 8-10, timer 1 at 4-6
  wire [31:0] tr = a[1:0] == 2'd0 ? period[t] : a[1:0] == 2'd1 ? count[t] : a[1:0] == 2'd2 ? {30'b0, oneshot[t], run[t]} : 32'h0;
  assign rdata = a == 4'h0 ? cycles : a == 4'h1 ? CLK_KHZ : (a[3:2] == 2'b01 || a[3:2] == 2'b10) ? tr : 32'h0;
  integer n;
  initial for (n = 0; n < 2; n = n + 1) begin period[n] = 0; count[n] = 0; end
  always @(posedge clk) begin
    cycles <= rst ? 32'h0 : cycles + 1;
    for (n = 0; n < 2; n = n + 1)
      if (rst) begin
        {run[n], oneshot[n], ev_q[n]} <= 0;
        period[n] <= 0; count[n] <= 0;
      end else begin
        ev_q[n] <= run[n] && count[n] == 0;
        if (wr && a == 4 * (n + 1)) begin period[n] <= wdata; count[n] <= wdata - 1; end
        else if (run[n]) begin
          if (count[n] != 0) count[n] <= count[n] - 1;
          else begin count[n] <= period[n] - 1; if (oneshot[n]) run[n] <= 1'b0; end
        end
        if (wr && a == 4 * (n + 1) + 2) {oneshot[n], run[n]} <= wdata[1:0];
      end
  end
endmodule
