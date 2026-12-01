module registerfile #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 5
)(
    input                       clk,
    input                       reset,
    input                       wr,
    input      [DATA_WIDTH-1:0] dataIn,
    input      [ADDR_WIDTH-1:0] wrAddress,
    input      [ADDR_WIDTH-1:0] rdAddress1,
    input      [ADDR_WIDTH-1:0] rdAddress2,
    output reg [DATA_WIDTH-1:0] dataOut1,
    output reg [DATA_WIDTH-1:0] dataOut2
);
    localparam NUM_REGS = (1 << ADDR_WIDTH);

    reg [DATA_WIDTH-1:0] regs [0:NUM_REGS-1];
    integer i;

    // Escrita sincrona em posedge clk; r0 permanece hard-wired em 0
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (i = 0; i < NUM_REGS; i = i + 1) begin
                regs[i] <= {DATA_WIDTH{1'b0}};
            end
        end else if (wr && (wrAddress != {ADDR_WIDTH{1'b0}})) begin
            regs[wrAddress] <= dataIn;
        end
    end

    // Leitura combinacional da porta 1 com bypass WB -> ID e r0 fixo em 0
    always @(*) begin
        if (rdAddress1 == {ADDR_WIDTH{1'b0}})
            dataOut1 = {DATA_WIDTH{1'b0}};
        else if (wr && (wrAddress == rdAddress1))
            dataOut1 = dataIn;
        else
            dataOut1 = regs[rdAddress1];
    end

    // Leitura combinacional da porta 2 com bypass WB -> ID e r0 fixo em 0
    always @(*) begin
        if (rdAddress2 == {ADDR_WIDTH{1'b0}})
            dataOut2 = {DATA_WIDTH{1'b0}};
        else if (wr && (wrAddress == rdAddress2))
            dataOut2 = dataIn;
        else
            dataOut2 = regs[rdAddress2];
    end

endmodule