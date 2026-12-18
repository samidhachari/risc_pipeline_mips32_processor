`timescale 1ns/1ps

module tb_mips32_mem;
    logic clk1 = 0, clk2 = 0, rst_n = 0;
    logic [31:0] pc_out, wb_out;
    logic halt;

    always #5 clk1 = ~clk1;
    always #5 clk2 = ~clk2;

    pipe_MIPS32 dut (.*);

    initial begin
        for (int i = 0; i < 256; i++) begin dut.imem[i] = 32'd0; dut.dmem[i] = 32'd0; end
        for (int i = 0; i < 32;  i++) dut.reg_bank[i] = 32'd0;

        dut.dmem[4] = 32'hCAFE_BABE; // word address 16 (byte offset 0x10)
        // R1 = 0, R2 = LW 0x10(R1), SW R2, 0x20(R1), LW R3, 0x20(R1)
        dut.imem[0] = {6'h08, 5'd0, 5'd2, 16'h0010};
        dut.imem[1] = 32'd0; dut.imem[2] = 32'd0; dut.imem[3] = 32'd0;
        dut.imem[4] = {6'h09, 5'd0, 5'd2, 16'h0020};
        dut.imem[5] = 32'd0; dut.imem[6] = 32'd0; dut.imem[7] = 32'd0;
        dut.imem[8] = {6'h08, 5'd0, 5'd3, 16'h0020};
        dut.imem[9] = 32'd0; dut.imem[10] = 32'd0; dut.imem[11] = 32'd0;
        dut.imem[12] = {6'h3F, 26'd0};

        repeat (4) @(posedge clk1);
        rst_n = 1;

        repeat (90) begin
            @(posedge clk1);
            if (halt) break;
        end

        if (!halt)
            $fatal(1, "tb_mips32_mem: timeout waiting for HALT");
        if (dut.dmem[8] !== 32'hCAFE_BABE)
            $error("tb_mips32_mem: dmem[8] mismatch got=%h", dut.dmem[8]);
        if (dut.reg_bank[3] !== 32'hCAFE_BABE)
            $fatal(1, "tb_mips32_mem: R3 mismatch got=%h", dut.reg_bank[3]);

        $display("PASS: tb_mips32_mem");
        $finish;
    end
endmodule