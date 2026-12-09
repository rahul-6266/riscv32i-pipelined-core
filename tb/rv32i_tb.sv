`timescale 1ns/1ps

module rv32i_tb;
    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    wire [31:0] imem_addr;
    reg  [31:0] imem_rdata;
    wire        dmem_we, dmem_re;
    wire [31:0] dmem_addr, dmem_wdata;
    reg  [31:0] dmem_rdata;

    wire        wb_valid;
    wire [31:0] wb_pc;
    wire [4:0]  wb_rd;
    wire        wb_reg_write;
    wire [31:0] wb_wdata;

    always #5 clk = ~clk;

    initial begin
        #200000;
        $display("FAIL [TIMEOUT]: rv32i_tb exceeded 200us");
        $fatal(1);
    end

    rv32i_core dut (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_we(dmem_we), .dmem_re(dmem_re), .dmem_addr(dmem_addr),
        .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .wb_valid(wb_valid), .wb_pc(wb_pc), .wb_rd(wb_rd),
        .wb_reg_write(wb_reg_write), .wb_wdata(wb_wdata)
    );

    reg [31:0] imem [0:255];
    reg [31:0] dmem [0:255];
    always @(*) imem_rdata = imem[imem_addr[9:2]];
    always @(*) dmem_rdata = dmem[dmem_addr[9:2]];
    always @(posedge clk) begin
        if (rst_n && dmem_we) dmem[dmem_addr[9:2]] <= dmem_wdata;
    end

    reg [31:0] iss_regs [0:31];
    reg [31:0] iss_dmem [0:255];
    reg [31:0] iss_pc;
    integer    retired_count = 0;

    task iss_step_and_check;
        input [31:0] rtl_pc;
        input [4:0]  rtl_rd;
        input        rtl_we;
        input [31:0] rtl_wdata;

        reg [31:0] instr;
        reg [6:0]  op;
        reg [2:0]  f3;
        reg [6:0]  f7;
        reg [4:0]  rs1, rs2, rd;
        reg [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;
        reg [31:0] v1, v2, exp_wdata, next_pc;
        reg        exp_we;
        begin
            if (rtl_pc !== iss_pc) begin
                $display("FAIL [PC MISMATCH] RTL PC=0x%08h, ISS PC=0x%08h", rtl_pc, iss_pc);
                $fatal(1);
            end

            instr = imem[iss_pc[9:2]];
            op    = instr[6:0];
            f3    = instr[14:12];
            f7    = instr[31:25];
            rs1   = instr[19:15];
            rs2   = instr[24:20];
            rd    = instr[11:7];
            imm_i = {{20{instr[31]}}, instr[31:20]};
            imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
            imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            imm_u = {instr[31:12], 12'b0};
            imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

            v1 = (rs1 == 5'd0) ? 32'd0 : iss_regs[rs1];
            v2 = (rs2 == 5'd0) ? 32'd0 : iss_regs[rs2];
            exp_we    = 1'b0;
            exp_wdata = 32'd0;
            next_pc   = iss_pc + 32'd4;

            case (op)
                7'b0110011: begin
                    exp_we = 1'b1;
                    case (f3)
                        3'b000: exp_wdata = f7[5] ? (v1 - v2) : (v1 + v2);
                        3'b001: exp_wdata = v1 << v2[4:0];
                        3'b010: exp_wdata = ($signed(v1) < $signed(v2)) ? 32'd1 : 32'd0;
                        3'b011: exp_wdata = (v1 < v2) ? 32'd1 : 32'd0;
                        3'b100: exp_wdata = v1 ^ v2;
                        3'b101: exp_wdata = f7[5] ? ($signed(v1) >>> v2[4:0]) : (v1 >> v2[4:0]);
                        3'b110: exp_wdata = v1 | v2;
                        3'b111: exp_wdata = v1 & v2;
                    endcase
                end
                7'b0010011: begin
                    exp_we = 1'b1;
                    case (f3)
                        3'b000: exp_wdata = v1 + imm_i;
                        3'b010: exp_wdata = ($signed(v1) < $signed(imm_i)) ? 32'd1 : 32'd0;
                        3'b011: exp_wdata = (v1 < imm_i) ? 32'd1 : 32'd0;
                        3'b100: exp_wdata = v1 ^ imm_i;
                        3'b110: exp_wdata = v1 | imm_i;
                        3'b111: exp_wdata = v1 & imm_i;
                        3'b001: exp_wdata = v1 << imm_i[4:0];
                        3'b101: exp_wdata = f7[5] ? ($signed(v1) >>> imm_i[4:0]) : (v1 >> imm_i[4:0]);
                    endcase
                end
                7'b0000011: begin
                    exp_we    = 1'b1;
                    exp_wdata = iss_dmem[(v1 + imm_i) >> 2];
                end
                7'b0100011: begin
                    iss_dmem[(v1 + imm_s) >> 2] = v2;
                end
                7'b1100011: begin
                    case (f3)
                        3'b000: if (v1 == v2) next_pc = iss_pc + imm_b;
                        3'b001: if (v1 != v2) next_pc = iss_pc + imm_b;
                        3'b100: if ($signed(v1) < $signed(v2)) next_pc = iss_pc + imm_b;
                        3'b101: if ($signed(v1) >= $signed(v2)) next_pc = iss_pc + imm_b;
                        3'b110: if (v1 < v2) next_pc = iss_pc + imm_b;
                        3'b111: if (v1 >= v2) next_pc = iss_pc + imm_b;
                    endcase
                end
                7'b1101111: begin
                    exp_we    = 1'b1;
                    exp_wdata = iss_pc + 32'd4;
                    next_pc   = iss_pc + imm_j;
                end
                7'b1100111: begin
                    exp_we    = 1'b1;
                    exp_wdata = iss_pc + 32'd4;
                    next_pc   = (v1 + imm_i) & 32'hFFFF_FFFE;
                end
                7'b0110111: begin
                    exp_we    = 1'b1;
                    exp_wdata = imm_u;
                end
                7'b0010111: begin
                    exp_we    = 1'b1;
                    exp_wdata = iss_pc + imm_u;
                end
                default: ;
            endcase

            if (rtl_we !== exp_we) begin
                $display("FAIL [WE MISMATCH] PC=0x%08h rtl_we=%b exp_we=%b", rtl_pc, rtl_we, exp_we);
                $fatal(1);
            end
            if (exp_we && (rtl_rd !== rd)) begin
                $display("FAIL [RD MISMATCH] PC=0x%08h rtl_rd=%0d exp_rd=%0d", rtl_pc, rtl_rd, rd);
                $fatal(1);
            end
            if (exp_we && (rd != 5'd0) && (rtl_wdata !== exp_wdata)) begin
                $display("FAIL [DATA MISMATCH] PC=0x%08h x%0d rtl=0x%08h exp=0x%08h",
                         rtl_pc, rd, rtl_wdata, exp_wdata);
                $fatal(1);
            end

            if (exp_we && (rd != 5'd0)) iss_regs[rd] = exp_wdata;
            iss_pc        = next_pc;
            retired_count = retired_count + 1;
        end
    endtask

    function [31:0] enc_i(input [11:0] imm, input [4:0] rs1, input [2:0] f3, input [4:0] rd, input [6:0] op);
        enc_i = {imm, rs1, f3, rd, op};
    endfunction
    function [31:0] enc_r(input [6:0] f7, input [4:0] rs2, input [4:0] rs1, input [2:0] f3, input [4:0] rd);
        enc_r = {f7, rs2, rs1, f3, rd, 7'b0110011};
    endfunction
    function [31:0] enc_s(input [11:0] imm, input [4:0] rs2, input [4:0] rs1);
        enc_s = {imm[11:5], rs2, rs1, 3'b010, imm[4:0], 7'b0100011};
    endfunction
    function [31:0] enc_b(input [12:0] imm, input [4:0] rs2, input [4:0] rs1, input [2:0] f3);
        enc_b = {imm[12], imm[10:5], rs2, rs1, f3, imm[4:1], imm[11], 7'b1100011};
    endfunction

    integer idx;
    integer seed = 32'hCAFE_1234;
    reg [4:0] r_rd, r_rs1, r_rs2;

    always @(posedge clk) begin
        if (rst_n && wb_valid) begin
            iss_step_and_check(wb_pc, wb_rd, wb_reg_write, wb_wdata);
        end
    end

    initial begin
        $dumpfile("rv32i_tb.vcd");
        $dumpvars(0, rv32i_tb);

        for (idx = 0; idx < 256; idx = idx + 1) begin
            imem[idx]     = 32'h0000_0013;
            dmem[idx]     = 32'h0000_0000;
            iss_dmem[idx] = 32'h0000_0000;
        end
        for (idx = 0; idx < 32; idx = idx + 1) iss_regs[idx] = 32'd0;
        iss_pc = 32'h0;

        imem[0] = enc_i(12'd10, 5'd0, 3'b000, 5'd1, 7'b0010011);
        imem[1] = enc_i(12'd20, 5'd1, 3'b000, 5'd2, 7'b0010011);
        imem[2] = enc_r(7'b0000000, 5'd2, 5'd1, 3'b000, 5'd3);
        imem[3] = enc_s(12'd16, 5'd3, 5'd0);
        imem[4] = enc_i(12'd16, 5'd0, 3'b010, 5'd4, 7'b0000011);
        imem[5] = enc_i(12'd5, 5'd4, 3'b000, 5'd5, 7'b0010011);
        imem[6] = enc_b(13'd8, 5'd4, 5'd3, 3'b000);
        imem[7] = enc_i(12'd999, 5'd0, 3'b000, 5'd6, 7'b0010011);
        imem[8] = {20'h12345, 5'd7, 7'b0110111};
        imem[9] = {20'h00001, 5'd8, 7'b0010111};
        
imem[10] = {1'b0, 10'd4, 1'b0, 8'd0, 5'd9, 7'b1101111};
imem[11] = enc_i(12'd888, 5'd0, 3'b000, 5'd6, 7'b0010011);
imem[12] = enc_b(13'd8, 5'd2, 5'd1, 3'b001);
        imem[13] = enc_i(12'd777, 5'd0, 3'b000, 5'd6, 7'b0010011);


        for (idx = 14; idx < 54; idx = idx + 1) begin
            seed  = seed * 32'h41C6_4E6D + 32'h3039;
            r_rd  = (seed[4:0] == 5'd0) ? 5'd9 : seed[4:0];
            r_rs1 = seed[9:5];
            r_rs2 = seed[14:10];
            if (seed[15])
                imem[idx] = enc_r(seed[16] ? 7'b0100000 : 7'b0000000, r_rs2, r_rs1, 3'b000, r_rd);
            else
                imem[idx] = enc_i(seed[27:16], r_rs1, 3'b000, r_rd, 7'b0010011);
        end

        rst_n = 1'b0;
        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        while (retired_count < 51) @(posedge clk);

        $display("ALL RV32I PIPELINED TESTS PASSED (Retired & ISS-verified: %0d instructions)", retired_count);
        $finish;
    end
endmodule
