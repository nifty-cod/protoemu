`timescale 1ns / 1ps

module tb_engine;
    reg clk = 0;
    reg rst_n = 0;
    reg ena = 0;
    
    wire [7:0] uo_out;
    wire [3:0] uio_out, uio_oe;
    wire [7:0] ui_in;
    wire cmd_valid;
    wire cmd_is_addr;
    wire [15:0] cmd_data;
    wire [15:0] cmd_rdata;
    wire [7:0]  cmd_rarg;
    
    assign ui_in = 8'd0;
    assign cmd_valid = 0;
    assign cmd_is_addr = 0;
    assign cmd_data = 16'd0;

    engine dut (
        .clk(clk),
        .rst_n(rst_n),
        .ena(ena),
        .uo_out(uo_out),
        .uio_out(uio_out),
        .uio_oe(uio_oe),
        .ui_in(ui_in),
        .cmd_valid(cmd_valid),
        .cmd_is_addr(cmd_is_addr),
        .cmd_data(cmd_data),
        .cmd_rdata(cmd_rdata),
        .cmd_rarg(cmd_rarg)
    );

    initial begin
        #10 rst_n = 1;
        #10 ena = 1;
        #1000 $finish;
    end

    always #5 clk = ~clk;
endmodule
