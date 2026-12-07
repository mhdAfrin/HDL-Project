// ADXL362 initialisation + 50 Hz XYZ burst-read controller (SPI mode 0).
// ADXL362 commands: 0x0A = write register, 0x0B = read register (auto-increment).
//
// Start-up sequence:
//   1. wait BOOT_MS, soft reset (reg 0x1F <- 0x52), wait RESET_MS
//   2. read DEVID_AD, DEVID_MST, PARTID (0x00..0x02) -> must be 0xAD, 0x1D, 0xF2
//        mismatch -> error=1, retry after RETRY_MS (wiring / SPI problem)
//   3. FILTER_CTL (0x2C) <- FILTER_CTL_VAL   (default 0x13: +/-2 g, HALF_BW, ODR 100 Hz)
//   4. POWER_CTL  (0x2D) <- 0x02             (measurement mode), wait SETTLE_MS
//   5. every 1/SAMPLE_HZ s: burst-read 6 bytes from 0x0E (XL,XH,YL,YH,ZL,ZH)
//      12-bit result = {H[3:0], L[7:0]}  (upper nibble of H is sign extension)
//      +/-2 g range -> 1 mg/LSB, so 1 g ~ 1000 counts.
module adxl362_controller #(
    parameter integer CLK_HZ   = 100_000_000,
    parameter integer SAMPLE_HZ = 50,
    parameter integer SPI_DIV  = 50,          // SCLK = CLK_HZ/(2*SPI_DIV)
    parameter [7:0]   FILTER_CTL_VAL = 8'h13,
    parameter integer BOOT_MS   = 20,
    parameter integer RESET_MS  = 10,
    parameter integer SETTLE_MS = 100,
    parameter integer RETRY_MS  = 100
)(
    input  wire clk,
    input  wire miso,
    output wire mosi,
    output wire sclk,
    output reg  cs_n = 1'b1,
    output reg signed [11:0] x = 12'sd0,
    output reg signed [11:0] y = 12'sd0,
    output reg signed [11:0] z = 12'sd0,
    output reg  sample_valid = 1'b0,   // 1-clk pulse per new XYZ sample
    output reg  ready        = 1'b0,   // sensor configured and streaming
    output reg  id_ok        = 1'b0,   // IDs read back as AD / 1D / F2
    output reg  error        = 1'b0,   // ID mismatch (SPI/wiring problem)
    output reg  [7:0] devid_ad  = 8'h00,
    output reg  [7:0] devid_mst = 8'h00,
    output reg  [7:0] partid    = 8'h00,
    output wire busy
);
    localparam integer SAMPLE_DIV = CLK_HZ / SAMPLE_HZ;
    localparam integer MS         = CLK_HZ / 1000;

    reg        spi_start = 1'b0;
    reg  [7:0] spi_tx    = 8'h00;
    wire [7:0] spi_rx;
    wire       spi_done, spi_busy;

    spi_byte_master #(.CLK_DIV(SPI_DIV)) spi (
        .clk(clk), .start(spi_start), .tx_data(spi_tx),
        .rx_data(spi_rx), .busy(spi_busy), .done(spi_done),
        .sclk(sclk), .mosi(mosi), .miso(miso)
    );
    assign busy = spi_busy | ~cs_n;

    // ---- main FSM ---------------------------------------------------------
    localparam [3:0] S_DELAY=4'd0, S_DISPATCH=4'd1, S_CS=4'd2, S_BYTE=4'd3,
                     S_WAITB=4'd4, S_END=4'd5, S_CHECK=4'd6, S_IDLE=4'd7;
    reg [3:0]  state = S_DELAY;
    reg [31:0] delay_cnt = BOOT_MS * MS;       // power-up wait
    reg [31:0] sample_cnt = 32'd0;

    // operation list: 0 soft-reset, 1 read IDs, 2 FILTER_CTL, 3 POWER_CTL, 4 burst read XYZ
    reg [2:0]  op = 3'd0;
    reg        is_write = 1'b0;
    reg [7:0]  addr = 8'h00, wval = 8'h00;
    reg [3:0]  nbytes = 4'd3;                  // data bytes after cmd+addr
    reg [3:0]  idx = 4'd0;                     // 0=cmd, 1=addr, 2..=data
    reg [31:0] post_delay = 32'd0;
    reg [47:0] rxbuf = 48'd0;

    always @(posedge clk) begin
        spi_start    <= 1'b0;
        sample_valid <= 1'b0;

        // free-running sample timer
        if (sample_cnt < SAMPLE_DIV) sample_cnt <= sample_cnt + 1'b1;

        case (state)
            S_DELAY: begin
                cs_n <= 1'b1;
                if (delay_cnt != 0) delay_cnt <= delay_cnt - 1'b1;
                else state <= S_DISPATCH;
            end

            S_DISPATCH: begin       // load the next transaction
                case (op)
                    3'd0: begin is_write<=1; addr<=8'h1F; wval<=8'h52; nbytes<=1; post_delay<=RESET_MS*MS; end
                    3'd1: begin is_write<=0; addr<=8'h00; wval<=8'h00; nbytes<=3; post_delay<=0; end
                    3'd2: begin is_write<=1; addr<=8'h2C; wval<=FILTER_CTL_VAL; nbytes<=1; post_delay<=0; end
                    3'd3: begin is_write<=1; addr<=8'h2D; wval<=8'h02; nbytes<=1; post_delay<=SETTLE_MS*MS; end
                    default: begin is_write<=0; addr<=8'h0E; wval<=8'h00; nbytes<=6; post_delay<=0; end
                endcase
                idx   <= 4'd0;
                state <= S_CS;
            end

            S_CS: begin             // CS low, then clock bytes
                cs_n  <= 1'b0;
                state <= S_BYTE;
            end

            S_BYTE: if (!spi_busy && !spi_start) begin
                spi_start <= 1'b1;
                if (idx == 0)      spi_tx <= is_write ? 8'h0A : 8'h0B;
                else if (idx == 1) spi_tx <= addr;
                else               spi_tx <= is_write ? wval : 8'h00;
                state <= S_WAITB;
            end

            S_WAITB: if (spi_done) begin
                if (idx >= 2 && !is_write) rxbuf <= {rxbuf[39:0], spi_rx};
                if (idx == nbytes + 1) state <= S_END;
                else begin idx <= idx + 1'b1; state <= S_BYTE; end
            end

            S_END: begin            // CS high, decide what comes next
                cs_n <= 1'b1;
                case (op)
                    3'd0: begin op <= 3'd1; delay_cnt <= post_delay; state <= S_DELAY; end
                    3'd1: state <= S_CHECK;
                    3'd2: begin op <= 3'd3; state <= S_DISPATCH; end
                    3'd3: begin op <= 3'd4; delay_cnt <= post_delay; state <= S_DELAY;
                                sample_cnt <= 32'd0; end
                    default: begin
                        x <= {rxbuf[35:32], rxbuf[47:40]};   // XH[3:0], XL
                        y <= {rxbuf[19:16], rxbuf[31:24]};   // YH[3:0], YL
                        z <= {rxbuf[3:0],   rxbuf[15:8]};    // ZH[3:0], ZL
                        sample_valid <= 1'b1;
                        ready <= 1'b1;
                        state <= S_IDLE;
                    end
                endcase
            end

            S_CHECK: begin          // rxbuf[23:0] = {DEVID_AD, DEVID_MST, PARTID}
                devid_ad  <= rxbuf[23:16];
                devid_mst <= rxbuf[15:8];
                partid    <= rxbuf[7:0];
                if (rxbuf[23:0] == 24'hAD1DF2) begin
                    id_ok <= 1'b1; error <= 1'b0; op <= 3'd2; state <= S_DISPATCH;
                end else begin      // wrong/absent sensor: flag error and retry
                    id_ok <= 1'b0; error <= 1'b1; ready <= 1'b0;
                    op <= 3'd0; delay_cnt <= RETRY_MS * MS; state <= S_DELAY;
                end
            end

            S_IDLE: begin           // wait for next sample instant
                cs_n <= 1'b1;
                if (sample_cnt >= SAMPLE_DIV && !spi_busy) begin
                    sample_cnt <= 32'd0;
                    state <= S_DISPATCH;
                end
            end

            default: state <= S_DELAY;
        endcase
    end
endmodule
