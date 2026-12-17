// =============================================================================
// zumbador.v
// Con este modulo controlamos el buzzer: damos un pitido corto al oprimir una
// tecla, uno largo al terminar de servir y pitidos repetidos mientras haya
// una alarma.
//
// TEMA DE CLASE: contadores (temporizadores) y comparadores.
//
// PASIVO = 0: buzzer "activo" (suena solo al darle voltaje). Es el caso
//             normal del DVK601.
// PASIVO = 1: buzzer "pasivo" (necesita una onda cuadrada). Si con 0 solo
//             oimos un "clic", cambiamos este parametro a 1.
// =============================================================================
module zumbador #(
    parameter PASIVO = 0
)(
    input  wire clk,
    input  wire rst,
    input  wire tick_10us,
    input  wire tick_1ms,
    input  wire bip_corto,                // pulso: pitido de 60 ms
    input  wire bip_largo,                // pulso: pitido de 500 ms
    input  wire alarma,                   // nivel: dos pitidos por segundo
    output wire suena                     // 1 = el buzzer debe sonar
);
    reg [9:0] tiempo;                     // ms que faltan del pitido actual
    reg [9:0] fase;                       // 0..999 ms, para el ritmo de la alarma
    reg [4:0] div_tono;
    reg       tono;                       // onda cuadrada de 2 kHz

    // -------------------------------------------------------------------
    // (1) Logica del siguiente valor
    // -------------------------------------------------------------------
    // Temporizador del pitido (cuenta hacia atras). Multiplexor con prioridad:
    // pitido largo > pitido corto (si no esta sonando otro) > descontar 1 ms
    wire       sonando    = (tiempo != 10'd0);
    wire [9:0] tiempo_sig = bip_largo              ? 10'd500 :
                            (bip_corto & ~sonando) ? 10'd60  :
                            (tick_1ms  &  sonando) ? tiempo - 1'b1 : tiempo;

    // Contador de 1 segundo para el ritmo de la alarma
    wire       fin_fase = (fase == 10'd999);
    wire [9:0] fase_sig = ~tick_1ms ? fase : (fin_fase ? 10'd0 : fase + 1'b1);

    // Onda cuadrada: cambia cada 250 us (25 pulsos de 10 us) -> 2 kHz
    wire       fin_tono = (div_tono == 5'd24);
    wire [4:0] div_sig  = ~tick_10us ? div_tono : (fin_tono ? 5'd0 : div_tono + 1'b1);
    wire       tono_sig = tono ^ (tick_10us & fin_tono);      // la invertimos al terminar

    // Registros (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            tiempo <= 0;  fase <= 0;  div_tono <= 0;  tono <= 0;
        end else begin
            tiempo <= tiempo_sig;  fase <= fase_sig;  div_tono <= div_sig;  tono <= tono_sig;
        end
    end

    // -------------------------------------------------------------------
    // (2) Logica de salida
    // -------------------------------------------------------------------
    // Alarma: suena de 0 a 150 ms y de 300 a 450 ms de cada segundo
    wire ritmo  = (fase < 10'd150) | ((fase >= 10'd300) & (fase < 10'd450));
    wire activo = sonando | (alarma & ritmo);
    assign suena = (PASIVO != 0) ? (activo & tono) : activo;
endmodule
