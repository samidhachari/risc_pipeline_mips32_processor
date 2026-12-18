`timescale 1ns/1ps

module tb_mips32_hazards;
    logic clk1 = 0, clk2 = 0, rst_n = 0;
    logic [31:0] pc_out, wb_out;
    logic halt;

    always #5 clk1 = ~clk1;
    always #5 clk2 = ~clk2;

    pipe_MIPS32 dut (.*);

    initial begin
        for (int i = 0; i < 256; i++) dut.imem[i] = 32'd0;
        for (int i = 0; i < 32;  i++) dut.reg_bank[i] = 32'd0;

        // Branch taken when R0 == 0 -> skip imem[1] (which would set R9 = 99), land at word 4
        dut.imem[0] = {6'h0C, 5'd0, 5'd0, 16'd2}; // BEQZ R0, +2 -> pc = 4 + 8 = 12 (word 3)
        dut.imem[1] = {6'h0A, 5'd0, 5'd9, 16'd99}; // should be flushed/skipped
        dut.imem[2] = 32'd0;
        dut.imem[3] = {6'h0A, 5'd0, 5'd9, 16'd7};
        dut.imem[4] = 32'd0; dut.imem[5] = 32'd0; dut.imem[6] = 32'd0;
        dut.imem[7] = {6'h3F, 26'd0};

        repeat (4) @(posedge clk1);
        rst_n = 1;

        repeat (80) begin
            @(posedge clk1);
            if (halt) break;
        end

        if (!halt)
            $fatal(1, "tb_mips32_hazards: timeout waiting for HALT");
        if (dut.reg_bank[9] !== 32'd7)
            $fatal(1, "tb_mips32_hazards: expected R9=7 (branch/flush check), got %0d", dut.reg_bank[9]);

        $display("PASS: tb_mips32_hazards");
        $finish;
    end
endmodule