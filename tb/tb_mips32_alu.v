`timescale 1ns/1ps

module tb_mips32_alu;
    logic clk1 = 0, clk2 = 0, rst_n = 0;
    logic [31:0] pc_out, wb_out;
    logic halt;

    always #5  clk1 = ~clk1;
    always #5  clk2 = ~clk2; // replace with phase-shifted clk2 if your bench requires non-overlap

    pipe_MIPS32 dut (.*);

    function automatic logic [31:0] enc_r(input logic [5:0] op, rs, rt, rd);
        enc_r = {op, rs, rt, rd, 11'd0};
    endfunction
    function automatic logic [31:0] enc_i(input logic [5:0] op, rs, rt, input logic [15:0] imm);
        enc_i = {op, rs, rt, imm};
    endfunction

    initial begin
        for (int i = 0; i < 256; i++) dut.imem[i] = 32'd0;
        for (int i = 0; i < 32;  i++) dut.reg_bank[i] = 32'd0;

        // R1 = 10, R2 = 3, R3 = R1 + R2 (13), R4 = R1 - R2 (7), R5 = R1 * R2 (30)
        dut.imem[0] = enc_i(6'h0A, 5'd0, 5'd1, 16'd10);
        dut.imem[1] = enc_i(6'h0A, 5'd0, 5'd2, 16'd3);
        dut.imem[2] = 32'd0; dut.imem[3] = 32'd0; dut.imem[4] = 32'd0;
        dut.imem[5] = enc_r(6'h00, 5'd1, 5'd2, 5'd3);
        dut.imem[6] = enc_r(6'h01, 5'd1, 5'd2, 5'd4);
        dut.imem[7] = enc_r(6'h05, 5'd1, 5'd2, 5'd5);
        dut.imem[8] = 32'd0; dut.imem[9] = 32'd0; dut.imem[10] = 32'd0;
        dut.imem[11] = {6'h3F, 26'd0};

        repeat (4) @(posedge clk1);
        rst_n = 1;

        repeat (80) begin
            @(posedge clk1);
            if (halt) break;
        end

        if (!halt)
            $fatal(1, "tb_mips32_alu: timeout waiting for HALT");
        if (dut.reg_bank[3] !== 32'd13)
            $error("tb_mips32_alu: R3 mismatch exp=13 got=%0d", dut.reg_bank[3]);
        if (dut.reg_bank[4] !== 32'd7)
            $error("tb_mips32_alu: R4 mismatch exp=7 got=%0d", dut.reg_bank[4]);
        if (dut.reg_bank[5] !== 32'd30)
            $fatal(1, "tb_mips32_alu: R5 mismatch exp=30 got=%0d", dut.reg_bank[5]);

        $display("PASS: tb_mips32_alu");
        $finish;
    end
endmodule