`timescale 1ns/1ps

module rv32i_core (
    input  wire        clk,
    input  wire        rst_n,
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    output wire        dmem_we,
    output wire        dmem_re,
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    input  wire [31:0] dmem_rdata,
    output reg         wb_valid,
    output reg  [31:0] wb_pc,
    output reg  [4:0]  wb_rd,
    output reg         wb_reg_write,
    output reg  [31:0] wb_wdata
);
    localparam [31:0] NOP_INSTR = 32'h0000_0013;

    reg  [31:0] pc;
    wire [31:0] pc_plus4 = pc + 32'd4;
    assign imem_addr = pc;

    reg  [31:0] id_pc;
    reg  [31:0] id_instr;
    reg         id_valid;

    wire [4:0] id_rs1 = id_instr[19:15];
    wire [4:0] id_rs2 = id_instr[24:20];
    wire [4:0] id_rd  = id_instr[11:7];
    wire [2:0] id_funct3 = id_instr[14:12];

    wire        id_reg_write, id_mem_read, id_mem_write, id_branch, id_jump, id_jalr;
    wire        id_alu_src_a_pc, id_alu_src_b_imm, id_wb_from_mem, id_wb_from_pc4;
    wire [2:0]  id_imm_type;
    wire [3:0]  id_alu_op;
    wire [31:0] id_imm;
    wire [31:0] id_rs1_data, id_rs2_data;

    reg         ex_valid;
    reg  [31:0] ex_pc;
    reg  [31:0] ex_rs1_data, ex_rs2_data, ex_imm;
    reg  [4:0]  ex_rs1, ex_rs2, ex_rd;
    reg  [2:0]  ex_funct3;
    reg         ex_reg_write, ex_mem_read, ex_mem_write, ex_branch, ex_jump, ex_jalr;
    reg         ex_alu_src_a_pc, ex_alu_src_b_imm, ex_wb_from_mem, ex_wb_from_pc4;
    reg  [3:0]  ex_alu_op;

    reg         mem_valid;
    reg  [31:0] mem_pc, mem_alu_res, mem_wdata;
    reg  [4:0]  mem_rd;
    reg         mem_reg_write, mem_mem_read, mem_mem_write, mem_wb_from_mem, mem_wb_from_pc4;

    reg  [31:0] wb_alu_res, wb_mem_rdata;
    reg         wb_wb_from_mem, wb_wb_from_pc4;

    wire [1:0] fwd_a, fwd_b;
    wire       stall_if, stall_id, flush_id, flush_ex;

    wire [31:0] mem_fwd_val = mem_wb_from_pc4 ? (mem_pc + 32'd4) : mem_alu_res;
    wire [31:0] wb_res_val  = wb_wb_from_mem  ? wb_mem_rdata :
                              (wb_wb_from_pc4 ? (wb_pc + 32'd4) : wb_alu_res);

    reg [31:0] ex_op_a_fwd;
    reg [31:0] ex_op_b_fwd;
    always @(*) begin
        case (fwd_a)
            2'b10:   ex_op_a_fwd = mem_fwd_val;
            2'b01:   ex_op_a_fwd = wb_res_val;
            default: ex_op_a_fwd = ex_rs1_data;
        endcase
        case (fwd_b)
            2'b10:   ex_op_b_fwd = mem_fwd_val;
            2'b01:   ex_op_b_fwd = wb_res_val;
            default: ex_op_b_fwd = ex_rs2_data;
        endcase
    end

    wire [31:0] alu_in_a = ex_alu_src_a_pc  ? ex_pc  : ex_op_a_fwd;
    wire [31:0] alu_in_b = ex_alu_src_b_imm ? ex_imm : ex_op_b_fwd;
    wire [31:0] ex_alu_res;

    reg take_branch;
    always @(*) begin
        take_branch = 1'b0;
        if (ex_valid && ex_branch) begin
            case (ex_funct3)
                3'b000: take_branch = (ex_op_a_fwd == ex_op_b_fwd);
                3'b001: take_branch = (ex_op_a_fwd != ex_op_b_fwd);
                3'b100: take_branch = ($signed(ex_op_a_fwd) < $signed(ex_op_b_fwd));
                3'b101: take_branch = ($signed(ex_op_a_fwd) >= $signed(ex_op_b_fwd));
                3'b110: take_branch = (ex_op_a_fwd < ex_op_b_fwd);
                3'b111: take_branch = (ex_op_a_fwd >= ex_op_b_fwd);
                default: take_branch = 1'b0;
            endcase
        end
    end

    wire ex_branch_taken = ex_valid && (take_branch || ex_jump);
    wire [31:0] ex_target_pc = ex_jalr ? ((ex_op_a_fwd + ex_imm) & 32'hFFFF_FFFE) : (ex_pc + ex_imm);

    rv32i_control u_ctrl (
        .instr(id_instr),
        .reg_write(id_reg_write), .mem_read(id_mem_read), .mem_write(id_mem_write),
        .branch(id_branch), .jump(id_jump), .jalr(id_jalr),
        .alu_src_a_pc(id_alu_src_a_pc), .alu_src_b_imm(id_alu_src_b_imm),
        .wb_from_mem(id_wb_from_mem), .wb_from_pc4(id_wb_from_pc4),
        .imm_type(id_imm_type), .alu_op(id_alu_op)
    );

    rv32i_imm_gen u_imm (.instr(id_instr), .imm_type(id_imm_type), .imm(id_imm));

    rv32i_regfile u_rf (
        .clk(clk), .rst_n(rst_n),
        .we(wb_valid && wb_reg_write),
        .rs1_addr(id_rs1), .rs2_addr(id_rs2),
        .rd_addr(wb_rd), .rd_wdata(wb_res_val),
        .rs1_rdata(id_rs1_data), .rs2_rdata(id_rs2_data)
    );

    rv32i_alu u_alu (.a(alu_in_a), .b(alu_in_b), .alu_op(ex_alu_op), .result(ex_alu_res));

    rv32i_hazard_unit u_haz (
        .id_rs1(id_rs1), .id_rs2(id_rs2),
        .ex_rs1(ex_rs1), .ex_rs2(ex_rs2), .ex_rd(ex_rd), .ex_mem_read(ex_mem_read && ex_valid),
        .ex_branch_taken(ex_branch_taken),
        .mem_rd(mem_rd), .mem_reg_write(mem_reg_write && mem_valid),
        .wb_rd(wb_rd), .wb_reg_write(wb_reg_write && wb_valid),
        .fwd_a(fwd_a), .fwd_b(fwd_b),
        .stall_if(stall_if), .stall_id(stall_id), .flush_id(flush_id), .flush_ex(flush_ex)
    );

    assign dmem_we    = mem_valid && mem_mem_write;
    assign dmem_re    = mem_valid && mem_mem_read;
    assign dmem_addr  = mem_alu_res;
    assign dmem_wdata = mem_wdata;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 32'h0;
            id_pc <= 32'h0; id_instr <= NOP_INSTR; id_valid <= 1'b0;
            ex_valid <= 1'b0; ex_pc <= 32'h0; ex_rs1_data <= 32'h0; ex_rs2_data <= 32'h0; ex_imm <= 32'h0;
            ex_rs1 <= 5'd0; ex_rs2 <= 5'd0; ex_rd <= 5'd0; ex_funct3 <= 3'd0;
            ex_reg_write <= 1'b0; ex_mem_read <= 1'b0; ex_mem_write <= 1'b0;
            ex_branch <= 1'b0; ex_jump <= 1'b0; ex_jalr <= 1'b0;
            ex_alu_src_a_pc <= 1'b0; ex_alu_src_b_imm <= 1'b0; ex_wb_from_mem <= 1'b0; ex_wb_from_pc4 <= 1'b0;
            ex_alu_op <= 4'd0;
            mem_valid <= 1'b0; mem_pc <= 32'h0; mem_alu_res <= 32'h0; mem_wdata <= 32'h0; mem_rd <= 5'd0;
            mem_reg_write <= 1'b0; mem_mem_read <= 1'b0; mem_mem_write <= 1'b0;
            mem_wb_from_mem <= 1'b0; mem_wb_from_pc4 <= 1'b0;
            wb_valid <= 1'b0; wb_pc <= 32'h0; wb_rd <= 5'd0; wb_reg_write <= 1'b0;
            wb_alu_res <= 32'h0; wb_mem_rdata <= 32'h0; wb_wb_from_mem <= 1'b0; wb_wb_from_pc4 <= 1'b0;
            wb_wdata <= 32'h0;
        end else begin
            if (ex_branch_taken) pc <= ex_target_pc;
            else if (!stall_if)  pc <= pc_plus4;

            if (flush_id) begin
                id_valid <= 1'b0; id_instr <= NOP_INSTR;
            end else if (!stall_id) begin
                id_valid <= 1'b1; id_pc <= pc; id_instr <= imem_rdata;
            end

            if (flush_ex) begin
                ex_valid <= 1'b0; ex_reg_write <= 1'b0; ex_mem_read <= 1'b0;
                ex_mem_write <= 1'b0; ex_branch <= 1'b0; ex_jump <= 1'b0; ex_jalr <= 1'b0;
            end else begin
                ex_valid <= id_valid; ex_pc <= id_pc;
                ex_rs1_data <= id_rs1_data; ex_rs2_data <= id_rs2_data; ex_imm <= id_imm;
                ex_rs1 <= id_rs1; ex_rs2 <= id_rs2; ex_rd <= id_rd; ex_funct3 <= id_funct3;
                ex_reg_write <= id_reg_write; ex_mem_read <= id_mem_read; ex_mem_write <= id_mem_write;
                ex_branch <= id_branch; ex_jump <= id_jump; ex_jalr <= id_jalr;
                ex_alu_src_a_pc <= id_alu_src_a_pc; ex_alu_src_b_imm <= id_alu_src_b_imm;
                ex_wb_from_mem <= id_wb_from_mem; ex_wb_from_pc4 <= id_wb_from_pc4; ex_alu_op <= id_alu_op;
            end

            mem_valid <= ex_valid; mem_pc <= ex_pc; mem_alu_res <= ex_alu_res;
            mem_wdata <= ex_op_b_fwd; mem_rd <= ex_rd; mem_reg_write <= ex_reg_write;
            mem_mem_read <= ex_mem_read; mem_mem_write <= ex_mem_write;
            mem_wb_from_mem <= ex_wb_from_mem; mem_wb_from_pc4 <= ex_wb_from_pc4;

            wb_valid <= mem_valid; wb_pc <= mem_pc; wb_rd <= mem_rd; wb_reg_write <= mem_reg_write;
            wb_alu_res <= mem_alu_res; wb_mem_rdata <= dmem_rdata;
            wb_wb_from_mem <= mem_wb_from_mem; wb_wb_from_pc4 <= mem_wb_from_pc4;
            wb_wdata <= mem_wb_from_mem ? dmem_rdata : (mem_wb_from_pc4 ? (mem_pc + 32'd4) : mem_alu_res);
        end
    end
endmodule
