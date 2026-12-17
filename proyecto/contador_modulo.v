// =============================================================================
// contador_modulo.v
// Hicimos un contador sincrono de un digito: cuenta de 0 a MODULO-1 y
// vuelve a 0. Con MODULO = 10 es el "contador de decadas" que vimos en clase.
//
// TEMA DE CLASE: contadores sincronos, contador de decadas, acarreo para
// encadenar contadores.
//
//   habilita : el contador avanza solo en los ciclos en que vale 1
//   cargar   : pone en el contador el numero 'valor' (para ajustar la hora)
//   acarreo  : vale 1 cuando el contador esta en su ultimo numero y va a
//              volver a 0; lo conectamos a 'habilita' del contador siguiente
// =============================================================================
module contador_modulo #(
    parameter MODULO = 10
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       habilita,
    input  wire       cargar,
    input  wire [3:0] valor,
    output reg  [3:0] q,
    output wire       acarreo
);
    // (1) Logica del siguiente valor
    wire       ultimo = (q == MODULO - 1);
    wire [3:0] q_mas1 = ultimo ? 4'd0 : q + 1'b1;          // contar con vuelta a 0
    wire [3:0] q_sig  = cargar   ? valor  :                  // multiplexor con prioridad:
                        habilita ? q_mas1 : q;               // cargar > contar > quedarse

    // Registro (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) q <= 4'd0;
        else     q <= q_sig;
    end

    // (2) Logica de salida
    assign acarreo = habilita & ultimo;
endmodule
