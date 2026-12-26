`timescale 1ns / 1ps

module crc_unit (
    input wire clk,
    input wire rst_n,
    input wire [7:0] data_in,
    input wire update_en,
    input wire init_en,
    output reg [15:0] crc_out
);

    // Synthesizable function for 8-bit parallel CRC-16/CCITT
    function [15:0] crc_next;
        input [15:0] current_crc;
        input [7:0] data;
        integer i;
        reg [15:0] temp_crc;
        begin
            temp_crc = current_crc;
            for (i = 7; i >= 0; i = i - 1) begin
                if (temp_crc[15] ^ data[i]) begin
                    temp_crc = (temp_crc << 1) ^ 16'h1021;
                end else begin
                    temp_crc = temp_crc << 1;
                end
            end
            crc_next = temp_crc;
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            crc_out <= 16'hFFFF;
        end else if (init_en) begin
            crc_out <= 16'hFFFF;
        end else if (update_en) begin
            crc_out <= crc_next(crc_out, data_in);
        end
    end

endmodule
