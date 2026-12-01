# Processador RISC Pipelined de 5 Estágios em FPGA — ELTD05A (Trabalho 2)

Este repositório contém a implementação em Verilog HDL (IEEE 1364-2001) de um processador RISC de 32 bits com *pipeline* de 5 estágios, desenvolvido para a disciplina **ELTD05A (Trabalho 2)**. A arquitetura foi adaptada para síntese em FPGAs da família **Intel/Altera Cyclone IV GX** por meio do **Quartus**, integrando memórias internas síncronas (*Block RAM*), conjunto de instruções customizado (ISA), multiplicador sequencial de 16 bits em domínio *dual-clock* via `ALTPLL` e verificação pós-síntese (*gate-level*) no simulador **ModelSim**.

---

## Sumário

1. [Visão Geral da Arquitetura](#1-visão-geral-da-arquitetura)
2. [Conjunto de Instruções (ISA)](#2-conjunto-de-instruções-isa)
3. [Multiplicador Iterativo e Domínio Dual-Clock](#3-multiplicador-iterativo-e-domínio-dual-clock)
4. [Módulos do Projeto](#4-módulos-do-projeto)
   - [4.1 Núcleo do Processador e Caminho de Dados](#41-núcleo-do-processador-e-caminho-de-dados)
   - [4.2 Memórias e Decodificação de Endereços](#42-memórias-e-decodificação-de-endereços)
   - [4.3 Unidade Multiplicadora Dedicada](#43-unidade-multiplicadora-dedicada)
   - [4.4 Gerenciamento de Clock (PLL)](#44-gerenciamento-de-clock-pll)
5. [Estrutura do Repositório](#5-estrutura-do-repositório)
6. [Pré-requisitos e Restrições de Ambiente](#6-pré-requisitos-e-restrições-de-ambiente)
7. [Síntese e Análise Temporal no Quartus](#7-síntese-e-análise-temporal-no-quartus)
8. [Verificação e Simulação no ModelSim](#8-verificação-e-simulação-no-modelsim)
   - [8.1 Simulação Pós-Síntese (Gate-Level)](#81-simulação-pós-síntese-gate-level)
   - [8.2 Relação de Testbenches](#82-relação-de-testbenches)
9. [Análise de Desempenho e Considerações Arquiteturais](#9-análise-de-desempenho-e-considerações-arquiteturais)

---

## 1. Visão Geral da Arquitetura

O processador implementa um *pipeline* de 5 estágios (**IF**, **ID**, **EX**, **MEM** e **WB**) com palavra de 32 bits em ordenação *Big-Endian* e banco de 32 registradores de propósito geral (`r0` a `r31`), com `r0` fixado em zero (`32'h00000000`).

```mermaid
graph TD
    subgraph Pipeline_RISC ["Microarquitetura RISC com BRAM Síncrona e Multiplicador Dual-Clock"]
        IF["<b>IF (Busca)</b><br>pc.v, InstMem.v (1kWord BRAM)<br>ADDRDecoding_Prog.v"]
        ID["<b>ID (Decodificação)</b><br>registerfile.v (32x32, r0=0)<br>control.v, extend.v"]
        EX["<b>EX (Execução)</b><br>alu.v (32 bits)<br>Multiplicador.v (Shift-Add 16 bits)"]
        MEM["<b>MEM (Memória)</b><br>datamemory.v (1kWord BRAM)<br>ADDRDecoding.v"]
        WB["<b>WB (Write-Back)</b><br>mux.v (Seleção de retorno)<br>Escrita no registerfile.v"]

        PLL["<b>PLL/PLL.v (ALTPLL)</b><br>Referência: 50 MHz<br>Saídas: CLK_SYS e CLK_MUL"]

        PLL -->|CLK_SYS| IF
        PLL -->|CLK_SYS| ID
        PLL -->|CLK_SYS| EX
        PLL -->|CLK_SYS| MEM
        PLL -->|CLK_SYS| WB
        PLL -->|CLK_MUL| EX

        IF --> ID
        ID --> EX
        EX --> MEM
        MEM --> WB
        WB -.->|Write-Back| ID
    end
```

### Adequação para BRAMs Síncronas e Mapeamento de Memória

* **BRAMs Síncronas:** Diferentemente de modelos acadêmicos com leitura combinacional, as memórias embutidas da FPGA Cyclone IV GX (blocos M4K/M9K) operam de forma síncrona na leitura e na escrita. Os registradores internos de entrada e saída das BRAMs (`InstMem.v` e `datamemory.v`) são incorporados à estrutura do *pipeline*, eliminando registradores de estágio redundantes entre IF/ID e MEM/WB.
* **Particionamento de Endereços:** Cada memória possui capacidade de `1kWord` ($1024$ palavras de 32 bits $= 4096\text{ bytes}$), alocada de forma paramétrica em função do identificador do grupo (`Grupo`) e das constantes de programa (`CteMemProg`) e dados (`CteMemDados`):
  * $`\mathrm{Base}_{\mathrm{Prog}} = \mathrm{Grupo} \times \mathrm{CteMemProg}`$
  * $`\mathrm{Base}_{\mathrm{Dados}} = \mathrm{Grupo} \times \mathrm{CteMemDados}`$
* **Vetor de Reset:** Ao acionar o sinal de *reset*, o contador de programa (`pc.v`) é inicializado em $`\mathrm{PC}_{\mathrm{reset}} = \mathrm{Base}_{\mathrm{Prog}}`$.
* **Decodificação Interna/Externa:** Os módulos `ADDRDecoding_Prog.v` e `ADDRDecoding.v` selecionam o acesso entre as BRAMs internas (dentro da janela de `1kWord`) e o barramento externo.

---

## 2. Conjunto de Instruções (ISA)

Todas as instruções possuem largura fixa de 32 bits em alinhamento *Big-Endian*, divididas nos formatos **R**, **I** e **J**, com *opcodes* parametrizados pelo número do grupo (`Grupo`).

### Formato R

Estrutura: `{Opcode[31:26], rs[25:21], rt[20:16], rd[15:11], shamt[10:6], funct[5:0]}`, com $\mathrm{Opcode} = \mathrm{Grupo} + 10$ e $\mathrm{shamt} = 10$.

| Mnemônico | Opcode (6b) | `funct` (6b) | Operação |
| :--- | :--- | :--- | :--- |
| `ADD` | $\mathrm{Grupo} + 10$ | `32` | $R[\mathrm{rd}] = R[\mathrm{rs}] + R[\mathrm{rt}]$ |
| `SUB` | $\mathrm{Grupo} + 10$ | `34` | $R[\mathrm{rd}] = R[\mathrm{rs}] - R[\mathrm{rt}]$ |
| `MUL` | $\mathrm{Grupo} + 10$ | `50` | $R[\mathrm{rd}] = R[\mathrm{rs}][15:0] \times R[\mathrm{rt}][15:0]$ |
| `AND` | $\mathrm{Grupo} + 10$ | `36` | $R[\mathrm{rd}] = R[\mathrm{rs}] \land R[\mathrm{rt}]$ |
| `OR` | $\mathrm{Grupo} + 10$ | `37` | $R[\mathrm{rd}] = R[\mathrm{rs}] \lor R[\mathrm{rt}]$ |

### Formato I

Estrutura: `{Opcode[31:26], rs[25:21], rt[20:16], offset[15:0]}`.

| Mnemônico | Opcode (6b) | Operação |
| :--- | :--- | :--- |
| `LW` | $\mathrm{Grupo} + 32$ | $R[\mathrm{rt}] = M[R[\mathrm{rs}] + \mathrm{SignExt}(\mathrm{offset})]$ |
| `SW` | $\mathrm{Grupo} + 33$ | $M[R[\mathrm{rs}] + \mathrm{SignExt}(\mathrm{offset})] = R[\mathrm{rt}]$ |
| `BNE` | $\mathrm{Grupo} + 34$ | Se $R[\mathrm{rs}] \ne R[\mathrm{rt}]$, desvia o $\mathrm{PC}$ a partir de $\mathrm{PC} + 4$ e `offset` |
| `ADDI` | $\mathrm{Grupo} + 35$ | $R[\mathrm{rt}] = R[\mathrm{rs}] + \mathrm{SignExt}(\mathrm{offset})$ |
| `ORI` | $\mathrm{Grupo} + 36$ | $R[\mathrm{rt}] = R[\mathrm{rs}] \lor \mathrm{Ext}(\mathrm{offset})$ |

### Formato J

Estrutura: `{Opcode[31:26], JumpADDR[25:0]}`.

| Mnemônico | Opcode (6b) | Operação |
| :--- | :--- | :--- |
| `JMP` | `2` | Salto incondicional para o endereço formado por `JumpADDR` |

---

## 3. Multiplicador Iterativo e Domínio Dual-Clock

A instrução `MUL` não utiliza o operador `*` em Verilog; a operação é executada por um multiplicador sequencial de 16 bits por soma e deslocamento (*Shift-Add*), controlado por máquina de estados finitos (FSM) no estágio **EX**.

Para manter a taxa de vazão de 1 instrução por ciclo de `CLK_SYS` sem pausas (*stalls*) no *pipeline*, todas as iterações do multiplicador ocorrem dentro de um único período de `CLK_SYS` por meio de um relógio dedicado (`CLK_MUL`), sintetizado junto a `CLK_SYS` no bloco IP `ALTPLL` (`PLL/PLL.v`) a partir de uma referência externa de **50 MHz**, configurado por fatores inteiros de multiplicação e divisão.

Para operandos de $N = 16$ bits, a latência operacional do multiplicador é:

```math
L_{\mathrm{mul}} = 2N + k \quad \bigl(k \in \{0, 1, 2\} \implies L_{\mathrm{mul}} \in \{32, 33, 34\}\text{ ciclos de CLK\_MUL}\bigr)
```

A relação temporal entre os domínios e a frequência máxima efetiva do sistema integrado são definidas por:

```math
f_{\mathrm{SYS}} \le \frac{f_{\mathrm{MUL}}}{L_{\mathrm{mul}}}
```

```math
f_{\max,\mathrm{total}} = \min \left( f_{\max,\mathrm{SYS}}^{\mathrm{TimeQuest}}, \ \frac{f_{\max,\mathrm{MUL}}^{\mathrm{TimeQuest}}}{L_{\mathrm{mul}}} \right)
```

---

## 4. Módulos do Projeto

### 4.1 Núcleo do Processador e Caminho de Dados

| Arquivo | Componente | Descrição |
| :--- | :--- | :--- |
| `risc.v` | Módulo *top-level* | Interconecta todos os estágios do *pipeline*, barramentos internos (com diretivas de preservação para *gate-level*), memórias, multiplicador e PLL. Contém no cabeçalho a documentação das questões de análise do projeto. |
| `pc.v` | Contador de Programa | Mantém o endereço da instrução atual, inicializado em $`\mathrm{Base}_{\mathrm{Prog}}`$ durante o *reset*. |
| `control.v` | Unidade de Controle | Decodifica `Opcode` e `funct`, gerando os sinais de controle da ULA, das memórias, de desvios e da escrita no banco de registradores. |
| `alu.v` | Unidade Lógica e Aritmética | Executa operações aritméticas e lógicas de 32 bits (`ADD`, `SUB`, `AND`, `OR`) e sinalização de comparação para desvios. |
| `registerfile.v` | Banco de Registradores | Implementa 32 registradores de 32 bits com leitura de dois operandos e `r0` fixado em zero. |
| `register.v` | Registrador de Pipeline | Elemento síncrono de armazenamento para desacoplamento entre estágios do caminho de dados. |
| `extend.v` | Extensor de Imediatos | Realiza a extensão de 16 bits para 32 bits dos campos imediatos das instruções Tipo I. |
| `mux.v` | Multiplexador | Seleciona sinais entre caminhos de dados, endereços de registradores e desvio de fluxo. |

### 4.2 Memórias e Decodificação de Endereços

| Arquivo | Descrição |
| :--- | :--- |
| `InstMem.v` / `InstMem.qip` | Memória de instruções síncrona de `1kWord` gerada via IP Catalog. |
| `datamemory.v` / `datamemory.qip` | Memória de dados síncrona de `1kWord` gerada via IP Catalog. |
| `ADDRDecoding_Prog.v` | Decodificador de endereços para seleção da memória interna de programa. |
| `ADDRDecoding.v` | Decodificador de endereços para seleção da memória interna de dados. |
| `Code.hex` / `Code.ver` | Código de máquina para inicialização da memória de instruções. |
| `Data.hex` / `Data.ver` | Conteúdo inicial da memória de dados. |

### 4.3 Unidade Multiplicadora Dedicada

| Arquivo | Descrição |
| :--- | :--- |
| `Multiplicador/Multiplicador.v` | Módulo *top-level* do multiplicador iterativo de 16 bits operando em `CLK_MUL`. |
| `Multiplicador/ACC.v` | Registrador acumulador com carga e deslocamento para armazenamento dos produtos parciais. |
| `Multiplicador/Adder.v` | Somador empregado nas iterações do algoritmo *Shift-Add*. |
| `Multiplicador/Counter.v` | Contador de ciclos responsável por sinalizar o fim das iterações. |
| `Multiplicador/CONTROL.v` | Máquina de estados finitos (FSM) de controle da multiplicação. |

### 4.4 Gerenciamento de Clock (PLL)

| Arquivo | Descrição |
| :--- | :--- |
| `PLL/PLL.v` | Módulo IP `ALTPLL` que gera `CLK_SYS` e `CLK_MUL` a partir da entrada de 50 MHz. |
| `PLL/PLL.qip` | Arquivo de inclusão do IP no projeto Quartus. |
| `PLL/PLL.ppf` | Arquivo de definição de pinos e parâmetros do componente PLL. |

---

## 5. Estrutura do Repositório

```text
eltd05a_t2/
├── Multiplicador/
│   ├── ACC.v / ACC_TB.v
│   ├── Adder.v / Adder_TB.v
│   ├── CONTROL.v / CONTROL_TB.v
│   ├── Counter.v / Counter_TB.v
│   ├── Multiplicador.v / Multiplicador_TB.v
│   └── resultados_acc.txt                  # Registro de verificação do acumulador
├── PLL/
│   ├── PLL.v
│   ├── PLL.qip
│   └── PLL.ppf
├── simulation/
│   └── modelsim/
│       ├── risc_run_msim_gate_verilog.do   # Script de simulação gate-level
│       ├── risc_TB_output.txt              # Saída capturada do testbench principal
│       ├── msim_transcript                 # Log de execução do ModelSim
│       ├── modelsim.ini                    # Configurações do simulador
│       ├── risc.sft                        # Tabela de arquivos de temporização
│       ├── risc_modelsim.xrf               # Referência cruzada de sinais
│       ├── risc.vo / risc_v.sdo            # Netlist gate-level e atrasos SDF padrão
│       ├── risc_7_1200mv_85c_slow.vo       # Netlist canto Slow (1200 mV, 85 °C)
│       ├── risc_7_1200mv_85c_v_slow.sdo    # Anotação SDF canto Slow (1200 mV, 85 °C)
│       ├── risc_7_1200mv_85c_v_slow.sdo_typ.csd
│       ├── risc_7_1200mv_0c_slow.vo        # Netlist canto Slow (1200 mV, 0 °C)
│       ├── risc_7_1200mv_0c_v_slow.sdo     # Anotação SDF canto Slow (1200 mV, 0 °C)
│       ├── risc_min_1200mv_0c_fast.vo      # Netlist canto Fast (1200 mV, 0 °C)
│       └── risc_min_1200mv_0c_v_fast.sdo   # Anotação SDF canto Fast (1200 mV, 0 °C)
├── .gitignore
├── Code.hex / Code.ver                     # Imagem da memória de instruções
├── Data.hex / Data.ver                     # Imagem da memória de dados
├── InstMem.qip / datamemory.qip            # Inclusão dos IPs de memória
├── risc.qpf                                # Arquivo de projeto Quartus
├── risc.qsf                                # Configurações, dispositivo e arquivos do projeto
├── risc.qws                                # Configurações de área de trabalho do Quartus
├── risc.sdc                                # Restrições de temporização (SDC)
├── risc_nativelink_simulation.rpt          # Relatório de integração NativeLink
├── *.v                                     # Módulos Verilog do processador
└── *_TB.v                                  # Testbenches unitários e de integração
```

---

## 6. Pré-requisitos e Restrições de Ambiente

* **Intel/Altera Quartus** com suporte à família **Cyclone IV GX**, **TimeQuest Timing Analyzer** e integração **NativeLink**.
* **ModelSim / ModelSim-Altera** para compilação e simulação temporal *gate-level* com anotação SDF.
* **Família Cyclone IV GX:** Adotada por disponibilizar os modelos de células padrão e arquivos de atraso SDF necessários para simulação pós-síntese no ModelSim.

---

## 7. Síntese e Análise Temporal no Quartus

1. Abrir `risc.qpf` no Intel/Altera Quartus.
2. Conferir em `risc.qsf` o dispositivo da família Cyclone IV GX e a vinculação dos IPs (`InstMem.qip`, `datamemory.qip`, `PLL/PLL.qip`).
3. Verificar as restrições de relógio em `risc.sdc`.
4. Executar o fluxo completo (*Processing > Start Compilation*), englobando síntese, *Fitter*, *Assembler*, *TimeQuest Timing Analyzer* e *EDA Netlist Writer*.
5. Consultar no *TimeQuest* as frequências máximas de cada domínio (`CLK_SYS` e `CLK_MUL`) e confirmar que a razão configurada na `ALTPLL` satisfaz $`f_{\mathrm{SYS}} \le f_{\max,\mathrm{total}}`$.
6. Caso `Code.hex` ou `Data.hex` sejam modificados, executar *Update Memory Initialization File* seguido de nova geração de *netlist*/*bitstream*.

---

## 8. Verificação e Simulação no ModelSim

### 8.1 Simulação Pós-Síntese (Gate-Level)

A validação do sistema completo é executada obrigatoriamente em nível de portas (*Gate-Level Timing Simulation*), pois a simulação puramente RTL desconsidera atrasos físicos de roteamento e portas lógicas, além de poder ignorar os arquivos `.hex` de inicialização das BRAMs da FPGA.

O *testbench* principal (`risc_TB.v`) aplica clock de referência fixado em **50 MHz** ($T = 20\text{ ns}$) na entrada da `ALTPLL` e utiliza `$init_signal_spy` sobre nós internos preservados com diretivas de síntese (`(* keep = 1 *)` / `/* synthesis keep = 1 */`) para monitorar os estágios do *pipeline*.

A simulação utiliza os arquivos `.vo` e `.sdo` presentes em `simulation/modelsim/` (**Slow 1200 mV a 85 °C) e pode ser executada:

1. **Via NativeLink (Quartus):** *Tools > Run Simulation Tool > Gate Level Simulation*.

As saídas registradas pelo *testbench* constam em `simulation/modelsim/risc_TB_output.txt` e o histórico da simulação em `simulation/modelsim/msim_transcript`.

### 8.2 Relação de Testbenches

Além da verificação integrada em `risc_TB.v`, cada bloco possui *testbench* dedicado para validação unitária:

| Escopo | Testbench | Módulo Verificado |
| :--- | :--- | :--- |
| Integração | `risc_TB.v` | `risc.v` |
| Núcleo | `pc_TB.v` | `pc.v` |
| Núcleo | `control_TB.v` | `control.v` |
| Núcleo | `alu_TB.v` | `alu.v` |
| Núcleo | `registerfile_TB.v` | `registerfile.v` |
| Núcleo | `register_TB.v` | `register.v` |
| Núcleo | `extend_TB.v` | `extend.v` |
| Núcleo | `mux_TB.v` | `mux.v` |
| Memória | `InstMem_TB.v` | `InstMem.v` |
| Memória | `datamemory_TB.v` | `datamemory.v` |
| Decodificação | `ADDRDecoding_TB.v` | `ADDRDecoding.v` |
| Decodificação | `ADDRDecoding_Prog_TB.v` | `ADDRDecoding_Prog.v` |
| Multiplicador | `Multiplicador/Multiplicador_TB.v` | `Multiplicador/Multiplicador.v` |
| Multiplicador | `Multiplicador/ACC_TB.v` | `Multiplicador/ACC.v` |
| Multiplicador | `Multiplicador/Adder_TB.v` | `Multiplicador/Adder.v` |
| Multiplicador | `Multiplicador/Counter_TB.v` | `Multiplicador/Counter.v` |
| Multiplicador | `Multiplicador/CONTROL_TB.v` | `Multiplicador/CONTROL.v` |

Para executar um teste unitário no ModelSim:

```tcl
vlib work
vlog <modulo>.v <modulo>_TB.v
vsim -c <modulo>_TB
run -all
```

---

## 9. Análise de Desempenho e Considerações Arquiteturais

O cabeçalho do arquivo `risc.v` reúne as respostas específicas desta implementação (incluindo modelo exato da FPGA e frequências obtidas no *TimeQuest*). Os aspectos arquiteturais fundamentais do projeto resumem-se em:

* **Latência e Vazão:** Latência de 5 ciclos de `CLK_SYS` por instrução e vazão (*throughput*) de 1 instrução por ciclo de `CLK_SYS` em regime permanente, desconsiderando penalidades de desvios.
* **Travessia de Domínio de Clock (CDC) e Metaestabilidade:** Como `CLK_SYS` e `CLK_MUL` derivam da mesma `ALTPLL` a partir de uma única fonte de 50 MHz, os domínios são síncronos e correlacionados em fase (*Synchronous Related Clocks*), permitindo análise temporal determinística sem ocorrência de metaestabilidade assíncrona.
* **Gargalo de Velocidade do Multiplicador:** A execução iterativa em $2N + k$ ciclos obriga a redução da frequência global de `CLK_SYS` por um fator de até 34 para concluir a multiplicação em 1 ciclo do estágio EX, limitando a frequência de todas as demais instruções do processador.
* **Alternativas de Aceleração:** O desempenho global pode ser ampliado mediante a substituição do multiplicador *Shift-Add* por blocos DSP dedicados da FPGA ou árvore de Wallace (mantendo latência de 5 ciclos e vazão unitária na frequência plena da ULA), pelo desacoplamento multi-ciclo com inserção de *stalls* apenas durante instruções `MUL`, ou pelo *pipelining* interno do próprio multiplicador.
