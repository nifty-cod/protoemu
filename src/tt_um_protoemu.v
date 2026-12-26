`timescale 1ns / 1ps

module tt_um_protoemu (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IO inputs
    output wire [7:0] uio_out,  // IO outputs
    output wire [7:0] uio_oe,   // IO output enables
    input  wire       ena,      // Enable signal
    input  wire       clk,      // Clock
    input  wire       rst_n     // Reset (active low)
);

    // Internal signals
    wire        cmd_valid;
    wire [3:0]  cmd;
    wire [3:0]  cmd_arg;
    wire [15:0] cmd_data;
    wire [15:0] cmd_rdata;
    wire [7:0]  cmd_rarg;
    
    // SPI signals from ui_in
    wire sck   = ui_in[0];
    wire sdi   = ui_in[1];
    wire cs_n  = ui_in[2];
    wire sdo;
    
    // Input synchronizers (2FF) for uio_in
    reg [7:0] uio_in_s1, uio_in_s2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            uio_in_s1 <= 8'h0;
            uio_in_s2 <= 8'h0;
        end else if (ena) begin
            uio_in_s1 <= uio_in;
            uio_in_s2 <= uio_in_s1;
        end
    end
    
    // Host interface (SPI decoder)
    host u_host (
        .clk(clk),
        .rst_n(rst_n),
        .sck(sck),
        .sdi(sdi),
        .cs_n(cs_n),
        .sdo(sdo),
        .cmd_valid(cmd_valid),
        .cmd(cmd),
        .cmd_arg(cmd_arg),
        .cmd_data(cmd_data),
        .cmd_rdata(cmd_rdata),
        .cmd_rarg(cmd_rarg)
    );
    
    // Engine core
    engine u_engine (
        .clk(clk),
        .rst_n(rst_n),
        .ena(ena),
        .cmd_valid(cmd_valid),
        .cmd_is_addr(cmd[3]),
        .cmd_data(cmd_data),
        .uo_out(uo_out),
        .uio_out(uio_out[7:4]),
        .uio_oe(uio_oe[7:4]),
        .ui_in(uio_in_s2),
        .cmd_rdata(cmd_rdata),
        .cmd_rarg(cmd_rarg)
    );
    
    // Lower 4 bits of uio are unused
    assign uio_out[3:0] = 4'h0;
    assign uio_oe[3:0]  = 4'h0;

endmodule
