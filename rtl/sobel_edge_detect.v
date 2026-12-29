`timescale 1ns/1ns
module sobel_edge_detect #(
    parameter integer IMG_WIDTH = 640,
    parameter [7:0] EDGE_THRESHOLD = 8'd48
)(
    input  wire        pixel_clk,
    input  wire        rst_n,
    input  wire        in_vsync,
    input  wire        in_href,
    input  wire        in_valid,
    input  wire [15:0] in_rgb565,
    output reg         out_vsync,
    output reg         out_href,
    output reg         out_valid,
    output reg  [15:0] out_rgb565
);

// Two line buffers plus the current input form a 3x3 neighborhood.
reg [7:0] line1 [0:IMG_WIDTH-1];
reg [7:0] line2 [0:IMG_WIDTH-1];
reg [9:0] x_count;
reg [7:0] p00, p01, p02;
reg [7:0] p10, p11, p12;
reg [7:0] p20, p21, p22;
reg [3:0] valid_pipe;
reg [3:0] href_pipe;
reg [3:0] vsync_pipe;
reg [9:0] gx_abs, gy_abs;
reg [10:0] edge_strength;
reg edge_bit;
integer i;

wire [9:0] gx_pos = {2'b0,p02} + {1'b0,p12,1'b0} + {2'b0,p22};
wire [9:0] gx_neg = {2'b0,p00} + {1'b0,p10,1'b0} + {2'b0,p20};
wire [9:0] gy_pos = {2'b0,p20} + {1'b0,p21,1'b0} + {2'b0,p22};
wire [9:0] gy_neg = {2'b0,p00} + {1'b0,p01,1'b0} + {2'b0,p02};

wire [7:0] red8   = {in_rgb565[15:11], in_rgb565[15:13]};
wire [7:0] green8 = {in_rgb565[10:5],  in_rgb565[10:9]};
wire [7:0] blue8  = {in_rgb565[4:0],   in_rgb565[4:2]};
// Integer luma approximation: Y = 0.299R + 0.587G + 0.114B.
wire [15:0] luma_sum = red8 * 8'd77 + green8 * 8'd150 + blue8 * 8'd29;
wire [7:0] luma = luma_sum[15:8];

always @(posedge pixel_clk or negedge rst_n) begin
    if (!rst_n) begin
        x_count <= 10'd0;
        p00 <= 0; p01 <= 0; p02 <= 0;
        p10 <= 0; p11 <= 0; p12 <= 0;
        p20 <= 0; p21 <= 0; p22 <= 0;
        valid_pipe <= 0;
        href_pipe <= 0;
        vsync_pipe <= 0;
        gx_abs <= 0; gy_abs <= 0; edge_strength <= 0; edge_bit <= 0;
        out_vsync <= 0; out_href <= 0; out_valid <= 0; out_rgb565 <= 0;
        for (i = 0; i < IMG_WIDTH; i = i + 1) begin
            line1[i] <= 0;
            line2[i] <= 0;
        end
    end else begin
        valid_pipe <= {valid_pipe[2:0], in_valid};
        href_pipe <= {href_pipe[2:0], in_href};
        vsync_pipe <= {vsync_pipe[2:0], in_vsync};
        out_valid <= valid_pipe[3];
        out_href <= href_pipe[3];
        out_vsync <= vsync_pipe[3];

        if (!in_href) begin
            x_count <= 0;
            p00 <= 0; p01 <= 0; p02 <= 0;
            p10 <= 0; p11 <= 0; p12 <= 0;
            p20 <= 0; p21 <= 0; p22 <= 0;
        end else if (in_valid) begin
            if (x_count < IMG_WIDTH) begin
                // Shift the 3x3 window; line buffers are synchronous-read
                // registers, so the window is built at one pixel per clock.
                p00 <= p01; p01 <= p02; p02 <= line2[x_count];
                p10 <= p11; p11 <= p12; p12 <= line1[x_count];
                p20 <= p21; p21 <= p22; p22 <= luma;
                line2[x_count] <= line1[x_count];
                line1[x_count] <= luma;
                x_count <= x_count + 1'b1;
            end

            // Sobel Gx and Gy on the current 3x3 window. Absolute-value sum
            // approximates gradient magnitude without a square root.
            gx_abs <= (gx_pos >= gx_neg) ? (gx_pos - gx_neg) : (gx_neg - gx_pos);
            gy_abs <= (gy_pos >= gy_neg) ? (gy_pos - gy_neg) : (gy_neg - gy_pos);
            edge_strength <= gx_abs + gy_abs;
            edge_bit <= (edge_strength >= EDGE_THRESHOLD);
        end else begin
            edge_bit <= 1'b0;
        end

        if (valid_pipe[1])
            out_rgb565 <= edge_bit ? 16'hFFFF : 16'h0000;
        else
            out_rgb565 <= 16'h0000;
    end
end

endmodule
