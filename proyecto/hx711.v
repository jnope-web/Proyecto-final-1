// =============================================================================
// hx711.v
// Con este modulo leemos el conversor HX711 de la celda de carga (el sensor
// de peso).
//
// TEMA DE CLASE: registro de desplazamiento (entrada serie, salida paralela),
// contador y maquina de estados.
//
// Como vimos que habla el HX711:
//   - Cuando tiene una medida lista, baja su linea DOUT a 0.
//   - Desde la FPGA le enviamos 25 pulsos por la linea SCK.
//   - En cada uno de los primeros 24 pulsos el HX711 entrega un bit del
//     peso, empezando por el mas significativo. El pulso 25 le indica que
//     la proxima medida sea del canal A con ganancia 128.
//   - El resultado es un numero de 24 bits con signo, en complemento a 2.
// El HX711 nos da unas 10 medidas por segundo. En la tarjeta lo alimentamos a 3,3 V
// para que DOUT nunca le mande 5 V a la FPGA.
// =============================================================================
module hx711 (
    input  wire        clk,
    input  wire        rst,
    input  wire        tick_10us,
    input  wire        dout,              // datos que vienen del HX711
    output reg         sck,               // reloj hacia el HX711
    output reg  [23:0] dato,              // ultima medida (complemento a 2)
    output wire        listo              // pulso: hay una medida nueva
);
    // Codificacion de estados
    localparam X_ESPERA = 3'b000,         // espera que DOUT baje
               X_ALTO   = 3'b001,         // SCK = 1
               X_BAJO   = 3'b010,         // SCK = 0
               X_FIN    = 3'b011,         // entrega la medida
               X_PAUSA  = 3'b100;         // descanso de 1 ms

    reg  [2:0]  estado;
    reg  [2:0]  estado_sig;
    reg  [23:0] desplaza;                 // registro de desplazamiento
    reg  [4:0]  pulsos;                   // pulsos enviados (0..25)
    reg  [6:0]  pausa;

    // Sincronizador: dos flip-flops D en cascada para una entrada externa
    reg dout_a, dout_s;
    always @(posedge clk) begin
        dout_a <= dout;
        dout_s <= dout_a;
    end

    wire hay_medida = ~dout_s;            // el HX711 baja DOUT cuando tiene una medida
    wire fin_pulsos = (pulsos == 5'd25);
    wire fin_pausa  = (pausa == 7'd99);

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    //   Estado   Codigo  Condicion                      Siguiente
    //   ESPERA   000     pulso de 10 us y hay medida    ALTO
    //   ALTO     001     pulso de 10 us                 BAJO
    //   BAJO     010     pulso de 10 us y faltan        ALTO
    //                    pulso de 10 us y fueron 25     FIN
    //   FIN      011     siempre                        PAUSA
    //   PAUSA    100     pulso de 10 us y paso 1 ms     ESPERA
    //   (en cualquier otro caso lo dejamos en el mismo estado)
    // -------------------------------------------------------------------
    always @(*) begin
        case (estado)
            X_ESPERA: estado_sig = (tick_10us & hay_medida) ? X_ALTO   : X_ESPERA;
            X_ALTO:   estado_sig =  tick_10us               ? X_BAJO   : X_ALTO;
            X_BAJO:   estado_sig = ~tick_10us               ? X_BAJO   :
                                    fin_pulsos              ? X_FIN    : X_ALTO;
            X_FIN:    estado_sig =                            X_PAUSA;
            X_PAUSA:  estado_sig = (tick_10us & fin_pausa)  ? X_ESPERA : X_PAUSA;
            default:  estado_sig =                            X_ESPERA;
        endcase
    end

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= X_ESPERA;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // (2) Logica de salida (solo depende del estado: Moore)
    // -------------------------------------------------------------------
    assign listo = (estado == X_FIN);

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    wire en_espera = (estado == X_ESPERA);
    // Al terminar cada pulso (flanco de bajada de SCK) leemos un bit;
    // el pulso 25 no trae dato
    wire leer      = (estado == X_ALTO) & tick_10us;

    wire [23:0] desp_sig   = (leer & (pulsos < 5'd24)) ? {desplaza[22:0], dout_s} : desplaza;   // entra por la derecha
    wire [4:0]  pulsos_sig = en_espera ? 5'd0 : (leer ? pulsos + 1'b1 : pulsos);
    wire [6:0]  pausa_sig  = en_espera ? 7'd0 :
                             ((estado == X_PAUSA) & tick_10us) ? pausa + 1'b1 : pausa;
    wire [23:0] dato_sig   = listo ? desplaza : dato;

    // Sacamos SCK por un flip-flop para que llegue limpio al pin (sin pulsos
    // falsos). Vale 1 exactamente mientras el estado es X_ALTO.
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sck <= 1'b0;  desplaza <= 0;  pulsos <= 0;  pausa <= 0;  dato <= 0;
        end else begin
            sck <= (estado_sig == X_ALTO);
            desplaza <= desp_sig;  pulsos <= pulsos_sig;  pausa <= pausa_sig;  dato <= dato_sig;
        end
    end
endmodule
