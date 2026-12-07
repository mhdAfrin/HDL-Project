// Seven-segment output on the rightmost digit (AN0). Cathodes AND anodes are active-LOW.
// seg = {g,f,e,d,c,b,a}  ->  SEG[0]=CA(a) ... SEG[6]=CG(g)
//   a
//  f b
//   g
//  e c
//   d
module gesture_display(
    input  wire clk,
    input  wire [2:0] gesture,
    output reg  [6:0] seg,
    output wire [7:0] an,
    output wire dp
);
    assign dp = 1'b1;               // decimal point off
    assign an = 8'b1111_1110;       // only digit 0 enabled
    always @* begin
        case (gesture)
            3'd0: seg = 7'b1001111; // I  (segments e,f)
            3'd1: seg = 7'b1000111; // L  (d,e,f)
            3'd2: seg = 7'b0101111; // r  (e,g)
            3'd3: seg = 7'b1000001; // U  (b,c,d,e,f)
            3'd4: seg = 7'b0100001; // d  (b,c,d,e,g)
            3'd5: seg = 7'b0010010; // S  (a,f,g,c,d)
            3'd6: seg = 7'b1000110; // C  (a,d,e,f)
            default: seg = 7'b0000110; // E (a,d,e,f,g)  = sensor/communication error
        endcase
    end
endmodule
