`timescale 1ns/1ps

module rv32i_control (
    input  wire [31:0] instr,
    output reg         reg_write,
    output reg         mem_read,
    output reg         mem_write,
    output reg         branch,
    output reg         jump,
    output reg         jalr,
    output reg         alu_src_a_pc,
    output reg         alu_src_b_imm,
    output reg         wb_from_mem,
    output reg         wb_from_pc4,
    output reg  [2:0]  imm_type,
    output reg  [3:0]  alu_op
);
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];
    wire _unused_ctrl = &{1'b0, instr[24:15], instr[11:7], funct7[6], funct7[4:0]};

    localparam [3:0] ALU_ADD  = 4'd0,
                     ALU_SUB  = 4'd1,
                     ALU_SLL  = 4'd2,
                     ALU_SLT  = 4'd3,
                     ALU_SLTU = 4'd4,
                     ALU_XOR  = 4'd5,
                     ALU_SRL  = 4'd6,
                     ALU_SRA  = 4'd7,
                     ALU_OR   = 4'd8,
                     ALU_AND  = 4'd9,
                     ALU_PASS = 4'd10;

    localparam [2:0] IMM_I = 3'd0,
                     IMM_S = 3'd1,
                     IMM_B = 3'd2,
                     IMM_U = 3'd3,
                     IMM_J = 3'd4;

    always @(*) begin
        reg_write     = 1'b0;
        mem_read      = 1'b0;
        mem_write     = 1'b0;
        branch        = 1'b0;
        jump          = 1'b0;
        jalr          = 1'b0;
        alu_src_a_pc  = 1'b0;
        alu_src_b_imm = 1'b0;
        wb_from_mem   = 1'b0;
        wb_from_pc4   = 1'b0;
        imm_type      = IMM_I;
        alu_op        = ALU_ADD;

        case (opcode)
            7'b0110011: begin
                reg_write = 1'b1;
                case (funct3)
                    3'b000: alu_op = (funct7[5]) ? ALU_SUB : ALU_ADD;
                    3'b001: alu_op = ALU_SLL;
                    3'b010: alu_op = ALU_SLT;
                    3'b011: alu_op = ALU_SLTU;
                    3'b100: alu_op = ALU_XOR;
                    3'b101: alu_op = (funct7[5]) ? ALU_SRA : ALU_SRL;
                    3'b110: alu_op = ALU_OR;
                    3'b111: alu_op = ALU_AND;
                endcase
            end

            7'b0010011: begin
                reg_write     = 1'b1;
                alu_src_b_imm = 1'b1;
                imm_type      = IMM_I;
                case (funct3)
                    3'b000: alu_op = ALU_ADD;
                    3'b010: alu_op = ALU_SLT;
                    3'b011: alu_op = ALU_SLTU;
                    3'b100: alu_op = ALU_XOR;
                    3'b110: alu_op = ALU_OR;
                    3'b111: alu_op = ALU_AND;
                    3'b001: alu_op = ALU_SLL;
                    3'b101: alu_op = (funct7[5]) ? ALU_SRA : ALU_SRL;
                endcase
            end

            7'b0000011: begin
                reg_write     = 1'b1;
                mem_read      = 1'b1;
                alu_src_b_imm = 1'b1;
                wb_from_mem   = 1'b1;
                imm_type      = IMM_I;
                alu_op        = ALU_ADD;
            end

            7'b0100011: begin
                mem_write     = 1'b1;
                alu_src_b_imm = 1'b1;
                imm_type      = IMM_S;
                alu_op        = ALU_ADD;
            end

            7'b1100011: begin
                branch   = 1'b1;
                imm_type = IMM_B;
            end

            7'b1101111: begin
                reg_write   = 1'b1;
                jump        = 1'b1;
                wb_from_pc4 = 1'b1;
                imm_type    = IMM_J;
            end

            7'b1100111: begin
                reg_write   = 1'b1;
                jump        = 1'b1;
                jalr        = 1'b1;
                wb_from_pc4 = 1'b1;
                imm_type    = IMM_I;
            end

            7'b0110111: begin
                reg_write     = 1'b1;
                alu_src_b_imm = 1'b1;
                imm_type      = IMM_U;
                alu_op        = ALU_PASS;
            end

            7'b0010111: begin
                reg_write     = 1'b1;
                alu_src_a_pc  = 1'b1;
                alu_src_b_imm = 1'b1;
                imm_type      = IMM_U;
                alu_op        = ALU_ADD;
            end

            default: ;
        endcase
    end
endmodule
