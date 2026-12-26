`timescale 1ns / 1ps

module engine (
    input wire clk,
    input wire rst_n,
    input wire ena,
    output reg [7:0] uo_out,
    output wire [3:0] uio_out,
    output wire [3:0] uio_oe,
    input wire [7:0] ui_in,
    input wire cmd_valid,
    input wire cmd_is_addr,
    input wire [15:0] cmd_data,
    output reg [15:0] cmd_rdata,
    output reg [7:0] cmd_rarg
);

    reg [5:0] pc;
    reg [7:0] x_reg, p_reg, m_reg;
    reg [11:0] wait_cnt;
    reg stalled;
    reg [2:0] stall_reason;
    reg [1:0] wait_mode;
    reg [2:0] wait_pin;
    reg [2:0] glitch_pin;
    reg [3:0] glitch_cnt;
    reg [7:0] rx_data;
    reg rx_valid;
    reg [7:0] tx_data;
    reg tx_valid;
    
    // Instruction memory - use reg array
    reg [15:0] imem [0:63];
    wire [15:0] ir = imem[pc];
    
    // Loader with blocking assignment for immediate visibility
    reg [5:0] load_addr;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            load_addr = 0;
        end else if (ena && cmd_valid) begin
            if (cmd_is_addr) begin
                load_addr = cmd_data[5:0];
            end else begin
                imem[load_addr] = cmd_data[15:0];
            end
        end
    end

    reg [7:0] ui_prev;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) ui_prev <= 8'h0;
        else if (ena) ui_prev <= ui_in;
    end
    wire [7:0] ui_rise = ui_in & ~ui_prev;
    wire [7:0] ui_fall = ~ui_in & ui_prev;

    wire [15:0] crc_result;
    reg crc_init_sig, crc_update_sig;
    crc_unit u_crc (
        .clk(clk), .rst_n(rst_n), .data_in(x_reg),
        .update_en(crc_update_sig), .init_en(crc_init_sig),
        .crc_out(crc_result)
    );

    assign uio_out = x_reg[3:0];
    assign uio_oe = 4'hF;

    always @(*) begin
        cmd_rdata = {8'h00, tx_data};
        cmd_rarg = {3'h0, pc};
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 0; x_reg <= 0; p_reg <= 0; m_reg <= 0;
            uo_out <= 0; stalled <= 0; wait_cnt <= 0;
            stall_reason <= 0; wait_mode <= 0; wait_pin <= 0;
            glitch_pin <= 0; glitch_cnt <= 0;
            rx_data <= 0; rx_valid <= 0; tx_data <= 0; tx_valid <= 0;
            crc_init_sig <= 0; crc_update_sig <= 0;
        end else if (ena) begin
            crc_init_sig <= 0;
            crc_update_sig <= 0;

            if (cmd_valid && !cmd_is_addr && load_addr == 6'd63) begin
                rx_data <= cmd_data[15:8];
                rx_valid <= 1;
            end

            if (cmd_valid && cmd_is_addr && cmd_data[5:0] == 6'd63) begin
                tx_valid <= 0;
            end

            if (!cmd_valid && !stalled) begin
                pc <= pc + 1;
                case (ir[15:12])
                    4'h0: begin
                        if (ir[10:7] >= 4'd8 && ir[10:7] < 4'd16)
                            uo_out[ir[10:7] - 4'd8] <= ir[0];
                    end
                    4'h1: begin
                        if (ir[10:7] >= 4'd8 && ir[10:7] < 4'd16)
                            uo_out[ir[10:7] - 4'd8] <= x_reg[0];
                        x_reg <= {1'b0, x_reg[7:1]};
                    end
                    4'h2: begin
                        if (ir[10:7] >= 4'd16 && ir[10:7] < 4'd20)
                            x_reg <= {ui_in[ir[10:7] - 4'd16], x_reg[7:1]};
                        else
                            x_reg <= {1'b0, x_reg[7:1]};
                    end
                    4'h3: begin
                        wait_pin <= ir[10:7] - 4'd16;
                        wait_mode <= ir[1:0];
                        stalled <= 1;
                        stall_reason <= 3'd1;
                    end
                    4'h4: begin
                        wait_cnt <= ir[11:0];
                        stalled <= 1;
                        stall_reason <= 3'd0;
                    end
                    4'h5: pc <= ir[5:0];
                    4'h6: begin
                        x_reg <= x_reg - 1;
                        if (x_reg != 8'd1) pc <= ir[5:0];
                    end
                    4'h7: begin
                        if (ir[10:7] >= 4'd16 && ir[10:7] < 4'd20) begin
                            if (ui_in[ir[10:7] - 4'd16] == ir[6]) pc <= ir[5:0];
                        end
                    end
                    4'h8: x_reg <= ir[7:0];
                    4'h9: begin
                        if (ir[8]) m_reg <= ir[7:0];
                        else p_reg <= ir[7:0];
                    end
                    4'hA: begin
                        if (rx_valid) begin
                            x_reg <= rx_data;
                            rx_valid <= 0;
                        end else begin
                            stalled <= 1;
                            stall_reason <= 3'd2;
                            pc <= pc;
                        end
                    end
                    4'hB: begin
                        tx_data <= x_reg;
                        tx_valid <= 1;
                    end
                    4'hC: begin
                        if ((ui_in & m_reg[3:0]) == (p_reg[3:0] & m_reg[3:0])) begin
                        end else begin
                            stalled <= 1;
                            stall_reason <= 3'd3;
                            pc <= pc;
                        end
                    end
                    4'hD: begin
                        if (ir[3:0] == 4'h0) begin
                            crc_init_sig <= 1;
                        end else if (ir[3:0] == 4'h1) begin
                            crc_update_sig <= 1;
                        end else begin
                            if (ir[10:7] >= 4'd8 && ir[10:7] < 4'd16) begin
                                glitch_pin <= ir[10:7] - 4'd8;
                                glitch_cnt <= ir[3:0] + 4'd1;
                                uo_out[ir[10:7] - 4'd8] <= 1;
                                stalled <= 1;
                                stall_reason <= 3'd5;
                            end
                        end
                    end
                    4'hE: begin
                        stalled <= 1;
                        stall_reason <= 3'd4;
                        pc <= pc;
                    end
                    4'hF: begin end
                    default: begin end
                endcase
            end else if (!cmd_valid && stalled) begin
                case (stall_reason)
                    3'd0: begin
                        if (wait_cnt > 0) wait_cnt <= wait_cnt - 1;
                        else stalled <= 0;
                    end
                    3'd1: begin
                        case (wait_mode)
                            2'b00: if (!ui_in[wait_pin]) stalled <= 0;
                            2'b01: if (ui_in[wait_pin]) stalled <= 0;
                            2'b10: if (ui_rise[wait_pin]) stalled <= 0;
                            2'b11: if (ui_fall[wait_pin]) stalled <= 0;
                        endcase
                    end
                    3'd2: begin
                        if (rx_valid) begin
                            x_reg <= rx_data;
                            rx_valid <= 0;
                            stalled <= 0;
                        end
                    end
                    3'd3: begin
                        if ((ui_in & m_reg[3:0]) == (p_reg[3:0] & m_reg[3:0]))
                            stalled <= 0;
                    end
                    3'd4: begin end
                    3'd5: begin
                        if (glitch_cnt > 1) begin
                            glitch_cnt <= glitch_cnt - 1;
                            uo_out[glitch_pin] <= 1;
                        end else begin
                            uo_out[glitch_pin] <= 0;
                            stalled <= 0;
                        end
                    end
                    default: stalled <= 0;
                endcase
            end
        end
    end

endmodule
