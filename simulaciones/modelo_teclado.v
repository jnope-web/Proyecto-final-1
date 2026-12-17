// Modelo de simulacion del teclado 4x4: unimos la fila 'tf' con la columna
// 'tc' mientras 'oprimida' vale 1, como si oprimieramos esa tecla.
`timescale 1ns/1ps
module modelo_teclado (
    input  wire       oprimida,
    input  wire [1:0] tf,
    input  wire [1:0] tc,
    input  wire [3:0] col,
    output wire [3:0] fila
);
    wire col_sel = col[tc];
    wire une     = oprimida && (col_sel === 1'b0);
    assign fila[0] = (une && tf == 2'd0) ? 1'b0 : 1'b1;
    assign fila[1] = (une && tf == 2'd1) ? 1'b0 : 1'b1;
    assign fila[2] = (une && tf == 2'd2) ? 1'b0 : 1'b1;
    assign fila[3] = (une && tf == 2'd3) ? 1'b0 : 1'b1;
endmodule
