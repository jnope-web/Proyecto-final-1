// =============================================================================
// servo_giro.v
// Con este modulo movemos la compuerta usando un servo de GIRO CONTINUO
// (MG996R 360). Al probarlo vimos que este servo no se queda en un angulo:
// el ancho del pulso fija la velocidad.
//   pulso = CENTRO        -> detenido
//   pulso = CENTRO + VEL  -> gira hacia "abrir"
//   pulso = CENTRO - VEL  -> gira hacia "cerrar"
// Para llevar la compuerta de cerrada a abierta lo hacemos girar T_MS
// milisegundos y lo detenemos; para cerrarla lo giramos el mismo tiempo hacia
// el otro lado. Medimos los valores con nuestra prueba servo360
// (T = 1300 ms, V = 40, C = 150).
//
// Entrada 'abrir': 1 = la compuerta debe estar abierta, 0 = cerrada.
// Al encender suponemos la compuerta CERRADA (la dejamos asi a mano).
//
// TEMA DE CLASE: maquina de estados de Moore (4 estados, codigo Gray),
// temporizador descendente y PWM (contador + comparador).
// =============================================================================
module servo_giro #(
    parameter CENTRO = 150,               // x10 us: pulso con el servo detenido
    parameter VEL    = 40,                // x10 us: cuanto se aleja del centro al girar
    parameter T_MS   = 1300               // ms de giro para pasar de cerrada a abierta
)(
    input  wire clk,
    input  wire rst,
    input  wire tick_10us,
    input  wire tick_1ms,
    input  wire abrir,                    // posicion pedida
    output reg  pwm,                      // senal al servo
    output wire girando                   // 1 mientras la compuerta se mueve
);
    // Codificacion de estados (codigo Gray: de uno al siguiente cambia un bit)
    localparam S_CERRADA  = 2'b00,
               S_ABRIENDO = 2'b01,
               S_ABIERTA  = 2'b11,
               S_CERRANDO = 2'b10;

    reg  [1:0]  estado;
    reg  [1:0]  estado_sig;
    reg  [11:0] resta;                    // ms que faltan de giro
    reg  [10:0] cuenta;                   // 0..1999 pasos de 10 us = 20 ms

    wire fin = tick_1ms & (resta == 12'd1);

    // (1) Logica de transicion: una linea por estado
    always @(*) begin
        case (estado)
            S_CERRADA:  estado_sig =  abrir ? S_ABRIENDO : S_CERRADA;
            S_ABRIENDO: estado_sig =  fin   ? S_ABIERTA  : S_ABRIENDO;
            S_ABIERTA:  estado_sig = ~abrir ? S_CERRANDO : S_ABIERTA;
            default:    estado_sig =  fin   ? S_CERRADA  : S_CERRANDO;   // S_CERRANDO
        endcase
    end

    // Temporizador: lo cargamos al empezar a girar y baja 1 cada milisegundo
    wire        arranca    = ((estado == S_CERRADA) & abrir) | ((estado == S_ABIERTA) & ~abrir);
    assign      girando    = (estado == S_ABRIENDO) | (estado == S_CERRANDO);
    wire [11:0] resta_sig  = arranca ? T_MS[11:0] : ((girando & tick_1ms) ? resta - 1'b1 : resta);
    wire [10:0] cuenta_sig = ~tick_10us ? cuenta : ((cuenta == 11'd1999) ? 11'd0 : cuenta + 1'b1);

    // (2) Salida de Moore: ancho del pulso segun el estado
    wire [7:0] ancho = (estado == S_ABRIENDO) ? CENTRO[7:0] + VEL[7:0] :
                       (estado == S_CERRANDO) ? CENTRO[7:0] - VEL[7:0] : CENTRO[7:0];

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            estado <= S_CERRADA;  resta <= 12'd0;  cuenta <= 11'd0;  pwm <= 1'b0;
        end else begin
            estado <= estado_sig;
            resta  <= resta_sig;
            cuenta <= cuenta_sig;
            pwm    <= (cuenta < {3'b000, ancho});          // comparador: PWM
        end
    end
endmodule
