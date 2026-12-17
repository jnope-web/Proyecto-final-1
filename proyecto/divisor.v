// =============================================================================
// divisor.v
// Con este modulo dividimos dos numeros binarios sin signo:
// cociente = dividendo / divisor.
//
// TEMA DE CLASE: division binaria, restas, corrimientos, registro de
// desplazamiento y maquina de estados (Moore).
//
// Hicimos la division larga que hacemos a mano, pero en binario:
//   1. "Bajamos" un bit del dividendo (corrimiento a la izquierda).
//   2. Preguntamos: el divisor cabe en lo que llevamos? (comparador)
//   3. Si cabe, restamos y anotamos un 1 en el cociente. Si no, anotamos 0.
//   4. Repetimos una vez por cada bit del dividendo (N veces).
//
// Uso: ponemos dividendo y divisor_in, damos un pulso en 'inicio' y
// esperamos el pulso 'listo'. Tarda N+1 ciclos de reloj.
//
// Maquina de estados:   REPOSO = 00 -> OPERA = 01 -> FIN = 10 -> REPOSO
//   Entradas: I = inicio, U = ultimo paso (cuenta == 1)
//
//   S1 S0  I U | S1' S0'          (1) S1' = S0.U
//   0  0   0 x |  0   0               S0' = ~S1.~S0.I + S0.~U
//   0  0   1 x |  0   1
//   0  1   x 0 |  0   1           (2) listo = S1
//   0  1   x 1 |  1   0
//   1  0   x x |  0   0
// =============================================================================
module divisor #(
    parameter N = 24                      // numero de bits de los operandos
)(
    input  wire         clk,
    input  wire         rst,
    input  wire         inicio,           // pulso: empezar una division
    input  wire [N-1:0] dividendo,
    input  wire [N-1:0] divisor_in,
    output wire [N-1:0] cociente,         // valido cuando 'listo' vale 1
    output wire [N-1:0] residuo,
    output wire         listo             // pulso: el resultado ya esta
);
    // Codificacion de estados
    localparam D_REPOSO = 2'b00,
               D_OPERA  = 2'b01,
               D_FIN    = 2'b10;
    localparam [5:0] PASOS = N;

    reg  [1:0]   estado;                  // estado[1] = S1, estado[0] = S0
    wire [1:0]   estado_sig;
    reg  [N-1:0] reg_divisor;             // copia del divisor
    reg  [N-1:0] reg_coc;                 // dividendo que vamos volviendo cociente
    reg  [N:0]   reg_resto;               // residuo parcial (un bit extra)
    reg  [5:0]   cuenta;                  // cuantos bits faltan

    wire ultimo = (cuenta == 6'd1);

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    // -------------------------------------------------------------------
    assign estado_sig[1] = estado[0] & ultimo;
    assign estado_sig[0] = (~estado[1] & ~estado[0] & inicio) | (estado[0] & ~ultimo);

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= D_REPOSO;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // (2) Logica de salida
    // -------------------------------------------------------------------
    // Al llegar a FIN los registros de trabajo ya tienen el resultado
    assign listo    = estado[1];
    assign cociente = reg_coc;
    assign residuo  = reg_resto[N-1:0];

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    wire cargar = ~estado[1] & ~estado[0] & inicio;   // en REPOSO llega 'inicio'
    wire operar = estado[0];                          // en OPERA: un bit por ciclo

    // Paso 1: bajamos un bit. Juntamos el residuo con el bit mas alto que queda.
    wire [N:0] bajado = {reg_resto[N-1:0], reg_coc[N-1]};
    // Paso 2: el divisor cabe?
    wire       cabe   = (bajado >= {1'b0, reg_divisor});
    // Paso 3: la resta (solo la usamos si cabe)
    wire [N:0] resta  = bajado - {1'b0, reg_divisor};

    // Siguiente valor de cada registro (multiplexores: cargar / operar / quedarse)
    wire [N-1:0] divisor_sig = cargar ? divisor_in : reg_divisor;
    wire [N-1:0] coc_sig     = cargar ? dividendo  :
                               operar ? {reg_coc[N-2:0], cabe} : reg_coc;   // entra el bit del cociente
    wire [N:0]   resto_sig   = cargar ? {(N+1){1'b0}} :
                               operar ? (cabe ? resta : bajado) : reg_resto;
    wire [5:0]   cuenta_sig  = cargar ? PASOS :
                               operar ? cuenta - 1'b1 : cuenta;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            reg_divisor <= 0;  reg_coc <= 0;  reg_resto <= 0;  cuenta <= 0;
        end else begin
            reg_divisor <= divisor_sig;  reg_coc <= coc_sig;  reg_resto <= resto_sig;  cuenta <= cuenta_sig;
        end
    end
endmodule
