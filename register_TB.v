`timescale 1ns/1ps

module register_TB;

    parameter WIDTH = 32;

    reg              clk;
    reg              rst;
    reg              clr;
    reg  [WIDTH-1:0] data_in;

    wire [WIDTH-1:0] data_out_ctrl;
    wire [WIDTH-1:0] data_out_data;

    integer erros;

    register #(
        .WIDTH     (WIDTH),
        .USE_RESET (1)
    ) dut_ctrl (
        .clk      (clk),
        .rst      (rst),
        .clr      (clr),
        .data_in  (data_in),
        .data_out (data_out_ctrl)
    );

    register #(
        .WIDTH     (WIDTH),
        .USE_RESET (0)
    ) dut_data (
        .clk      (clk),
        .rst      (rst),
        .clr      (1'b0),
        .data_in  (data_in),
        .data_out (data_out_data)
    );

    initial clk = 1'b0;
    always #10 clk = ~clk;

    initial begin
        erros   = 0;
        rst     = 1'b1;
        clr     = 1'b0;
        data_in = 32'hA5A5_5A5A;

        // 1. Reset assincrono no registrador de controle
        #15;
        if (data_out_ctrl !== 32'h0000_0000) begin
            $display("[ERRO] Reset assincrono: esperado 0x00000000, obtido 0x%08h", data_out_ctrl);
            erros = erros + 1;
        end

        // 2. Captura normal em posedge clk
        @(negedge clk);
        rst     = 1'b0;
        data_in = 32'h1234_5678;
        @(posedge clk);
        #1;
        if (data_out_ctrl !== 32'h1234_5678 || data_out_data !== 32'h1234_5678) begin
            $display("[ERRO] Captura: ctrl=0x%08h, data=0x%08h", data_out_ctrl, data_out_data);
            erros = erros + 1;
        end

        // 3. Limpeza sincrona (clr = 1) no registrador de controle
        @(negedge clk);
        clr     = 1'b1;
        data_in = 32'hFFFF_FFFF;
        @(posedge clk);
        #1;
        if (data_out_ctrl !== 32'h0000_0000) begin
            $display("[ERRO] Clear sincrono: esperado 0x00000000, obtido 0x%08h", data_out_ctrl);
            erros = erros + 1;
        end

        // 4. Retorno a operacao normal apos desativar clr
        @(negedge clk);
        clr     = 1'b0;
        data_in = 32'hCAFE_BABE;
        @(posedge clk);
        #1;
        if (data_out_ctrl !== 32'hCAFE_BABE || data_out_data !== 32'hCAFE_BABE) begin
            $display("[ERRO] Pos-clear: ctrl=0x%08h, data=0x%08h", data_out_ctrl, data_out_data);
            erros = erros + 1;
        end

        if (erros == 0)
            $display("[OK] register_TB concluido sem erros.");
        else
            $display("[FALHA] register_TB concluido com %0d erro(s).", erros);

        $stop;
    end

endmodule