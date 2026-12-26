module host (
  input  wire        clk, rst_n,
  input  wire        sck, sdi, cs_n,
  output wire        sdo,
  output reg         cmd_valid,
  output reg  [3:0]  cmd,
  output reg  [3:0]  cmd_arg,
  output reg  [15:0] cmd_data,
  input  wire [15:0] cmd_rdata,
  input  wire [7:0]  cmd_rarg
);
  reg [2:0] sck_s, cs_s, sdi_s;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin sck_s<=0; cs_s<=3'b111; sdi_s<=0; end
    else begin sck_s <= {sck_s[1:0], sck}; cs_s <= {cs_s[1:0], cs_n}; sdi_s <= {sdi_s[1:0], sdi}; end
  wire sck_rise = (sck_s[2:1] == 2'b01);
  wire cs_rise  = (cs_s[2:1]  == 2'b01);
  wire cs_fall  = (cs_s[2:1]  == 2'b10);
  wire cs_low   = ~cs_s[2];
  reg [23:0] sh_in, sh_out;
  reg [4:0]  bit_cnt;
  reg [1:0]  resp_d;
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin sh_in<=0; sh_out<=0; bit_cnt<=0; resp_d<=0; cmd_valid<=0; cmd<=0; cmd_arg<=0; cmd_data<=0; end
    else begin
      cmd_valid <= 0;
      resp_d <= {resp_d[0], (cs_rise && bit_cnt == 5'd24)};
      if (cs_fall) bit_cnt <= 0;
      if (cs_low && sck_rise) begin sh_in  <= {sh_in[22:0], sdi_s[2]}; sh_out <= {sh_out[22:0], 1'b0}; if (bit_cnt < 5'd24) bit_cnt <= bit_cnt + 5'd1; end
      if (cs_rise && bit_cnt == 5'd24) begin cmd_valid <= 1; cmd <= sh_in[23:20]; cmd_arg <= sh_in[19:16]; cmd_data <= sh_in[15:0]; end
      if (resp_d[1]) sh_out <= (cmd == 4'd7) ? {cmd_rarg, cmd_rdata} : {cmd, cmd_arg, cmd_rdata};
    end
  end
  assign sdo = cs_low ? sh_out[23] : 1'b0;
endmodule
