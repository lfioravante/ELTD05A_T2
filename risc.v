/*
 * ============================================================================
 * UNIVERSIDADE FEDERAL DE ITAJUBA - UNIFEI
 * ELTD15 - LABORATORIO DE SISTEMAS DIGITAIS
 * TRABALHO II - PROCESSADOR RISC (GRUPO 11)
 *
 * Constantes do Grupo 11:
 *   CteMemProg  = 0x0000_0000 -> BASE_PROG  = 11 * 0x0000 = 0x0000_0000
 *   CteMemDados = 0x0000_0125 -> BASE_DADOS = 11 * 0x0125 = 0x0000_0C97
 *
 * a) A latencia da arquitetura RISC em pipeline e de 4 ciclos de
   CLK_SYS (400 ns para periodo de 100 ns) desde a busca da instrucao ate a
   disponibilizacao do dado em writeBack, ou 5 ciclos de CLK_SYS (500 ns)
   ate a efetivacao da gravacao no Register File sincrono.
	
	b) O throughput nominal do sistema em regime permanente e de 1 instrucao por
   ciclo de clock do sistema (1 instrucao / CLK_SYS).
	
	c) FPGA utilizada: Cyclone IV GX - EP4CGX150DF31C7
	- Multiplicador (clk[1] / CLK_MUL): 272.55 MHz.
   - Sistema (clk[0] / CLK_SYS): 48.85 MHz.
	
	d) FPGA utilizada: Cyclone IV GX - EP4CGX150DF31C7.
   Como o CONTROL possui os quatro estados (S0_IDLE, S1_CHECK, S2_SHIFT e
   S3_DONE), a multiplicacao de 16 bits leva 2N + 2 = 34 ciclos de CLK_MUL
   dentro do estagio de execucao do sistema. Dividindo a Fmax do
   multiplicador (272.55 MHz) por 34 ciclos, obtem-se aproximadamente
   8.02 MHz. Como 8.02 MHz e menor que os 48.85 MHz do sistema no
   TimeQuest, a frequencia maxima de operacao do sistema e de ~8.02 MHz.
	
	e) Sim, ha risco potencial de metaestabilidade sempre que sinais cruzam a
   fronteira entre os dois dominios de clock (CLK_SYS e CLK_MUL) sem
   sincronizacao formal. Isso ocorre porque transicoes de sinal num dominio
   podem violar os tempos de setup e hold dos flip-flops amostrados pelo
   outro clock (por exemplo, na ativacao/conclusao do multiplicador ou na
   leitura do resultado/sinais de controle), levando temporariamente um
   flip-flop a um nivel indefinido antes de resolver para 0 ou 1. Embora
   a geracao dos clocks pela mesma PLL e a conclusao dos 34 ciclos de
   CLK_MUL dentro do ciclo de CLK_SYS ajudem a manter a operacao coerente,
   transferencias entre dominios distintos sem sincronizadores adequados
   apresentam risco de metaestabilidade em hardware real.
	
	f) Nao e eficiente em termos de velocidade. O multiplicador sequencial de
   16 bits (com estados S0_IDLE, S1_CHECK, S2_SHIFT e S3_DONE) exige
   2N + 2 = 34 ciclos de CLK_MUL para completar cada multiplicacao dentro do
   estagio de execucao do sistema. Isso obriga a reduzir a frequencia do
   clock do sistema (CLK_SYS) — limitando-a a ~8.02 MHz em vez de
   aproveitar os 48.85 MHz reportados para o sistema no TimeQuest —,
   penalizando a velocidade global de execucao mesmo para instrucoes que
   nao utilizam o multiplicador.
	
	g) 1. Substituir o multiplicador sequencial de 34 ciclos por multiplicador
      combinacional / em pipeline ou bloco multiplicador dedicado da FPGA
		2. Usar execucao multiciclo/pipelined com controle de stall/forwarding
      para a MUL em vez de limitar o clock global do sistema pela latencia
      total do multiplicador
		3. Otimizar caminhos criticos combinacionais (logica de controle, desvios
      e encaminhamento) e reduzir ciclos ociosos de controle onde possivel
 * ============================================================================
 */

module risc #(
    parameter WIDTH         = 32,
    parameter GRUPO         = 11,
    parameter CTE_MEM_PROG  = 32'h0000_0000,
    parameter CTE_MEM_DADOS = 32'h0000_0125
)(
    input  [WIDTH-1:0] Data_BUS_READ,
    input  [WIDTH-1:0] Prog_BUS_READ,
    input              CLK,
    input              RST,

    output [WIDTH-1:0] ADDR_Prog,
    output             CS_P,
    output [WIDTH-1:0] ADDR,
    output [WIDTH-1:0] Data_BUS_WRITE,
    output             WE,
    output             CS
);

    localparam [31:0] BASE_PROG  = GRUPO * CTE_MEM_PROG;  // 32'h0000_0000
    localparam [31:0] BASE_DADOS = GRUPO * CTE_MEM_DADOS; // 32'h0000_0C97

    // =========================================================================
    // 1. Geracao de Relogios (PLL) e Reset Sincronizado
    // =========================================================================
    (* keep = 1 *) wire CLK_SYS;
    (* keep = 1 *) wire CLK_MUL;
    wire locked;
    wire rst_sys = RST | ~locked;

    PLL u_PLL (
        .areset (RST),
        .inclk0 (CLK),
        .c0     (CLK_SYS),
        .c1     (CLK_MUL),
        .locked (locked)
    );

    // =========================================================================
    // Sinais internos nomeados conforme a Figura 1b (monitorados no risc_TB)
    // =========================================================================
    (* keep = 1 *) wire             jmpFlag;
    (* keep = 1 *) wire [25:0]      jmpAddress;
    (* keep = 1 *) wire [WIDTH-1:0] branchOffset;
    (* keep = 1 *) wire             zeroFlag;
    (* keep = 1 *) wire             branchFlag;
    (* keep = 1 *) wire [9:0]       iAddress;
    (* keep = 1 *) wire             iWE;
    (* keep = 1 *) wire             CS_WB;
    (* keep = 1 *) wire [WIDTH-1:0] writeBack;

    wire       flush_ctrl;
    wire       flush_if_cmd;
    wire       wb_reg_write;
    wire [4:0] wb_dest;

    // =========================================================================
    // 2. Estagio IF (Instruction Fetch) - InstMem sincrona absorve IF/ID
    // =========================================================================
    (* keep = 1 *) wire [WIDTH-1:0] PC;
    wire [WIDTH-1:0] PC_plus4 = PC + 32'd4;
    wire [WIDTH-1:0] instmem_q;
    wire [9:0]       prog_iAddress;

    reg              id_CS_P;
    reg  [WIDTH-1:0] id_prog_bus_read;
    reg              flush_if_reg;

    assign ADDR_Prog = PC;

    pc #(
        .WIDTH      (WIDTH),
        .RESET_ADDR (BASE_PROG)
    ) u_pc (
        .clk          (CLK_SYS),
        .rst          (rst_sys),
        .data_in      (PC_plus4),
        .jmpFlag      (jmpFlag),
        .jmpAddress   (jmpAddress),
        .branchFlag   (branchFlag),
        .zeroFlag     (zeroFlag),
        .branchOffset (branchOffset),
        .data_out     (PC),
        .flush_ctrl   (flush_ctrl),
        .flush_if     (flush_if_cmd)
    );

    ADDRDecoding_Prog #(
        .BASE (BASE_PROG)
    ) u_ADDRDecoding_Prog (
        .ADDR     (PC),
        .CS       (CS_P),
        .iAddress (prog_iAddress)
    );

    InstMem u_InstMem (
        .address (prog_iAddress),
        .clock   (CLK_SYS),
        .q       (instmem_q)
    );

    always @(posedge CLK_SYS or posedge rst_sys) begin
        if (rst_sys) begin
            id_CS_P          <= 1'b1;
            id_prog_bus_read <= {WIDTH{1'b0}};
            flush_if_reg     <= 1'b1;
        end else begin
            id_CS_P          <= CS_P;
            id_prog_bus_read <= Prog_BUS_READ;
            flush_if_reg     <= flush_if_cmd;
        end
    end

    wire [WIDTH-1:0] inst_mux_out;

    mux #(.WIDTH(WIDTH)) u_mux_inst (
        .data_in_1 (id_prog_bus_read),
        .data_in_2 (instmem_q),
        .sel       (id_CS_P),
        .data_out  (inst_mux_out)
    );

    (* keep = 1 *) wire [WIDTH-1:0] INST = flush_if_reg ? 32'd0 : inst_mux_out;

    // =========================================================================
    // 3. Estagio ID (Instruction Decode)
    // =========================================================================
    wire [4:0]  rs    = INST[25:21];
    wire [4:0]  rt    = INST[20:16];
    wire [4:0]  rd    = INST[15:11];
    wire [15:0] imm16 = INST[15:0];

    wire [WIDTH-1:0] dataOut1, dataOut2;
    wire [WIDTH-1:0] imm_ext;

    wire             id_branchFlag;
    wire [1:0]       alu_op;
    wire             alu_src_b, sel_mul, reg_write, mem_write, mem_to_reg, reg_dst;

    registerfile #(
        .DATA_WIDTH (WIDTH),
        .ADDR_WIDTH (5)
    ) u_registerfile (
        .clk        (CLK_SYS),
        .reset      (rst_sys),
        .wr         (wb_reg_write),
        .dataIn     (writeBack),
        .wrAddress  (wb_dest),
        .rdAddress1 (rs),
        .rdAddress2 (rt),
        .dataOut1   (dataOut1),
        .dataOut2   (dataOut2)
    );

    control #(.GRUPO(GRUPO)) u_control (
        .inst       (INST),
        .jmpAddress (jmpAddress),
        .jmpFlag    (jmpFlag),
        .branchFlag (id_branchFlag),
        .alu_op     (alu_op),
        .alu_src_b  (alu_src_b),
        .sel_mul    (sel_mul),
        .reg_write  (reg_write),
        .mem_read   (),
        .mem_write  (mem_write),
        .mem_to_reg (mem_to_reg),
        .reg_dst    (reg_dst)
    );

    extend #(
        .WIDTH_IN  (16),
        .WIDTH_OUT (WIDTH)
    ) u_extend (
        .in  (imm16),
        .out (imm_ext)
    );

    wire [4:0]  dest       = reg_dst ? rd : rt;
    wire [12:0] id_ctrl_in = {reg_write, mem_to_reg, mem_write, id_branchFlag, sel_mul, alu_src_b, alu_op, dest};

    // =========================================================================
    // Registrador de Pipeline: ID/EX (CTRL recebe limpeza sincrona flush_ctrl)
    // =========================================================================
    wire [WIDTH-1:0] ex_A, ex_B;
    wire [12:0]      ex_CTRL;

    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_IDEX_A    (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0),       .data_in(dataOut1),   .data_out(ex_A));
    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_IDEX_B    (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0),       .data_in(dataOut2),   .data_out(ex_B));
    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_IDEX_IMM  (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0),       .data_in(imm_ext),    .data_out(branchOffset));
    register #(.WIDTH(13),    .USE_RESET(1)) u_reg_IDEX_CTRL (.clk(CLK_SYS), .rst(rst_sys), .clr(flush_ctrl), .data_in(id_ctrl_in), .data_out(ex_CTRL));

    // =========================================================================
    // 4. Estagio EX (Execute)
    // =========================================================================
    wire       ex_reg_write  = ex_CTRL[12];
    wire       ex_mem_to_reg = ex_CTRL[11];
    wire       ex_mem_write  = ex_CTRL[10];
    assign     branchFlag    = ex_CTRL[9];
    wire       ex_sel_mul    = ex_CTRL[8];
    wire       ex_alu_src_b  = ex_CTRL[7];
    wire [1:0] ex_alu_op     = ex_CTRL[6:5];
    wire [4:0] ex_dest       = ex_CTRL[4:0];

    wire [WIDTH-1:0] alu_in_b;
    wire [WIDTH-1:0] alu_out;
    wire [WIDTH-1:0] mul_out;
    wire             mul_idle, mul_done;
    wire [WIDTH-1:0] ex_result;

    mux #(.WIDTH(WIDTH)) u_mux_alu_b (
        .data_in_1 (ex_B),
        .data_in_2 (branchOffset),
        .sel       (ex_alu_src_b),
        .data_out  (alu_in_b)
    );

    alu #(.WIDTH(WIDTH)) u_alu (
        .data_in_1 (ex_A),
        .data_in_2 (alu_in_b),
        .bits_sel  (ex_alu_op),
        .data_out  (alu_out),
        .zero      (zeroFlag)
    );

    // Geracao de pulso St de 1 ciclo de CLK_MUL por ciclo de CLK_SYS com MUL ativo
    reg sys_toggle;
    reg sys_toggle_d;

    always @(posedge CLK_SYS or posedge rst_sys) begin
        if (rst_sys) sys_toggle <= 1'b0;
        else         sys_toggle <= ~sys_toggle;
    end

    always @(posedge CLK_MUL or posedge rst_sys) begin
        if (rst_sys) sys_toggle_d <= 1'b0;
        else         sys_toggle_d <= sys_toggle;
    end

    wire mul_start = ex_sel_mul & (sys_toggle ^ sys_toggle_d);

    Multiplicador #(.N(16)) u_Multiplicador (
        .Multiplicando (ex_A[15:0]),
        .Multiplicador (ex_B[15:0]),
        .St            (mul_start),
        .Clk           (CLK_MUL),
        .rst           (rst_sys),
        .Produto       (mul_out),
        .Idle          (mul_idle),
        .Done          (mul_done)
    );

    mux #(.WIDTH(WIDTH)) u_mux_ex_res (
        .data_in_1 (alu_out),
        .data_in_2 (mul_out),
        .sel       (ex_sel_mul),
        .data_out  (ex_result)
    );

    wire [7:0] ex_ctrl_out = {ex_reg_write, ex_mem_to_reg, ex_mem_write, ex_dest};

    // =========================================================================
    // Registrador de Pipeline: EX/MEM
    // =========================================================================
    wire [WIDTH-1:0] mem_D, mem_B;
    wire [7:0]       mem_CTRL;

    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_EXMEM_D    (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(ex_result),   .data_out(mem_D));
    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_EXMEM_B    (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(ex_B),        .data_out(mem_B));
    register #(.WIDTH(8),     .USE_RESET(1)) u_reg_EXMEM_CTRL (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(ex_ctrl_out), .data_out(mem_CTRL));

    // =========================================================================
    // 5. Estagio MEM (Memory Access) - datamemory sincrona absorve registro M
    // =========================================================================
    wire       mem_reg_write  = mem_CTRL[7];
    wire       mem_mem_to_reg = mem_CTRL[6];
    wire       mem_mem_write  = mem_CTRL[5];
    wire [4:0] mem_dest       = mem_CTRL[4:0];

    wire [WIDTH-1:0] datamem_q;

    assign ADDR           = mem_D;
    assign Data_BUS_WRITE = mem_B;
    assign WE             = mem_mem_write;

    ADDRDecoding #(
        .BASE (BASE_DADOS)
    ) u_ADDRDecoding_Data (
        .ADDR     (mem_D),
        .WE       (mem_mem_write),
        .CS       (CS),
        .iAddress (iAddress),
        .iWE      (iWE)
    );

    datamemory u_datamemory (
        .address (iAddress),
        .clock   (CLK_SYS),
        .data    (mem_B),
        .wren    (iWE),
        .q       (datamem_q)
    );

    wire [6:0] mem_ctrl_out = {mem_reg_write, mem_mem_to_reg, mem_dest};

    // =========================================================================
    // Registrador de Pipeline: MEM/WB
    // =========================================================================
    wire [WIDTH-1:0] wb_D;
    wire [WIDTH-1:0] wb_M;
    wire [6:0]       wb_CTRL;
    wire [WIDTH-1:0] wb_ext_data;

    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_MEMWB_D    (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(mem_D),         .data_out(wb_D));
    register #(.WIDTH(WIDTH), .USE_RESET(0)) u_reg_MEMWB_EXT  (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(Data_BUS_READ), .data_out(wb_ext_data));
    register #(.WIDTH(1),     .USE_RESET(1)) u_reg_MEMWB_CS   (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(CS),            .data_out(CS_WB));
    register #(.WIDTH(7),     .USE_RESET(1)) u_reg_MEMWB_CTRL (.clk(CLK_SYS), .rst(rst_sys), .clr(1'b0), .data_in(mem_ctrl_out),  .data_out(wb_CTRL));

    // =========================================================================
    // 6. Estagio WB (Write Back)
    // =========================================================================
    assign wb_reg_write  = wb_CTRL[6];
    wire   wb_mem_to_reg = wb_CTRL[5];
    assign wb_dest       = wb_CTRL[4:0];

    mux #(.WIDTH(WIDTH)) u_mux_mem (
        .data_in_1 (wb_ext_data),
        .data_in_2 (datamem_q),
        .sel       (CS_WB),
        .data_out  (wb_M)
    );

    mux #(.WIDTH(WIDTH)) u_mux_wb (
        .data_in_1 (wb_D),
        .data_in_2 (wb_M),
        .sel       (wb_mem_to_reg),
        .data_out  (writeBack)
    );

endmodule