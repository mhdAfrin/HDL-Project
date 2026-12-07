// Sends one text line per sample:  "+0123,-0456,+1000\r\n"   (19 bytes, 115200 8N1)
// = signed decimal x,y,z, fixed width -> parsed directly by python/collect_data.py.
// 19 bytes * 87 us = 1.65 ms  <<  20 ms sample period (50 Hz), so no samples are lost.
// Decimal conversion is done serially (repeated subtraction): no dividers, easy timing.
module uart_sensor_stream #(
    parameter integer CLK_HZ = 100_000_000,
    parameter integer BAUD   = 115200
)(
    input  wire clk,
    input  wire sample_valid,
    input  wire signed [11:0] x, y, z,
    output wire tx,
    output wire busy
);
    reg        start = 1'b0;
    reg  [7:0] data  = 8'h00;
    wire       tx_busy, tx_done;
    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) uart (
        .clk(clk), .start(start), .data(data), .tx(tx), .busy(tx_busy), .done(tx_done)
    );

    localparam [3:0] S_IDLE=0, S_LOAD=1, S_DIGIT=2, S_NEXTAX=3, S_CHAR=4, S_WAITC=5;
    reg [3:0]  state = S_IDLE;
    reg signed [11:0] lx = 0, ly = 0, lz = 0;
    reg [1:0]  axis = 0;          // 0=x 1=y 2=z
    reg [1:0]  dpos = 0;          // 0=thousands 1=hundreds 2=tens 3=units
    reg [11:0] val  = 0;          // |value| (max 2048)
    reg [3:0]  dig  = 0;
    reg [2:0]  neg  = 3'b000;     // sign per axis
    reg [3:0]  digs [0:15];       // {axis,dpos} -> digit
    reg [4:0]  idx  = 0;          // character index 0..18
    integer i;
    initial for (i = 0; i < 16; i = i + 1) digs[i] = 4'd0;

    assign busy = (state != S_IDLE) | tx_busy;

    wire signed [11:0] cur = (axis == 2'd0) ? lx : (axis == 2'd1) ? ly : lz;
    wire [11:0] thr = (dpos == 2'd0) ? 12'd1000 : (dpos == 2'd1) ? 12'd100 : 12'd10;

    function [7:0] ch;           // character at position p of the line
        input [4:0] p;
        input [2:0] ng;
        begin
            case (p)
                5'd0:  ch = ng[0] ? "-" : "+";
                5'd1:  ch = 8'h30 + digs[0];
                5'd2:  ch = 8'h30 + digs[1];
                5'd3:  ch = 8'h30 + digs[2];
                5'd4:  ch = 8'h30 + digs[3];
                5'd5:  ch = ",";
                5'd6:  ch = ng[1] ? "-" : "+";
                5'd7:  ch = 8'h30 + digs[4];
                5'd8:  ch = 8'h30 + digs[5];
                5'd9:  ch = 8'h30 + digs[6];
                5'd10: ch = 8'h30 + digs[7];
                5'd11: ch = ",";
                5'd12: ch = ng[2] ? "-" : "+";
                5'd13: ch = 8'h30 + digs[8];
                5'd14: ch = 8'h30 + digs[9];
                5'd15: ch = 8'h30 + digs[10];
                5'd16: ch = 8'h30 + digs[11];
                5'd17: ch = 8'h0D;
                default: ch = 8'h0A;
            endcase
        end
    endfunction

    always @(posedge clk) begin
        start <= 1'b0;
        case (state)
            S_IDLE: if (sample_valid) begin
                lx <= x; ly <= y; lz <= z; axis <= 0; state <= S_LOAD;
            end
            S_LOAD: begin
                neg[axis] <= cur[11];
                val  <= cur[11] ? (~cur + 1'b1) : cur;   // |cur| (-2048 -> 2048 fits)
                dpos <= 0; dig <= 0; state <= S_DIGIT;
            end
            S_DIGIT: begin
                if (dpos != 2'd3 && val >= thr) begin
                    val <= val - thr; dig <= dig + 1'b1;
                end else begin
                    digs[{axis, dpos}] <= (dpos == 2'd3) ? val[3:0] : dig;
                    dig <= 0;
                    if (dpos == 2'd3) state <= (axis == 2'd2) ? S_CHAR : S_NEXTAX;
                    else dpos <= dpos + 1'b1;
                end
                if (dpos == 2'd3 && axis == 2'd2) idx <= 0;
            end
            S_NEXTAX: begin axis <= axis + 1'b1; state <= S_LOAD; end
            S_CHAR: if (!tx_busy && !start) begin
                data <= ch(idx, neg); start <= 1'b1; state <= S_WAITC;
            end
            S_WAITC: if (tx_done) begin
                if (idx == 5'd18) state <= S_IDLE;
                else begin idx <= idx + 1'b1; state <= S_CHAR; end
            end
            default: state <= S_IDLE;
        endcase
    end
endmodule
