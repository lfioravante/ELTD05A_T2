# Processador RISC em Verilog — ELTD05A (Trabalho 2)

Este repositório reúne os arquivos-fonte em linguagem de descrição de hardware Verilog, os ambientes de simulação e os artefatos de síntese de um processador de arquitetura RISC desenvolvido no âmbito da disciplina **ELTD05A (Trabalho 2)**. O projeto foi estruturado para síntese lógica, mapeamento em FPGA e análise estática de temporização por meio da suíte **Intel/Altera Quartus**, bem como para verificação funcional (RTL) e pós-síntese (*gate-level*) no simulador **ModelSim**.

---

## Sumário

1. [Visão Geral da Arquitetura](#1-visão-geral-da-arquitetura)
2. [Detalhamento dos Módulos](#2-detalhamento-dos-módulos)
   - [2.1 Núcleo do Processador e Caminho de Dados](#21-núcleo-do-processador-e-caminho-de-dados)
   - [2.2 Memórias e Decodificação de Endereços](#22-memórias-e-decodificação-de-endereços)
   - [2.3 Unidade Multiplicadora Dedicada](#23-unidade-multiplicadora-dedicada)
   - [2.4 Gerenciamento de Clock (PLL)](#24-gerenciamento-de-clock-pll)
3. [Estrutura do Repositório](#3-estrutura-do-repositório)
4. [Pré-requisitos](#4-pré-requisitos)
5. [Fluxo de Compilação e Síntese no Quartus](#5-fluxo-de-compilação-e-síntese-no-quartus)
6. [Verificação e Simulação no ModelSim](#6-verificação-e-simulação-no-modelsim)
   - [6.1 Relação de Testbenches](#61-relação-de-testbenches)
   - [6.2 Simulação Funcional (RTL)](#62-simulação-funcional-rtl)
   - [6.3 Simulação Pós-Síntese (Gate-Level)](#63-simulação-pós-síntese-gate-level)
7. [Artefatos de Saída e Relatórios](#7-artefatos-de-saída-e-relatórios)
8. [Manutenção do Repositório](#8-manutenção-do-repositório)

---

## 1. Visão Geral da Arquitetura

O sistema segue uma organização hierárquica centralizada no módulo de topo `risc.v`, responsável pela interconexão entre o caminho de dados (*datapath*), a unidade de controle, os subsistemas de memória, a unidade multiplicadora dedicada e o bloco de geração de *clock* (*Phase-Locked Loop*).

Os blocos de memória de instruções e de dados são instanciados como componentes IP configurados via arquivos `.qip` (sintetizados sobre primitivas `altsyncram`), enquanto o condicionamento do sinal de *clock* utiliza a megafunção `altpll`. A verificação do projeto abrange testes unitários independentes para cada módulo e um teste de integração completo para o processador.

---

## 2. Detalhamento dos Módulos

### 2.1 Núcleo do Processador e Caminho de Dados

| Arquivo | Módulo / Componente | Descrição |
| :--- | :--- | :--- |
| `risc.v` | Módulo *top-level* | Integra todos os blocos funcionais, barramentos internos, memórias, unidade multiplicadora e PLL. |
| `pc.v` | Contador de Programa | Mantém e atualiza o endereço da instrução em execução (*Program Counter*). |
| `control.v` | Unidade de Controle | Decodifica as instruções e gera os sinais de controle para o caminho de dados e para as memórias. |
| `alu.v` | Unidade Lógica e Aritmética | Executa operações lógicas e aritméticas sobre os operandos provenientes do banco de registradores ou imediatos. |
| `registerfile.v` | Banco de Registradores | Armazena os registradores de propósito geral acessíveis durante a execução das instruções. |
| `register.v` | Registrador Auxiliar | Implementa o elemento de armazenamento síncrono utilizado no caminho de dados. |
| `extend.v` | Extensor de Sinal | Realiza a adequação da largura de bits de valores imediatos provenientes da instrução. |
| `mux.v` | Multiplexador | Realiza o roteamento e a seleção de sinais entre diferentes caminhos de dados e controle. |

### 2.2 Memórias e Decodificação de Endereços

| Arquivo | Função |
| :--- | :--- |
| `InstMem.v` / `InstMem.qip` | Memória de instruções configurada como bloco IP do Quartus. |
| `datamemory.v` / `datamemory.qip` | Memória de dados configurada como bloco IP do Quartus. |
| `ADDRDecoding_Prog.v` | Lógica de decodificação de endereços associada ao espaço de memória de programa. |
| `ADDRDecoding.v` | Lógica de decodificação de endereços associada ao espaço de memória de dados. |
| `Code.hex` / `Code.ver` | Arquivos de inicialização da memória de instruções (formatos hexadecimal e Verilog). |
| `Data.hex` / `Data.ver` | Arquivos de inicialização da memória de dados (formatos hexadecimal e Verilog). |

### 2.3 Unidade Multiplicadora Dedicada

Localizada no diretório `Multiplicador/`, esta unidade implementa a multiplicação em hardware por meio de arquitetura sequencial composta por caminho de dados e máquina de estados própria:

| Arquivo | Função |
| :--- | :--- |
| `Multiplicador/Multiplicador.v` | Módulo *top-level* do multiplicador, integrando acumulador, somador, contador e controle. |
| `Multiplicador/ACC.v` | Acumulador responsável pelo armazenamento e deslocamento dos produtos parciais. |
| `Multiplicador/Adder.v` | Somador utilizado no cálculo iterativo das parcelas da multiplicação. |
| `Multiplicador/Counter.v` | Contador de ciclos que controla o número de iterações da operação. |
| `Multiplicador/CONTROL.v` | Unidade de controle responsável pela coordenação dos sinais de carga, deslocamento e término. |

### 2.4 Gerenciamento de Clock (PLL)

Localizado no diretório `PLL/`, o subsistema de *clock* utiliza o IP `altpll` do Quartus para geração e sincronização de sinais de relógio do processador:

| Arquivo | Função |
| :--- | :--- |
| `PLL/PLL.v` | Descrição Verilog gerada para o bloco *Phase-Locked Loop*. |
| `PLL/PLL.qip` | Arquivo de inclusão do IP no projeto Quartus. |
| `PLL/PLL.ppf` | Arquivo de definição de pinos e parâmetros do componente PLL. |

---

## 3. Estrutura do Repositório

```text
ELTD05A_T2/
├── Multiplicador/
│   ├── ACC.v / ACC_TB.v
│   ├── Adder.v / Adder_TB.v
│   ├── CONTROL.v / CONTROL_TB.v
│   ├── Counter.v / Counter_TB.v
│   ├── Multiplicador.v / Multiplicador_TB.v
│   ├── resultados_acc.txt                  # Registro de saída da verificação do acumulador
│   └── work/                               # Biblioteca compilada do ModelSim para o multiplicador
├── PLL/
│   ├── PLL.v                               # Módulo IP altpll
│   ├── PLL.qip
│   └── PLL.ppf
├── output_files/
│   ├── risc.sof                            # Bitstream para gravação na FPGA
│   ├── risc.map.rpt / risc.map.summary     # Relatórios de análise e síntese
│   ├── risc.fit.rpt / risc.fit.summary     # Relatórios de posicionamento e roteamento (Fitter)
│   ├── risc.sta.rpt / risc.sta.summary     # Relatórios de análise estática de temporização (STA)
│   ├── risc.asm.rpt                        # Relatório do Assembler
│   ├── risc.eda.rpt                        # Relatório de geração de netlists EDA
│   ├── risc.flow.rpt                       # Resumo completo do fluxo de compilação
│   ├── risc.mif_update.rpt                 # Relatório de atualização de memória (.mif/.hex)
│   └── risc.pin                            # Mapeamento final de pinos da FPGA
├── simulation/
│   └── modelsim/
│       ├── risc_run_msim_gate_verilog.do   # Script automatizado de simulação gate-level
│       ├── risc_TB_output.txt              # Saída textual capturada do testbench principal
│       ├── msim_transcript                 # Histórico de comandos e logs do ModelSim
│       ├── modelsim.ini                    # Configurações do simulador
│       ├── risc.vo / risc_v.sdo            # Netlist Verilog pós-síntese e arquivo de atrasos padrão
│       ├── risc_7_1200mv_85c_slow.vo       # Netlist para canto de processo Slow (1200 mV, 85 °C)
│       ├── risc_7_1200mv_85c_v_slow.sdo    # Anotação SDF para canto Slow (1200 mV, 85 °C)
│       ├── risc_7_1200mv_0c_slow.vo        # Netlist para canto de processo Slow (1200 mV, 0 °C)
│       ├── risc_7_1200mv_0c_v_slow.sdo     # Anotação SDF para canto Slow (1200 mV, 0 °C)
│       ├── risc_min_1200mv_0c_fast.vo      # Netlist para canto Fast (1200 mV, 0 °C)
│       ├── risc_min_1200mv_0c_v_fast.sdo   # Anotação SDF para canto Fast (1200 mV, 0 °C)
│       └── gate_work/                      # Biblioteca compilada para simulação gate-level
├── db/                                     # Banco de dados interno de compilação do Quartus
├── incremental_db/                         # Cache de compilação incremental do Quartus
├── greybox_tmp/                            # Arquivos temporários de síntese de IPs
├── work/                                   # Biblioteca compilada de simulação na raiz
├── Code.hex / Code.ver                     # Imagem da memória de instruções
├── Data.hex / Data.ver                     # Imagem da memória de dados
├── risc.qpf                                # Arquivo de projeto do Quartus
├── risc.qsf                                # Configurações, atribuições e lista de arquivos do projeto
├── risc.sdc                                # Restrições de temporização (Synopsys Design Constraints)
├── risc_nativelink_simulation.rpt          # Relatório de integração NativeLink com o ModelSim
├── *.v                                     # Módulos Verilog do processador
└── *_TB.v                                  # Testbenches unitários e de integração
```

---

## 4. Pré-requisitos

Para compilar, sintetizar, analisar temporização e simular este projeto, são necessárias as seguintes ferramentas:

* **Intel/Altera Quartus** (com suporte à família de FPGA configurada em `risc.qsf`, TimeQuest Timing Analyzer e NativeLink).
* **ModelSim / ModelSim-Altera** (para compilação e execução das simulações em Verilog nos níveis RTL e *gate-level*).

---

## 5. Fluxo de Compilação e Síntese no Quartus

1. Abrir o arquivo `risc.qpf` no software Intel/Altera Quartus.
2. Conferir a inclusão dos arquivos-fonte, dos IPs (`InstMem.qip`, `datamemory.qip`, `PLL/PLL.qip`) e das atribuições de dispositivo em `risc.qsf`.
3. Verificar as restrições temporais definidas em `risc.sdc`.
4. Executar o fluxo completo de compilação (*Processing > Start Compilation*), composto pelas etapas de *Analysis & Synthesis*, *Fitter (Place & Route)*, *Assembler*, *Timing Analyzer* e *EDA Netlist Writer*.
5. Caso os arquivos `Code.hex` ou `Data.hex` sejam alterados após uma compilação prévia, executar a atualização da imagem de memória (*Update Memory Initialization File*) seguida de uma nova execução do *Assembler* para regenerar o arquivo `output_files/risc.sof`.

---

## 6. Verificação e Simulação no ModelSim

### 6.1 Relação de Testbenches

O repositório disponibiliza *testbenches* individuais para validação isolada de cada bloco e um *testbench* global para verificação do processador integrado:

| Escopo | Arquivo de Testbench | Alvo Verificado |
| :--- | :--- | :--- |
| Integração | `risc_TB.v` | Sistema completo (`risc.v`) |
| Núcleo | `pc_TB.v` | Contador de programa (`pc.v`) |
| Núcleo | `control_TB.v` | Unidade de controle (`control.v`) |
| Núcleo | `alu_TB.v` | Unidade Lógica e Aritmética (`alu.v`) |
| Núcleo | `registerfile_TB.v` | Banco de registradores (`registerfile.v`) |
| Núcleo | `register_TB.v` | Registrador auxiliar (`register.v`) |
| Núcleo | `extend_TB.v` | Extensor de sinal (`extend.v`) |
| Núcleo | `mux_TB.v` | Multiplexador (`mux.v`) |
| Memória | `InstMem_TB.v` | Memória de instruções (`InstMem.v`) |
| Memória | `datamemory_TB.v` | Memória de dados (`datamemory.v`) |
| Decodificação | `ADDRDecoding_TB.v` | Decodificador de endereços de dados (`ADDRDecoding.v`) |
| Decodificação | `ADDRDecoding_Prog_TB.v` | Decodificador de endereços de programa (`ADDRDecoding_Prog.v`) |
| Multiplicador | `Multiplicador/Multiplicador_TB.v` | Unidade multiplicadora completa (`Multiplicador.v`) |
| Multiplicador | `Multiplicador/ACC_TB.v` | Acumulador (`ACC.v`) |
| Multiplicador | `Multiplicador/Adder_TB.v` | Somador (`Adder.v`) |
| Multiplicador | `Multiplicador/Counter_TB.v` | Contador (`Counter.v`) |
| Multiplicador | `Multiplicador/CONTROL_TB.v` | Controle do multiplicador (`CONTROL.v`) |

### 6.2 Simulação Funcional (RTL)

Para executar simulações unitárias ou de integração no nível RTL diretamente pelo terminal do ModelSim (na raiz do projeto ou no diretório `Multiplicador/`):

```tcl
vlib work
vlog *.v
vsim -c <nome_do_testbench>
run -all
```

Para inspeção gráfica das formas de onda, omitir a opção `-c`, adicionar os sinais desejados à janela *Wave* (`add wave -r /*`) e executar o comando `run -all`. Os resultados da verificação do acumulador da unidade multiplicadora podem ser conferidos em `Multiplicador/resultados_acc.txt`.

### 6.3 Simulação Pós-Síntese (Gate-Level)

A simulação *gate-level* valida o comportamento do circuito sintetizado considerando os atrasos reais de propagação extraídos pelo Quartus (`.vo` e `.sdo`) nos cantos de operação **Slow 1200 mV (85 °C e 0 °C)** e **Fast 1200 mV (0 °C)**.

A execução pode ser realizada de duas formas:

1. **Via NativeLink (Quartus):** acionar *Tools > Run Simulation Tool > Gate Level Simulation* a partir do projeto `risc.qpf`.
2. **Diretamente no ModelSim:** navegar até `simulation/modelsim/` e executar o script gerado pelo EDA Netlist Writer:

```tcl
cd simulation/modelsim
do risc_run_msim_gate_verilog.do
```

As saídas registradas pelo *testbench* de topo encontram-se gravadas em `simulation/modelsim/risc_TB_output.txt`, e o registro da sessão do simulador em `simulation/modelsim/msim_transcript`.

---

## 7. Artefatos de Saída e Relatórios

Os principais resultados de síntese, utilização de recursos lógicos, roteamento e análise temporal estão organizados em `output_files/`:

| Arquivo | Finalidade |
| :--- | :--- |
| `output_files/risc.map.summary` / `risc.map.rpt` | Resumo e detalhamento de recursos sintetizados (elementos lógicos, registradores e bits de memória). |
| `output_files/risc.fit.summary` / `risc.fit.rpt` | Estatísticas de alocação física (*place and route*), uso de PLL e pinos na FPGA. |
| `output_files/risc.sta.summary` / `risc.sta.rpt` | Resultados de frequência máxima ($F_{max}$), *setup/hold slack* e análise de caminhos críticos. |
| `output_files/risc.pin` | Tabela completa de atribuição e direção dos pinos do dispositivo. |
| `output_files/risc.sof` | Arquivo de configuração SRAM para programação direta da FPGA via Quartus Programmer. |

---

## 8. Manutenção do Repositório

O repositório mantém atualmente diretórios de compilação (`db/`, `incremental_db/`, `greybox_tmp/`, `work/`, `simulation/modelsim/gate_work/`), arquivos temporários de simulação (`*.wlf`, `wlft*`, `tcl_stacktrace.txt`) e arquivos de backup (`*.bak`, `*.bak*`). Para futuras revisões e controle de versão mais enxuto, recomenda-se adicionar os seguintes padrões a um arquivo `.gitignore`:

```gitignore
# Artefatos de compilação do Quartus
db/
incremental_db/
greybox_tmp/
.qsys_edit/
output_files/

# Artefatos temporários e bibliotecas do ModelSim
work/
Multiplicador/work/
simulation/modelsim/gate_work/
*.wlf
wlft*
tcl_stacktrace.txt

# Arquivos de backup
*.bak
*.bak*
```
