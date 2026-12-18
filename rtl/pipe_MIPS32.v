`timescale 1ns/1ps

module pipe_MIPS32 (
    input  logic        clk1,
    input  logic        clk2,
    input  logic        rst_n,
    output logic [31:0] pc_out,
    output logic [31:0] wb_out,
    output logic        halt
);
    localparam logic [31:0] NOP_INSTR = 32'h0000_0000;

    // Architectural state (32 x 32-bit GPRs, 256-word IMEM, 256-word DMEM)
    logic [31:0] reg_bank [0:31];
    logic [31:0] imem     [0:255];
    logic [31:0] dmem     [0:255];

    // Pipeline registers
    logic [31:0] pc, if_id_ir, if_id_npc;
    logic [31:0] id_ex_ir, id_ex_npc, id_ex_a, id_ex_b, id_ex_imm;
    logic [2:0]  id_ex_type;
    logic [31:0] ex_mem_ir, ex_mem_alu_out, ex_mem_b;
    logic [2:0]  ex_mem_type;
    logic        ex_mem_cond;
    logic [31:0] mem_wb_ir, mem_wb_alu_out, mem_wb_lmd;
    logic [2:0]  mem_wb_type;

    localparam logic [2:0] RR_ALU = 3'd0, RM_ALU = 3'd1, LOAD = 3'd2,
                           STORE  = 3'd3, BRANCH = 3'd4, HALT = 3'd5;

    // Opcodes (MIPS-like subset)
    localparam logic [5:0] OP_ADD  = 6'h00, OP_SUB  = 6'h01, OP_AND  = 6'h02,
                           OP_OR   = 6'h03, OP_SLT  = 6'h04, OP_MUL  = 6'h05,
                           OP_LW   = 6'h08, OP_SW   = 6'h09, OP_ADDI = 6'h0A,
                           OP_BEQZ = 6'h0C, OP_HLT  = 6'h3F;

    logic [5:0]  id_op;
    logic [4:0]  id_rs, id_rt, id_rd;
    logic [31:0] id_ra, id_rb;
    logic [2:0]  ex_type_sel;
    logic        branch_taken;

    assign pc_out = pc;

    // IF stage (clk1)
    always_ff @(posedge clk1 or negedge rst_n) begin
        if (!rst_n) begin
            pc         <= 32'd0;
            if_id_ir   <= NOP_INSTR;
            if_id_npc  <= 32'd0;
            halt       <= 1'b0;
        end else if (!halt) begin
            if (branch_taken) begin
                pc        <= ex_mem_alu_out;
                if_id_ir  <= NOP_INSTR;
                if_id_npc <= ex_mem_alu_out;
            end else begin
                if_id_ir  <= imem[pc[9:2]];
                if_id_npc <= pc + 32'd4;
                pc        <= pc + 32'd4;
            end
        end
    end

    // ID stage (clk2)
    always_comb begin
        id_op = if_id_ir[31:26];
        id_rs = if_id_ir[25:21];
        id_rt = if_id_ir[20:16];
        id_rd = if_id_ir[15:11];
        id_ra = (id_rs == 5'd0) ? 32'd0 : reg_bank[id_rs];
        id_rb = (id_rt == 5'd0) ? 32'd0 : reg_bank[id_rt];
    end

    always_ff @(posedge clk2 or negedge rst_n) begin
        if (!rst_n) begin
            id_ex_ir   <= NOP_INSTR;
            id_ex_npc  <= 32'd0;
            id_ex_a    <= 32'd0;
            id_ex_b    <= 32'd0;
            id_ex_imm  <= 32'd0;
            id_ex_type <= RR_ALU;
        end else if (!halt) begin
            id_ex_npc <= if_id_npc;
            id_ex_a   <= id_ra;
            id_ex_b   <= id_rb;
            id_ex_imm <= {{16{if_id_ir[15]}}, if_id_ir[15:0]};

            if (if_id_ir == NOP_INSTR) begin
                id_ex_ir   <= NOP_INSTR;
                id_ex_type <= RR_ALU;
            end else begin
                id_ex_ir <= if_id_ir;
                case (id_op)
                    OP_ADD, OP_SUB, OP_AND, OP_OR, OP_SLT, OP_MUL: id_ex_type <= RR_ALU;
                    OP_ADDI:                                         id_ex_type <= RM_ALU;
                    OP_LW:                                           id_ex_type <= LOAD;
                    OP_SW:                                           id_ex_type <= STORE;
                    OP_BEQZ:                                         id_ex_type <= BRANCH;
                    OP_HLT:                                          id_ex_type <= HALT;
                    default:                                         id_ex_type <= RR_ALU;
                endcase
            end
        end
    end

    // EX stage (clk1)
    always_ff @(posedge clk1 or negedge rst_n) begin
        if (!rst_n) begin
            ex_mem_ir      <= NOP_INSTR;
            ex_mem_alu_out <= 32'd0;
            ex_mem_b       <= 32'd0;
            ex_mem_type    <= RR_ALU;
            ex_mem_cond    <= 1'b0;
        end else if (!halt) begin
            ex_mem_ir   <= id_ex_ir;
            ex_mem_type <= id_ex_type;
            ex_mem_b    <= id_ex_b;
            ex_mem_cond <= 1'b0;

            case (id_ex_type)
                RR_ALU: begin
                    case (id_ex_ir[31:26])
                        OP_ADD:  ex_mem_alu_out <= id_ex_a + id_ex_b;
                        OP_SUB:  ex_mem_alu_out <= id_ex_a - id_ex_b;
                        OP_AND:  ex_mem_alu_out <= id_ex_a & id_ex_b;
                        OP_OR:   ex_mem_alu_out <= id_ex_a | id_ex_b;
                        OP_SLT:  ex_mem_alu_out <= ($signed(id_ex_a) < $signed(id_ex_b)) ? 32'd1 : 32'd0;
                        OP_MUL:  ex_mem_alu_out <= id_ex_a * id_ex_b;
                        default: ex_mem_alu_out <= 32'd0;
                    endcase
                end
                RM_ALU: begin
                    ex_mem_alu_out <= id_ex_a + id_ex_imm;
                end
                LOAD, STORE: begin
                    ex_mem_alu_out <= id_ex_a + id_ex_imm;
                end
                BRANCH: begin
                    ex_mem_alu_out <= id_ex_npc + (id_ex_imm << 2);
                    ex_mem_cond    <= (id_ex_a == 32'd0);
                end
                default: ex_mem_alu_out <= 32'd0;
            endcase
        end
    end

    assign branch_taken = (ex_mem_type == BRANCH) && ex_mem_cond;

    // MEM stage (clk2)
    always_ff @(posedge clk2 or negedge rst_n) begin
        if (!rst_n) begin
            mem_wb_ir      <= NOP_INSTR;
            mem_wb_alu_out <= 32'd0;
            mem_wb_lmd     <= 32'd0;
            mem_wb_type    <= RR_ALU;
        end else if (!halt) begin
            mem_wb_ir      <= ex_mem_ir;
            mem_wb_alu_out <= ex_mem_alu_out;
            mem_wb_type    <= ex_mem_type;
            mem_wb_lmd     <= 32'd0;

            case (ex_mem_type)
                LOAD:  mem_wb_lmd <= dmem[ex_mem_alu_out[9:2]];
                STORE: dmem[ex_mem_alu_out[9:2]] <= ex_mem_b;
                default: ;
            endcase
        end
    end

    // WB stage (clk1)
    always_ff @(posedge clk1 or negedge rst_n) begin
        if (!rst_n) begin
            wb_out <= 32'd0;
            halt   <= 1'b0;
        end else if (!halt) begin
            case (mem_wb_type)
                RR_ALU: begin
                    if (mem_wb_ir != NOP_INSTR && mem_wb_ir[15:11] != 5'd0) begin
                        reg_bank[mem_wb_ir[15:11]] <= mem_wb_alu_out;
                        wb_out <= mem_wb_alu_out;
                    end
                end
                RM_ALU: begin
                    if (mem_wb_ir[20:16] != 5'd0) begin
                        reg_bank[mem_wb_ir[20:16]] <= mem_wb_alu_out;
                        wb_out <= mem_wb_alu_out;
                    end
                end
                LOAD: begin
                    if (mem_wb_ir[20:16] != 5'd0) begin
                        reg_bank[mem_wb_ir[20:16]] <= mem_wb_lmd;
                        wb_out <= mem_wb_lmd;
                    end
                end
                HALT: begin
                    halt <= 1'b1;
                end
                default: ;
            endcase
        end
    end
endmodule