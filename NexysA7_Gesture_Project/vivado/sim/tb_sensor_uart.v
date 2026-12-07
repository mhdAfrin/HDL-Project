`timescale 1ns/1ps
// System test: ADXL362 behavioural model + adxl362_controller + uart_sensor_stream.
// Checks: ID read, FILTER_CTL/POWER_CTL writes, 12-bit sign handling, burst read,
//         and the UART text line  "+0123,-0456,+1000\r\n".
module adxl362_model (input cs_n, input sclk, input mosi, output miso);
    reg [7:0] regs [0:63];
    reg [7:0] cmd, addr, b, v;
    reg miso_r = 1'b0;
    integer i;
    assign miso = cs_n ? 1'b0 : miso_r;
    initial begin
        for (i = 0; i < 64; i = i + 1) regs[i] = 8'h00;
        regs[0] = 8'hAD; regs[1] = 8'h1D; regs[2] = 8'hF2;
        // X=+123 (0x07B), Y=-456 (0xE38 -> high byte 0xFE), Z=+1000 (0x3E8)
        regs[8'h0E] = 8'h7B; regs[8'h0F] = 8'h00;
        regs[8'h10] = 8'h38; regs[8'h11] = 8'hFE;
        regs[8'h12] = 8'hE8; regs[8'h13] = 8'h03;
    end
    task recv_byte; integer j; begin
        for (j = 0; j < 8; j = j + 1) begin @(posedge sclk); b = {b[6:0], mosi}; end
    end endtask
    task send_byte(input [7:0] d); integer j; begin
        for (j = 0; j < 8; j = j + 1) begin @(negedge sclk); miso_r = d[7-j]; end
    end endtask
    always @(negedge cs_n) begin : txn
        recv_byte; cmd = b; recv_byte; addr = b;
        if (cmd == 8'h0B) forever begin send_byte(regs[addr]); addr = addr + 1; end
        else if (cmd == 8'h0A) forever begin recv_byte; regs[addr] = b; addr = addr + 1; end
    end
    always @(posedge cs_n) disable txn;
endmodule

module tb_sensor_uart;
    localparam integer CLKHZ = 10_000_000;          // reduced clock keeps sim short
    reg clk = 0;
    always #50 clk = ~clk;                          // 10 MHz
    wire mosi, sclk, cs_n, miso, tx;
    wire signed [11:0] x, y, z;
    wire sample_valid, ready, id_ok, error, busy, ubusy;
    wire [7:0] d_ad, d_mst, d_part;

    adxl362_model model (.cs_n(cs_n), .sclk(sclk), .mosi(mosi), .miso(miso));
    adxl362_controller #(.CLK_HZ(CLKHZ), .SAMPLE_HZ(50), .SPI_DIV(5)) dut (
        .clk(clk), .miso(miso), .mosi(mosi), .sclk(sclk), .cs_n(cs_n),
        .x(x), .y(y), .z(z), .sample_valid(sample_valid), .ready(ready),
        .id_ok(id_ok), .error(error), .devid_ad(d_ad), .devid_mst(d_mst),
        .partid(d_part), .busy(busy));
    uart_sensor_stream #(.CLK_HZ(CLKHZ), .BAUD(115200)) st (
        .clk(clk), .sample_valid(sample_valid), .x(x), .y(y), .z(z), .tx(tx), .busy(ubusy));

    // ---- UART receiver (sampled at bit centre) ----
    localparam integer BIT = CLKHZ / 115200;
    reg [7:0] line [0:31];
    integer n = 0;
    reg [7:0] rb;
    integer bi;
    initial forever begin
        @(negedge tx);
        repeat (BIT + BIT/2) @(posedge clk);
        for (bi = 0; bi < 8; bi = bi + 1) begin rb[bi] = tx; repeat (BIT) @(posedge clk); end
        line[n] = rb; n = n + 1;
    end

    integer errors = 0, samples = 0;
    always @(posedge clk) if (sample_valid) samples = samples + 1;

    reg [8*19-1:0] got, exp;
    integer q;
    initial begin
        exp = "+0123,-0456,+1000";   // 17 chars, then CR LF checked separately
        wait (n >= 19);
        for (q = 0; q < 17; q = q + 1) if (line[q] !== exp[8*(16-q) +: 8]) errors = errors + 1;
        if (line[17] !== 8'h0D || line[18] !== 8'h0A) errors = errors + 1;
        if (x !== 12'sd123 || y !== -12'sd456 || z !== 12'sd1000) begin
            $display("FAIL xyz = %0d,%0d,%0d", x, y, z); errors = errors + 1; end
        if (!id_ok || error || d_ad !== 8'hAD || d_mst !== 8'h1D || d_part !== 8'hF2) begin
            $display("FAIL id %h %h %h ok=%b", d_ad, d_mst, d_part, id_ok); errors = errors + 1; end
        if (model.regs[8'h2D] !== 8'h02 || model.regs[8'h2C] !== 8'h13) begin
            $display("FAIL config FILTER=%h POWER=%h", model.regs[8'h2C], model.regs[8'h2D]); errors = errors + 1; end
        // let a few more samples go by and make sure they keep coming at ~50 Hz
        #(60_000_000);
        if (samples < 4) begin $display("FAIL only %0d samples", samples); errors = errors + 1; end
        $write("line: ");
        for (q = 0; q < 17; q = q + 1) $write("%c", line[q]);
        $display("  (samples=%0d)", samples);
        if (errors == 0) $display("PASS tb_sensor_uart"); else $display("FAILED %0d errors", errors);
        $finish;
    end
    initial begin #900_000_000; $display("TIMEOUT"); $finish; end
endmodule
