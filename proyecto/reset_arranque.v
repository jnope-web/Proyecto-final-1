// =============================================================================
// reset_arranque.v
// Aqui generamos la senal de reinicio (rst) para todo el sistema:
//   - al encender la tarjeta, mantenemos rst = 1 unos 20 ms;
//   - tambien mientras oprimimos el boton RESET de la tarjeta (da 0 al oprimirlo).
//
// TEMA DE CLASE: contador, flip-flops D en cascada (sincronizador).
//
// En todo el proyecto usamos REINICIO ASINCRONO:
//     always @(posedge clk or posedge rst)  if (rst) ... else ...
// es decir, los registros se borran en el instante en que rst sube, sin
// esperar al reloj. Vimos que el riesgo del reinicio asincrono esta al
// SOLTARLO: si rst bajara justo en un flanco de reloj, unos flip-flops
// saldrian del reinicio en ese ciclo y otros en el siguiente. Para evitarlo
// sacamos rst de un flip-flop de este modulo: sube y baja siempre en un
// flanco de reloj, nunca a mitad de ciclo. En clase lo vimos como "reinicio
// asincrono con liberacion sincrona".
// =============================================================================
module reset_arranque #(
    parameter BITS = 20                   // 2^20 ciclos de 20 ns = 21 ms
)(
    input  wire clk,
    input  wire boton_n,                  // boton RESET: 0 = oprimido
    output reg  rst
);
    reg [1:0]    sinc;                    // sincronizador del boton (2 flip-flops D)
    reg [BITS:0] cuenta;

    // Valores al encender (la FPGA arranca con sus flip-flops en estos valores)
    initial begin
        sinc   = 2'b00;
        cuenta = 0;
        rst    = 1'b1;
    end

    // (1) Logica del siguiente valor
    wire            oprimido   = ~sinc[1];               // boton oprimido (ya sincronizado)
    wire            termino    = cuenta[BITS];           // el bit mas alto llego a 1
    wire [BITS:0]   cuenta_sig = oprimido ? {(BITS+1){1'b0}} :   // oprimido: volver a contar
                                 termino  ? cuenta            :   // ya termino: quedarse
                                            cuenta + 1'b1;        // si no: seguir contando

    // Registros (este modulo no tiene reinicio: es el que lo produce)
    always @(posedge clk) begin
        sinc   <= {sinc[0], boton_n};
        cuenta <= cuenta_sig;
        rst    <= ~termino;               // (2) salida: rst = 1 mientras cuenta
    end
endmodule
