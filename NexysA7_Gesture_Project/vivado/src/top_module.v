module top_module (
    input  wire CLK100MHZ,
    input  wire ACL_MISO,
    output wire ACL_MOSI,
    output wire ACL_SCLK,
    output wire ACL_CSN,
    output wire UART_TX,
    output wire [15:0] LED,
    output wire [6:0]  SEG,
    output wire [7:0]  AN,
    output wire DP
);
    wire signed [11:0] accel_x, accel_y, accel_z;
    wire sample_valid, sensor_ready, id_ok, sensor_error, spi_busy, uart_busy;
    wire [7:0] devid_ad, devid_mst, partid;
    wire [2:0] gesture_raw;
    wire       gesture_valid;

    // 1) ADXL362 over SPI: init + 50 Hz XYZ samples
    adxl362_controller #(.CLK_HZ(100_000_000), .SAMPLE_HZ(50), .SPI_DIV(50)) sensor (
        .clk(CLK100MHZ), .miso(ACL_MISO),
        .mosi(ACL_MOSI), .sclk(ACL_SCLK), .cs_n(ACL_CSN),
        .x(accel_x), .y(accel_y), .z(accel_z),
        .sample_valid(sample_valid), .ready(sensor_ready),
        .id_ok(id_ok), .error(sensor_error),
        .devid_ad(devid_ad), .devid_mst(devid_mst), .partid(partid),
        .busy(spi_busy)
    );

    // 2) UART telemetry for dataset collection: "+0123,-0456,+1000\r\n" per sample
    uart_sensor_stream #(.CLK_HZ(100_000_000), .BAUD(115200)) stream (
        .clk(CLK100MHZ), .sample_valid(sample_valid),
        .x(accel_x), .y(accel_y), .z(accel_z),
        .tx(UART_TX), .busy(uart_busy)
    );

    // 3) On-FPGA inference: window features -> generated decision tree
    gesture_classifier #(.LOG2N(5)) classifier (
        .clk(CLK100MHZ), .sample_valid(sample_valid),
        .x(accel_x), .y(accel_y), .z(accel_z),
        .gesture(gesture_raw), .gesture_valid(gesture_valid)
    );

    // show E if the sensor ID check failed
    wire [2:0] gesture_code = sensor_error ? 3'd7 : gesture_raw;

    // heartbeat LEDs (toggle per sample / per prediction so they are visible)
    reg hb_sample = 1'b0, hb_pred = 1'b0;
    always @(posedge CLK100MHZ) begin
        if (sample_valid)  hb_sample <= ~hb_sample;
        if (gesture_valid) hb_pred   <= ~hb_pred;
    end

    // LED0 ID ok | LED1 sensor streaming | LED2 sample heartbeat | LED3 prediction heartbeat
    // LED9..LED15 = one-hot gesture (9=IDLE 10=LEFT 11=RIGHT 12=UP 13=DOWN 14=SHAKE 15=CIRCLE)
    assign LED[0]    = id_ok;
    assign LED[1]    = sensor_ready;
    assign LED[2]    = hb_sample;
    assign LED[3]    = hb_pred;
    assign LED[8:4]  = 5'b0;
    assign LED[15:9] = (gesture_code < 3'd7) ? (7'b0000001 << gesture_code) : 7'b0;

    gesture_display display (
        .clk(CLK100MHZ), .gesture(gesture_code),
        .seg(SEG), .an(AN), .dp(DP)
    );
endmodule
