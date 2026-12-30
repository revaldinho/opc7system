// mcp7940_model.v - a model of the ULX3S's calendar clock, a Microchip MCP7940N, on I2C (30/12/2026),
// for sys_tb.v: its registers at address 0x6F, written and read as the chip has them (a register
// address, then bytes from there on, the address counting up). OSCRUN (register 3, bit 5) reads as ST
// (register 0, bit 7): the oscillator starts and stops at once. The time doesn't advance. The lines
// are sampled at clk, as the system's own GPIO inputs are; sda_low pulls SDA low (the chip's
// acknowledgements and its data). All registers start at 0, the oscillator off, as a chip that lost
// its power without a battery: +rtcset starts it at 30 Dec 2026 14:31:05, a Wednesday (weekday 4).
module mcp7940_model(input clk, input scl, input sda, output reg sda_low = 0);
  localparam IDLE = 0, ADDR = 1, REG = 2, DATA = 3;
  reg [7:0] regs [0:127];
  reg [1:0] st = IDLE;
  reg [6:0] ptr = 0;
  reg [7:0] sh = 0, out = 0;
  reg [3:0] k = 0;                  // SCL's falls in this byte
  reg       tx = 0, rd = 0;         // sending (a read); the address byte asked for a read
  reg       scl_q = 1, sda_q = 1;
  reg       skip = 0;               // the fall of SCL that ends a start condition: not a bit's
  integer   i;
  initial begin
    for (i = 0; i < 128; i = i + 1) regs[i] = 8'h0;
    if ($test$plusargs("rtcset")) begin
      regs[0] = 8'h85; regs[1] = 8'h31; regs[2] = 8'h14; regs[3] = 8'h0C;   // ST, 05 s; 31 min; 14 h; VBATEN, Wednesday
      regs[4] = 8'h30; regs[5] = 8'h12; regs[6] = 8'h26;                      // 30 Dec 2026
    end
  end
  function [7:0] rdreg(input [6:0] a);
    rdreg = a == 7'h3 ? {regs[3][7:6], regs[0][7], regs[3][4:0]} : regs[a];
  endfunction
  wire rise = scl && !scl_q, fall = !scl && scl_q;
  wire start = scl && scl_q && sda_q && !sda, stop = scl && scl_q && !sda_q && sda;
  reg dbg = 0;
  initial dbg = $test$plusargs("rtcdebug");   // +rtcdebug: each start, stop and byte shown
  always @(posedge clk) if (dbg) begin
    if (start) $display("rtc: start");
    if (stop) $display("rtc: stop");
    if (fall && !tx && k == 7 && st != IDLE) $display("rtc: byte %h (state %0d)", sh, st);
    if (fall && tx && k == 8) $display("rtc: sent %h", out);
  end
  always @(posedge clk) begin
    {scl_q, sda_q} <= {scl, sda};
    if (start) begin
      st <= ADDR; k <= 0; tx <= 0; sda_low <= 0; skip <= 1;
    end else if (stop) begin
      st <= IDLE; tx <= 0; sda_low <= 0;
    end else if (st != IDLE && skip) begin
      if (fall) skip <= 0;
    end else if (st != IDLE) begin
      if (rise && !tx && k < 8) sh <= {sh[6:0], sda};
      if (rise && tx && k == 8 && sda) begin st <= IDLE; tx <= 0; sda_low <= 0; end   // the master's last: no ack
      if (fall && !tx) begin
        if (k == 7) begin                             // a byte in: acknowledge it, or not
          k <= 8;
          case (st)
            ADDR: if (sh[7:1] == 7'h6F) begin sda_low <= 1; rd <= sh[0]; st <= sh[0] ? DATA : REG; end
                  else st <= IDLE;
            REG:  begin sda_low <= 1; ptr <= sh[6:0]; st <= DATA; end
            DATA: begin
                    sda_low <= 1; ptr <= ptr + 1;
                    regs[ptr] <= ptr == 7'h3 ? {sh[7:6], regs[3][5], sh[4:0]} : sh;   // (OSCRUN is read-only)
                  end
            default: ;
          endcase
        end else if (k == 8) begin                    // the acknowledgement's end
          k <= 0; sda_low <= 0;
          if (rd && st == DATA) begin                 // a read: its first byte's top bit
            tx <= 1; out <= rdreg(ptr); sda_low <= !rdreg(ptr)[7];
          end
        end else k <= k + 1;
      end
      if (fall && tx && st != IDLE) begin
        if (k < 7) begin sda_low <= !out[6 - k]; k <= k + 1; end
        else if (k == 7) begin sda_low <= 0; k <= 8; end       // the master acknowledges
        else begin                                              // the next byte
          ptr <= ptr + 1; out <= rdreg(ptr + 1); sda_low <= !rdreg(ptr + 1)[7]; k <= 0;
        end
      end
    end
  end
endmodule
