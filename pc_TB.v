`timescale 1ns/1ps

module pc_TB;

    parameter WIDTH      = 32;
    parameter RESET_ADDR = 32'h0000_0000;

    reg              clk;
    reg              rst;
    wire [WIDTH-1:0] data_in;
    reg              jmpFlag;
    reg  [25:0]      jmpAddress;
    reg              branchFlag;
    reg              zeroFlag;
    reg  [WIDTH-1:0] branchOffset;

    wire [WIDTH-1:0] data_out;
    wire             flush_ctrl;
    wire             flush_if;

    integer erros;

    assign data_in = data_out + 32'd4;

    pc #(
        .WIDTH      (WIDTH),
        .RESET_ADDR (RESET_ADDR)
    ) dut (
        .clk          (clk),
        .rst          (rst),
        .data_in      (data_in),
        .jmpFlag      (jmpFlag),
        .jmpAddress   (jmpAddress),
        .branchFlag   (branchFlag),
        .zeroFlag     (zeroFlag),
        .branchOffset (branchOffset),
        .data_out     (data_out),
        .flush_ctrl   (flush_ctrl),
        .flush_if     (flush_if)
    );

    initial clk = 1'b0;
    always #10 clk = ~clk;

    initial begin
        erros        = 0;
        rst          = 1'b1;
        jmpFlag      = 1'b0;
        jmpAddress   = 26'd0;
        branchFlag   = 1'b0;
        zeroFlag     = 1'b0;
        branchOffset = 32'd0;

        // 1. Verificacao do reset
        #25;
        if (data_out !== RESET_ADDR) begin
            $display("[ERRO] Reset: esperado 0x%08h, obtido 0x%08h", RESET_ADDR, data_out);
            erros = erros + 1;
        end
        rst = 1'b0;

        // 2. Avanco sequencial (+4 por ciclo)
        repeat (4) @(posedge clk);
        #1;
        if (data_out !== 32'h0000_0010) begin
            $display("[ERRO] Sequencial: esperado 0x00000010, obtido 0x%08h", data_out);
            erros = erros + 1;
        end

        // 3. BNE nao tomado (branchFlag = 1, zeroFlag = 1 -> avanca +4)
        @(negedge clk);
        branchFlag   = 1'b1;
        zeroFlag     = 1'b1;
        branchOffset = 32'hFFFF_FFF0; // -16
        #1;
        if (flush_ctrl !== 1'b0 || flush_if !== 1'b0) begin
            $display("[ERRO] BNE nao tomado gerou flush indevido.");
            erros = erros + 1;
        end
        @(posedge clk);
        #1;
        if (data_out !== 32'h0000_0014) begin
            $display("[ERRO] BNE nao tomado: esperado 0x00000014, obtido 0x%08h", data_out);
            erros = erros + 1;
        end

        // 4. BNE tomado (branchFlag = 1, zeroFlag = 0 -> (PC - 4) + offset)
        // Com PC = 0x28 e offset = -16 (0xFFFF_FFF0), alvo = (0x28 - 4) - 16 = 0x14
        @(negedge clk);
        branchFlag = 1'b0;
        repeat (5) @(posedge clk); // PC chega a 0x28
        @(negedge clk);
        branchFlag   = 1'b1;
        zeroFlag     = 1'b0;
        branchOffset = 32'hFFFF_FFF0;
        #1;
        if (flush_ctrl !== 1'b1 || flush_if !== 1'b1) begin
            $display("[ERRO] BNE tomado nao ativou flush_ctrl/flush_if.");
            erros = erros + 1;
        end
        @(posedge clk);
        #1;
        if (data_out !== 32'h0000_0014) begin
            $display("[ERRO] BNE tomado: esperado 0x00000014, obtido 0x%08h", data_out);
            erros = erros + 1;
        end

        // 5. JMP incondicional (alvo = 0x0000_0004)
        @(negedge clk);
        branchFlag = 1'b0;
        jmpFlag    = 1'b1;
        jmpAddress = 26'h000_0004;
        #1;
        if (flush_ctrl !== 1'b0 || flush_if !== 1'b1) begin
            $display("[ERRO] JMP: flush esperado (ctrl=0, if=1), obtido (%b, %b)", flush_ctrl, flush_if);
            erros = erros + 1;
        end
        @(posedge clk);
        #1;
        if (data_out !== 32'h0000_0004) begin
            $display("[ERRO] JMP: esperado 0x00000004, obtido 0x%08h", data_out);
            erros = erros + 1;
        end

        // 6. Prioridade de BNE sobre JMP quando ambos ativos
        @(negedge clk);
        branchFlag   = 1'b1;
        zeroFlag     = 1'b0;
        branchOffset = 32'd32; // (0x04 - 4) + 32 = 0x20
        jmpFlag      = 1'b1;
        jmpAddress   = 26'h000_00FC;
        @(posedge clk);
        #1;
        if (data_out !== 32'h0000_0020) begin
            $display("[ERRO] Prioridade BNE/JMP: esperado 0x00000020, obtido 0x%08h", data_out);
            erros = erros + 1;
        end

        if (erros == 0)
            $display("[OK] pc_TB concluido sem erros.");
        else
            $display("[FALHA] pc_TB concluido com %0d erro(s).", erros);

        $stop;
    end

endmodule