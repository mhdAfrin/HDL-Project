module uart_tx #(
    parameter integer CLK_HZ=100_000_000,
    parameter integer BAUD=115200
)(
    input wire clk,
    input wire start,
    input wire [7:0] data,
    output reg tx=1'b1,
    output reg busy=1'b0,
    output reg done=1'b0
);
    localparam integer DIV=CLK_HZ/BAUD;
    reg [15:0] count=0;
    reg [3:0] bit_index=0;
    reg [9:0] frame=10'h3FF;
    always @(posedge clk) begin
        done<=0;
        if (!busy) begin
            tx<=1;
            if (start) begin
                frame<={1'b1,data,1'b0};
                busy<=1;
                count<=0;
                bit_index<=0;
                tx<=0;
            end
        end else if (count==DIV-1) begin
            count<=0;
            if (bit_index==9) begin
                busy<=0; done<=1; tx<=1;
            end else begin
                bit_index<=bit_index+1'b1;
                tx<=frame[bit_index+1'b1];
            end
        end else count<=count+1'b1;
    end
endmodule
