// SPI mode 0 byte master (CPOL=0, CPHA=0): MISO sampled on SCLK rising edge,
// MOSI changes on SCLK falling edge. One call = 8 bits, MSB first.
// CS_N is managed by the caller (adxl362_controller).
// SCLK frequency = clk / (2*CLK_DIV)  ->  100 MHz / 100 = 1 MHz (ADXL362 max 8 MHz)
module spi_byte_master #(
    parameter integer CLK_DIV = 50
) (
    input  wire       clk,
    input  wire       start,
    input  wire [7:0] tx_data,
    output reg  [7:0] rx_data = 8'h00,
    output reg        busy    = 1'b0,
    output reg        done    = 1'b0,   // 1-clk pulse, same cycle busy falls
    output reg        sclk    = 1'b0,
    output reg        mosi    = 1'b0,
    input  wire       miso
);
    localparam [1:0] IDLE=2'd0, LOW=2'd1, HIGH=2'd2, FINISH=2'd3;
    reg [1:0] state = IDLE;
    reg [7:0] tx_shift = 8'h00;
    reg [7:0] rx_shift = 8'h00;
    reg [3:0] bit_count = 4'd0;
    reg [15:0] div_count = 16'd0;

    // MISO comes from outside the FPGA clock domain -> 2-FF synchroniser.
    reg miso_s1 = 1'b0, miso_s2 = 1'b0;
    always @(posedge clk) begin miso_s1 <= miso; miso_s2 <= miso_s1; end

    always @(posedge clk) begin
        done <= 1'b0;
        case (state)
            IDLE: begin
                sclk <= 1'b0;
                busy <= 1'b0;
                if (start) begin
                    tx_shift  <= tx_data;
                    rx_shift  <= 8'h00;
                    bit_count <= 4'd0;
                    div_count <= 16'd0;
                    busy      <= 1'b1;
                    mosi      <= tx_data[7];   // first bit set up before 1st rising edge
                    state     <= LOW;
                end
            end
            LOW: begin   // SCLK low half-period
                if (div_count == CLK_DIV-1) begin
                    div_count <= 16'd0;
                    sclk      <= 1'b1;
                    rx_shift  <= {rx_shift[6:0], miso_s2};   // sample on rising edge
                    state     <= HIGH;
                end else div_count <= div_count + 1'b1;
            end
            HIGH: begin  // SCLK high half-period
                if (div_count == CLK_DIV-1) begin
                    div_count <= 16'd0;
                    sclk      <= 1'b0;
                    if (bit_count == 4'd7) state <= FINISH;
                    else begin
                        bit_count <= bit_count + 1'b1;
                        tx_shift  <= {tx_shift[6:0], 1'b0};
                        mosi      <= tx_shift[6];            // next bit on falling edge
                        state     <= LOW;
                    end
                end else div_count <= div_count + 1'b1;
            end
            FINISH: begin
                rx_data <= rx_shift;
                busy    <= 1'b0;
                done    <= 1'b1;
                mosi    <= 1'b0;
                state   <= IDLE;
            end
        endcase
    end
endmodule
