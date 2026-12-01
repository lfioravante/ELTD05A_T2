`timescale 1ns/1ps

module risc_TB;

    parameter WIDTH = 32;

    // Entradas do DUT
    reg  [WIDTH-1:0] Data_BUS_READ;
    reg  [WIDTH-1:0] Prog_BUS_READ;
    reg              CLK;
    reg              RST;

    // Saidas do DUT
    wire [WIDTH-1:0] ADDR_Prog;
    wire             CS_P;
    wire [WIDTH-1:0] ADDR;
    wire [WIDTH-1:0] Data_BUS_WRITE;
    wire             WE;
    wire             CS;

    // Sinais internos da Figura 1b monitorados via $init_signal_spy
    reg              CLK_SYS;
    reg              CLK_MUL;
    reg              jmpFlag;
    reg  [25:0]      jmpAddress;
    reg  [WIDTH-1:0] branchOffset;
    reg              zeroFlag;
    reg              branchFlag;
    reg  [9:0]       iAddress;
    reg              iWE;
    reg              CS_WB;
    reg  [WIDTH-1:0] writeBack;
    reg  [WIDTH-1:0] PC;
    reg  [WIDTH-1:0] INST;

    // Controle do log em arquivo .txt
    integer          fd;
    integer          ciclo_pc;
    integer          total_sw;
    reg  [WIDTH-1:0] prev_addr_prog;

    // Instanciacao do processador (DUT)
    risc dut (
        .Data_BUS_READ  (Data_BUS_READ),
        .Prog_BUS_READ  (Prog_BUS_READ),
        .CLK            (CLK),
        .RST            (RST),
        .ADDR_Prog      (ADDR_Prog),
        .CS_P           (CS_P),
        .ADDR           (ADDR),
        .Data_BUS_WRITE (Data_BUS_WRITE),
        .WE             (WE),
        .CS             (CS)
    );

    // Relogio externo obrigatorio de 50 MHz (periodo = 20 ns)
    initial CLK = 1'b0;
    always #10.0 CLK = ~CLK;

    // Vinculacao dos sinais internos via $init_signal_spy (ModelSim)
    initial begin
        $init_signal_spy("/risc_TB/dut/CLK_SYS",      "CLK_SYS",      1);
        $init_signal_spy("/risc_TB/dut/CLK_MUL",      "CLK_MUL",      1);
        $init_signal_spy("/risc_TB/dut/jmpFlag",      "jmpFlag",      1);
        $init_signal_spy("/risc_TB/dut/jmpAddress",   "jmpAddress",   1);
        $init_signal_spy("/risc_TB/dut/branchOffset", "branchOffset", 1);
        $init_signal_spy("/risc_TB/dut/zeroFlag",     "zeroFlag",     1);
        $init_signal_spy("/risc_TB/dut/branchFlag",   "branchFlag",   1);
        $init_signal_spy("/risc_TB/dut/iAddress",     "iAddress",     1);
        $init_signal_spy("/risc_TB/dut/iWE",          "iWE",          1);
        $init_signal_spy("/risc_TB/dut/CS_WB",        "CS_WB",        1);
        $init_signal_spy("/risc_TB/dut/writeBack",    "writeBack",    1);
        $init_signal_spy("/risc_TB/dut/PC",           "PC",           1);
        $init_signal_spy("/risc_TB/dut/INST",         "INST",         1);
    end

    // Estimulos e geracao do log risc_TB_output.txt
    initial begin
        Data_BUS_READ  = 32'h0000_0000;
        Prog_BUS_READ  = 32'h0000_0000;
        RST            = 1'b1;
        ciclo_pc       = 0;
        total_sw       = 0;
        prev_addr_prog = 32'hFFFF_FFFF;

        fd = $fopen("risc_TB_output.txt", "w");
        if (fd == 0) begin
            $display("[ERRO] Nao foi possivel criar o arquivo risc_TB_output.txt");
            $stop;
        end

        $fdisplay(fd, "===========================================================================================================");
        $fdisplay(fd, " LOG DE SIMULACAO - PROCESSADOR RISC 5 ESTAGIOS (GRUPO 11)");
        $fdisplay(fd, " CteMemProg = 0x00000000 (BASE_PROG = 0x00000000) | CteMemDados = 0x0125 (BASE_DADOS = 0x0C97)");
        $fdisplay(fd, "===========================================================================================================");
        $fdisplay(fd, "   Tempo(ns)  | Ciclo |  ADDR_Prog | CS_P |       ADDR | Data_BUS_WRITE | WE | CS |  writeBack | Evento");
        $fdisplay(fd, "-----------------------------------------------------------------------------------------------------------");

        #100;
        RST = 1'b0;
        $display("[INFO] Reset liberado em %0.2f ns. Aguardando travamento da PLL...", $realtime);

        // Execucao de 200 us (cobre duas voltas completas do programa de avaliacao)
        #200000;

        $fdisplay(fd, "-----------------------------------------------------------------------------------------------------------");
        $fdisplay(fd, " FIM DA SIMULACAO em %0.2f ns | Ciclos de PC: %0d | Total de SW: %0d",
                  $realtime, ciclo_pc, total_sw);
        $fdisplay(fd, "===========================================================================================================");
        $fclose(fd);

        $display("[FIM] Simulacao concluida em %0.2f ns | Ciclos: %0d | Escritas SW: %0d",
                 $realtime, ciclo_pc, total_sw);
        $stop;
    end

    // Amostragem apos estabilizacao completa dos pinos em Gate-Level (#40 ns)
    always @(posedge CLK) begin
        #5;
        if (!RST && (ADDR_Prog !== prev_addr_prog)) begin
            #40;
            ciclo_pc = ciclo_pc + 1;

            if (WE) begin
                total_sw = total_sw + 1;
                $fdisplay(fd, "%10.2f ns | %5d | 0x%08h |   %b  | 0x%08h |     0x%08h |  %b |  %b | 0x%08h | [SW] Dado=%0d",
                          $realtime, ciclo_pc, ADDR_Prog, CS_P, ADDR, Data_BUS_WRITE, WE, CS, writeBack, Data_BUS_WRITE);
                $display("[SW] t=%0.2f ns | PC=0x%08h | ADDR=0x%08h | Dado=0x%08h (%0d) | CS=%b",
                         $realtime, ADDR_Prog, ADDR, Data_BUS_WRITE, Data_BUS_WRITE, CS);
            end else begin
                $fdisplay(fd, "%10.2f ns | %5d | 0x%08h |   %b  | 0x%08h |     0x%08h |  %b |  %b | 0x%08h |",
                          $realtime, ciclo_pc, ADDR_Prog, CS_P, ADDR, Data_BUS_WRITE, WE, CS, writeBack);
            end

            prev_addr_prog = ADDR_Prog;
        end
    end

endmodule