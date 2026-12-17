// =============================================================================
// multiplicador.v
// Con este modulo multiplicamos dos numeros binarios sin signo: producto = a * b.
//
// TEMA DE CLASE: multiplicacion binaria (sumas y corrimientos), acumulador,
// registros de desplazamiento y maquina de estados (Moore).
//
// Hicimos la multiplicacion que hacemos a mano, pero en binario:
//   - Miramos el bit de menor peso del multiplicador (b).
//   - Si es 1, sumamos el multiplicando (a) al acumulador.
//   - Corremos 'a' una posicion a la izquierda (vale el doble) y 'b' una
//     posicion a la derecha (para mirar el siguiente bit).
//   - Repetimos una vez por cada bit (N veces).
//
// Uso: ponemos a y b, damos un pulso en 'inicio' y esperamos el pulso 'listo'.
//
// Maquina de estados (igual a la del divisor):
//   REPOSO = 00 -> OPERA = 01 -> FIN = 10 -> REPOSO
//   Entradas: I = inicio, U = ultimo paso (cuenta == 1)
//   (1) S1' = S0.U          S0' = ~S1.~S0.I + S0.~U
//   (2) listo = S1
// =============================================================================
module multiplicador #(
    parameter N = 16                        // bits de cada operando
)(
    input  wire           clk,
    input  wire           rst,
    input  wire           inicio,
    input  wire [N-1:0]   a,                // multiplicando
    input  wire [N-1:0]   b,                // multiplicador
    output wire [2*N-1:0] producto,         // valido cuando 'listo' vale 1
    output wire           listo
);
    // Codificacion de estados
    localparam M_REPOSO = 2'b00,
               M_OPERA  = 2'b01,
               M_FIN    = 2'b10;
    localparam [5:0] PASOS = N;

    reg  [1:0]     estado;
    wire [1:0]     estado_sig;
    reg  [2*N-1:0] reg_a;                   // multiplicando (lo corremos a la izquierda)
    reg  [N-1:0]   reg_b;                   // multiplicador (lo corremos a la derecha)
    reg  [2*N-1:0] acumulador;              // suma parcial
    reg  [5:0]     cuenta;

    wire ultimo = (cuenta == 6'd1);

    // (1) Logica de transicion de estados
    assign estado_sig[1] = estado[0] & ultimo;
    assign estado_sig[0] = (~estado[1] & ~estado[0] & inicio) | (estado[0] & ~ultimo);

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= M_REPOSO;
        else     estado <= estado_sig;
    end

    // (2) Logica de salida: al llegar a FIN el acumulador ya tiene el producto
    assign listo    = estado[1];
    assign producto = acumulador;

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    wire cargar = ~estado[1] & ~estado[0] & inicio;
    wire operar = estado[0];

    wire [2*N-1:0] a_sig   = cargar ? {{N{1'b0}}, a} :
                             operar ? {reg_a[2*N-2:0], 1'b0} : reg_a;     // corrimiento a la izquierda
    wire [N-1:0]   b_sig   = cargar ? b :
                             operar ? {1'b0, reg_b[N-1:1]} : reg_b;       // corrimiento a la derecha
    wire [2*N-1:0] acu_sig = cargar ? {(2*N){1'b0}} :
                             (operar & reg_b[0]) ? acumulador + reg_a : acumulador;   // sumar si el bit es 1
    wire [5:0]     cue_sig = cargar ? PASOS :
                             operar ? cuenta - 1'b1 : cuenta;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            reg_a <= 0;  reg_b <= 0;  acumulador <= 0;  cuenta <= 0;
        end else begin
            reg_a <= a_sig;  reg_b <= b_sig;  acumulador <= acu_sig;  cuenta <= cue_sig;
        end
    end
endmodule
