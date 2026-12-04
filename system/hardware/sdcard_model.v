// sdcard_model.v - an SD card in SPI mode, for testbenches (03/12/2026; ../../doc/storage.md): an SDHC
// card (block addressing) whose blocks are a disk image, IMAGE, read with $readmemh as one byte a line
// (xxd -p -c1 image > image.hex), SIZE bytes. It answers what the system's driver uses, as strictly as
// a real card where that catches mistakes:
//   - nothing until it has had at least 74 clocks with chip select off (the power-up rule)
//   - a command needs at least one byte of idle clocks (0xFF, chip select asserted) after chip select
//     falls and after the previous response: sooner, it is misread and answered out of step, as a real
//     card did (03/12/2026: FF FF C1 7F, R1 0x05 two bits late); drivers wait for 0xFF first
//   - CMD0 (R1 0x01, idle) and CMD8 (R7, the check pattern echoed) only with their CRC right (0x95,
//     0x87 for the usual arguments: SPI mode still checks those two); otherwise R1 with the CRC bit
//   - CMD55 then ACMD41: busy (0x01) for BUSY_N tries, then ready (0x00)
//   - CMD58: R3, the OCR with power up done and CCS (SDHC)
//   - CMD17: R1 0x00, NAC bytes of 0xFF, the token 0xFE, the 512 bytes of the block (arg is a block
//     number), two CRC bytes (0xFF, unchecked by hosts in SPI mode)
//   - CMD24 (04/12/2026): R1 0x00; then, after any 0xFF bytes, the token 0xFE, 512 bytes and 2 CRC
//     bytes (unchecked): the data response 0x05 and BUSY_W bytes of 0x00 (busy) before 0xFF. The block
//     goes into the image (later reads see it) and is logged to WLOG (one line a block: its number, 8
//     hex digits, then its 512 bytes in hex), which sdapply.py applies to the image file
//   - CMD16: R1 (accepted); others: R1 0x04 (illegal command)
//   - TYPE: 0 SDHC (the default), 1 SDSC version 2 (CCS clear: CMD17's argument a byte address, a
//     multiple of 512), 2 SDSC version 1 (as 1, and CMD8 is an illegal command, R1 0x05)
// Bytes are taken on SCK's rising edge, MSB first; MISO changes T_ODLY ns after the falling edge (and as
// chip select falls), high when there is nothing to send or chip select is off. T_ODLY is the round
// trip as the system sees it on the Tang Nano 20K (03/12/2026): the card's output delay (up to 14 ns
// by the SD specification) with the SCK pin's delay, the 22R, the traces and MISO's way back, about
// 37-38 ns (sampling at the rising edge failed there from 13.5 MHz, a 37 ns half period, up). Each response comes NCR (1) bytes after the command.
// It counts commands by kind for the testbench (n_cmd17...) and reports what it does with +sdtrace.
`timescale 1ns / 1ps
module sdcard_model #(parameter IMAGE = "sd.hex", SIZE = 1048576, BUSY_N = 3, NAC = 4, T_ODLY = 38.0,
                      TYPE = 0, BUSY_W = 20, WLOG = "sdwrites.hex") (
  input sck, input mosi, input cs_n, output miso);

  reg [7:0] mem [0:SIZE-1];
  integer i;
  initial begin
    for (i = 0; i < SIZE; i = i + 1) mem[i] = 8'h00;
    if (IMAGE != "") $readmemh(IMAGE, mem);
  end
  reg trace = 1'b0;
  initial trace = $test$plusargs("sdtrace");

  // the output queue: bytes to send, 0xFF when it is empty
  reg [7:0] q [0:1023];
  integer qh = 0, qt = 0;
  task put(input [7:0] b); begin q[qt % 1024] = b; qt = qt + 1; end endtask

  reg [7:0] rxb = 8'h00, txb = 8'hFF;
  integer k2;
  integer nb = 0, idle_clocks = 0, ncmd = 0, acmd_tries = 0;
  reg awake = 1'b0, idle = 1'b1, app = 1'b0;
  integer quiet = 0;                               // idle bytes since chip select fell or the last response
  reg soon = 1'b0;                                 // the command now arriving came with none
  reg [7:0] cmd [0:5];
  integer n_cmd0 = 0, n_cmd8 = 0, n_acmd41 = 0, n_cmd58 = 0, n_cmd17 = 0, n_cmd24 = 0, n_bad = 0, n_soon = 0;
  integer wstate = 0, wn = 0, wblk = 0, wf = 0;    // CMD24: 1 waiting for the token, 2 the data (wn bytes)
  reg [7:0] wbuf [0:513];
  reg out = 1'b1;
  assign miso = cs_n ? 1'b1 : out;

  // a command's 6 bytes: answer it
  task command;
    reg [5:0] c;
    reg [31:0] arg;
    integer k;
    begin
      c = cmd[0][5:0];
      arg = {cmd[1], cmd[2], cmd[3], cmd[4]};
      put(8'hFF);                                         // NCR
      if (trace) $display("sdcard_model: CMD%0d %h crc %h%s", c, arg, cmd[5], app ? " (app)" : "");
      if (c == 6'd0) begin
        n_cmd0 = n_cmd0 + 1;
        if (cmd[5] != 8'h95) put(8'h09);                  // CRC error, idle
        else begin idle = 1'b1; put(8'h01); end
        app = 1'b0;
      end else if (c == 6'd8) begin
        n_cmd8 = n_cmd8 + 1;
        if (TYPE == 2) put(8'h05);                        // a version 1 card: an illegal command
        else if (cmd[5] != 8'h87 && arg == 32'h000001AA) put(8'h09);
        else begin put(8'h01); put(8'h00); put(8'h00); put(arg[15:8]); put(arg[7:0]); end
        app = 1'b0;
      end else if (c == 6'd55) begin
        put(idle ? 8'h01 : 8'h00);
        app = 1'b1;
      end else if (c == 6'd41 && app) begin
        n_acmd41 = n_acmd41 + 1;
        acmd_tries = acmd_tries + 1;
        if (acmd_tries > BUSY_N) idle = 1'b0;
        put(idle ? 8'h01 : 8'h00);
        app = 1'b0;
      end else if (c == 6'd58) begin
        n_cmd58 = n_cmd58 + 1;
        put(idle ? 8'h01 : 8'h00);
        put(idle ? 8'h00 : TYPE == 0 ? 8'hC0 : 8'h80); put(8'hFF); put(8'h80); put(8'h00);   // OCR: busy bit 31, CCS bit 30
        app = 1'b0;
      end else if (c == 6'd16) begin
        put(idle ? 8'h01 : 8'h00);
        app = 1'b0;
      end else if (c == 6'd17 && !idle && TYPE != 0 && arg[8:0] != 0) begin
        put(8'h20);                                       // SDSC: a byte address not on a block: address error
        app = 1'b0;
      end else if (c == 6'd17 && !idle) begin
        n_cmd17 = n_cmd17 + 1;
        if (TYPE != 0) arg = arg >> 9;                    // SDSC: byte addresses
        put(8'h00);
        for (k = 0; k < NAC; k = k + 1) put(8'hFF);
        put(8'hFE);
        for (k = 0; k < 512; k = k + 1) put(arg * 512 + k < SIZE ? mem[arg * 512 + k] : 8'h00);
        put(8'hFF); put(8'hFF);
        app = 1'b0;
      end else if (c == 6'd24 && !idle && TYPE != 0 && arg[8:0] != 0) begin
        put(8'h20);
        app = 1'b0;
      end else if (c == 6'd24 && !idle) begin
        n_cmd24 = n_cmd24 + 1;
        wblk = TYPE != 0 ? arg >> 9 : arg;
        put(8'h00);
        wstate = 1;
        app = 1'b0;
      end else begin
        n_bad = n_bad + 1;
        put(8'h04 | {7'b0, idle});                        // illegal command
        app = 1'b0;
      end
    end
  endtask

  always @(posedge sck) begin
    if (cs_n) begin
      if (idle_clocks < 1000) idle_clocks = idle_clocks + 1;
    end else begin
      rxb = {rxb[6:0], mosi};
      nb = nb + 1;
      if (nb == 8) begin
        nb = 0;
        if (!awake && idle_clocks >= 74) awake = 1'b1;
        if (awake && wstate == 2) begin           // a block's data
          wbuf[wn] = rxb; wn = wn + 1;
          if (wn == 514) begin
            wstate = 0;
            if (trace) $display("sdcard_model: block %0d written", wblk);
            for (k2 = 0; k2 < 512; k2 = k2 + 1) if (wblk * 512 + k2 < SIZE) mem[wblk * 512 + k2] = wbuf[k2];
            if (wf == 0) wf = $fopen(WLOG, "w");
            $fwrite(wf, "%08h", wblk);
            for (k2 = 0; k2 < 512; k2 = k2 + 1) $fwrite(wf, "%02h", wbuf[k2]);
            $fwrite(wf, "\n"); $fflush(wf);
            put(8'h05);
            for (k2 = 0; k2 < BUSY_W; k2 = k2 + 1) put(8'h00);
            quiet = 0;
          end
        end
        else if (awake && wstate == 1 && rxb == 8'hFE && qh >= qt) begin wstate = 2; wn = 0; end
        else if (awake) begin
          if (ncmd == 0 && rxb[7:6] == 2'b01) begin cmd[0] = rxb; ncmd = 1; soon = quiet == 0; end
          else if (ncmd > 0) begin
            cmd[ncmd] = rxb; ncmd = ncmd + 1;
            if (ncmd == 6) begin
              ncmd = 0; quiet = 0;
              if (soon) begin                   // misread: answered out of step, not obeyed
                if (trace) $display("sdcard_model: a command with no idle byte before it: out of step");
                n_soon = n_soon + 1;
                put(8'hFF); put(8'hFF); put(8'hC1); put(8'h7F);
              end
              else command;
            end
          end
          else if (rxb == 8'hFF && !from_q) quiet = quiet + 1;    // an idle byte: the card sent nothing
        end
      end
    end
  end

  // MISO: each bit set before the rising edge that samples it, so at the falling edge before; the first
  // bit of a byte at the last falling edge of the one before, or when chip select falls
  integer ob = 0;
  reg from_q = 1'b0;                               // the byte going out now is a response's
  task next_byte; begin
    from_q = qh < qt;
    if (qh < qt) begin txb = q[qh % 1024]; qh = qh + 1; end else txb = 8'hFF;
    out <= #(T_ODLY) txb[7]; ob = 0;
  end endtask
  always @(negedge cs_n) begin quiet = 0; next_byte; end
  always @(negedge sck) if (!cs_n) begin
    if (ob == 7) next_byte;
    else begin out <= #(T_ODLY) txb[6 - ob]; ob = ob + 1; end
  end
  always @(posedge cs_n) begin nb = 0; out = 1'b1; end
endmodule
