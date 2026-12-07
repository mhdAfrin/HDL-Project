`timescale 1ns/1ps
// Self-checking: master sends 0xA5, behavioural slave (mode 0) returns 0x3C.
module tb_spi_byte_master;
    reg clk = 0, start = 0;
    reg [7:0] tx_data = 8'hA5;
    wire [7:0] rx_data;
    wire busy, done, sclk, mosi;
    reg  miso = 0;
    reg [7:0] slave_rx = 0;
    reg [7:0] slave_tx = 8'h3C;
    integer k = 0, errors = 0;

    spi_byte_master #(.CLK_DIV(4)) dut (
        .clk(clk), .start(start), .tx_data(tx_data), .rx_data(rx_data),
        .busy(busy), .done(done), .sclk(sclk), .mosi(mosi), .miso(miso));
    always #5 clk = ~clk;

    // slave: sample MOSI on rising SCLK, change MISO on falling SCLK
    always @(posedge sclk) slave_rx <= {slave_rx[6:0], mosi};
    always @(negedge sclk) begin
        k = k + 1;
        if (k < 8) miso <= slave_tx[7-k];
    end
    initial miso = slave_tx[7];   // first bit ready before 1st rising edge

    initial begin
        #100; @(posedge clk); start <= 1; @(posedge clk); start <= 0;
        wait (done); #50;
        if (rx_data !== 8'h3C)    begin $display("FAIL master rx=%h exp 3C", rx_data); errors = errors + 1; end
        if (slave_rx !== 8'hA5)   begin $display("FAIL slave rx=%h exp A5", slave_rx);   errors = errors + 1; end
        if (errors == 0) $display("PASS tb_spi_byte_master");
        $finish;
    end
endmodule
