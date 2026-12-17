// =============================================================================
// control_dispensador.v
// NUESTRA MAQUINA DE ESTADOS PRINCIPAL: con ella servimos una porcion de comida.
//
// TEMA DE CLASE: maquina de estados finitos tipo Moore (la compuerta solo
// depende del estado), temporizador (contador), comparadores y sumador.
//
// Secuencia que disenamos:
//   REPOSO    : compuerta cerrada, esperamos la orden.
//   MEDIR     : pesamos el plato antes de abrir (promedio de 4 medidas).
//   ABRIR     : abrimos la compuerta y anotamos el peso de partida.
//   LLENANDO  : compuerta abierta; vigilamos el peso medida a medida.
//               Si dejan de llegar medidas durante 1 s, cerramos (resultado 5).
//   ASENTAR   : compuerta cerrada; esperamos a que la comida deje de caer.
//   VERIFICAR : comparamos el peso que quedo con la meta; si falta, reintentamos.
//   FIN       : anotamos el resultado y volvemos a REPOSO.
//
// Meta de peso:
//   comida programada : meta = porcion          (completamos lo que falte)
//   boton "servir ya" : meta = peso actual + porcion (la tecla D agrega una porcion)
//
// En nucleo.v ajustamos los tiempos al servo de giro
// continuo (tarda 1,3 s en abrir o cerrar): T_SIN_FLUJO_MS = 9300,
// T_ASENTAR_MS = 2800 y MAX_REINTENTOS = 2. Con 5 reintentos vimos en la
// tarjeta que la compuerta abria y cerraba muchas veces seguidas.
//
// Resultados:  1 = servido            2 = el plato ya tenia la porcion
//              3 = tolva vacia        4 = incompleto (se acabaron los reintentos)
//              5 = la bascula no responde           6 = falta el plato
// =============================================================================
module control_dispensador #(
    parameter ANTICIPO_G       = 5,       // cerramos estos gramos antes (comida en el aire)
    parameter TOLERANCIA_G     = 3,       // diferencia aceptada contra la meta
    parameter FLUJO_MIN_G      = 2,       // subida minima que cuenta como "esta cayendo"
    parameter T_MIN_ABIERTO_MS = 300,     // tiempo minimo con la compuerta abierta
    parameter T_SIN_FLUJO_MS   = 8000,    // si en este tiempo no sube el peso: tolva vacia
    parameter T_MAX_MS         = 30000,   // tiempo maximo abierta
    parameter T_ASENTAR_MS     = 1500,    // espera despues de cerrar
    parameter T_SENSOR_MS      = 3000,    // espera maxima por medidas de la bascula
    parameter T_SIN_MEDIDA_MS  = 1000,    // abierta y sin medidas nuevas este tiempo: cerrar
    parameter MAX_REINTENTOS   = 5
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        tick_1ms,
    // ordenes (se quedan en 1 hasta que la maquina las acepta)
    input  wire        pedir_auto,        // llego la hora de una comida
    input  wire        pedir_manual,      // boton "servir ya"
    output wire        aceptado,          // pulso: orden tomada
    // datos
    input  wire [13:0] porcion,           // gramos por comida (viene de racion.v)
    input  wire [13:0] gramos,            // peso de la ultima medida
    input  wire [13:0] gramos_prom,       // peso promedio
    input  wire        nuevo,             // pulso: llego una medida
    input  wire        sin_plato,
    // salidas
    output wire        servo_abrir,       // 1 = compuerta abierta
    output wire        ocupado,
    output wire        fin,               // pulso: termino un servicio
    output reg  [2:0]  resultado,
    output reg  [13:0] entregado,         // gramos que cayeron en este servicio
    output reg  [14:0] meta,              // peso al que queremos llegar
    output wire [2:0]  estado_o
);
    // Codificacion de estados (el numero tambien sale por estado_o)
    localparam S_REPOSO    = 3'b000,
               S_MEDIR     = 3'b001,
               S_ABRIR     = 3'b010,
               S_LLENANDO  = 3'b011,
               S_ASENTAR   = 3'b100,
               S_VERIFICAR = 3'b101,
               S_FIN       = 3'b110;
    // Resultados
    localparam R_NADA       = 3'd0,
               R_SERVIDO    = 3'd1,
               R_PLATO_OK   = 3'd2,
               R_TOLVA      = 3'd3,
               R_INCOMPLETO = 3'd4,
               R_BASCULA    = 3'd5,
               R_SIN_PLATO  = 3'd6;

    reg  [2:0]  estado;
    reg  [2:0]  estado_sig;
    reg  [2:0]  resultado_sig;
    reg  [15:0] t_ms;                     // milisegundos en el estado actual
    reg  [2:0]  muestras;                 // medidas recibidas en MEDIR
    reg         manual;                   // 1 = lo pidio el boton
    reg  [13:0] peso_ini;                 // peso antes de empezar
    reg  [13:0] peso_abrir;               // peso al abrir (para detectar flujo)
    reg  [2:0]  reintentos;
    reg         se_abrio;                 // la compuerta se abrio al menos una vez
    reg  [10:0] t_medida;                 // ms desde la ultima medida (solo al llenar)

    // -------------------------------------------------------------------
    // Logica combinacional: sumadores y comparadores
    // -------------------------------------------------------------------
    wire        es_manual = pedir_manual & ~pedir_auto;       // la programada tiene prioridad
    // Multiplexor + sumador: meta segun el tipo de orden
    wire [14:0] meta_calc = manual ? ({1'b0, gramos_prom} + {1'b0, porcion})
                                   : {1'b0, porcion};

    // Los cuatro comparadores del peso. Guardamos su resultado en flip-flops:
    // asi, cuando la maquina de estados lo usa, la comparacion ya lleva un
    // ciclo terminada.
    reg plato_ok;                         // ya hay suficiente comida en el plato?
    reg casi_meta;                        // al llenar: ya llego (contando lo que va en el aire)?
    reg meta_ok;                          // al verificar: el peso quedo dentro de la tolerancia?
    reg hay_flujo;                        // subio el peso desde que se abrio?
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            plato_ok <= 0;  casi_meta <= 0;  meta_ok <= 0;  hay_flujo <= 0;
        end else begin
            plato_ok  <= ({1'b0, gramos_prom} + TOLERANCIA_G >= meta_calc);
            casi_meta <= ({1'b0, gramos}      + ANTICIPO_G   >= meta);
            meta_ok   <= ({1'b0, gramos_prom} + TOLERANCIA_G >= meta);
            hay_flujo <= (gramos >= peso_abrir + FLUJO_MIN_G);
        end
    end

    // Condiciones de las flechas del diagrama (cada una es una ecuacion)
    wire pedido         = pedir_auto | pedir_manual;
    wire medido         = (muestras == 3'd4);                    // ya llegaron 4 medidas
    wire sin_sensor     = (t_ms >= T_SENSOR_MS);                 // 3 s sin completar las medidas
    wire ya_servido     = (porcion == 14'd0) | (~manual & plato_ok);
    wire no_abrir       = sin_plato | ya_servido;
    wire sin_medidas    = (t_medida >= T_SIN_MEDIDA_MS);         // abierta y 1 s sin medidas
    wire ya_llego       = (t_ms >= T_MIN_ABIERTO_MS) & casi_meta;
    wire tolva_vacia    = (t_ms >= T_SIN_FLUJO_MS) & ~hay_flujo;
    wire muy_largo      = (t_ms >= T_MAX_MS);
    wire asentado       = (t_ms >= T_ASENTAR_MS);
    wire sin_reintentos = (reintentos == MAX_REINTENTOS);

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados: una linea por estado.
    //     Las condiciones las revisamos en el orden escrito (prioridad).
    // -------------------------------------------------------------------
    always @(*) begin
        case (estado)
            S_REPOSO:    estado_sig = pedido         ? S_MEDIR     : S_REPOSO;
            S_MEDIR:     estado_sig = medido         ? (no_abrir ? S_FIN : S_ABRIR) :
                                      sin_sensor     ? S_FIN       : S_MEDIR;
            S_ABRIR:     estado_sig =                  S_LLENANDO;
            S_LLENANDO:  estado_sig = sin_medidas    ? S_FIN       :
                                      ya_llego       ? S_ASENTAR   :
                                      tolva_vacia    ? S_FIN       :
                                      muy_largo      ? S_ASENTAR   : S_LLENANDO;
            S_ASENTAR:   estado_sig = asentado       ? S_VERIFICAR : S_ASENTAR;
            S_VERIFICAR: estado_sig = meta_ok        ? S_FIN       :
                                      sin_reintentos ? S_FIN       : S_ABRIR;
            default:     estado_sig =                  S_REPOSO;     // FIN y codigo no usado
        endcase
    end

    // Resultado que anotamos al llegar a FIN, segun por donde llegamos
    always @(*) begin
        case (estado)
            S_MEDIR:     resultado_sig = medido      ? (sin_plato  ? R_SIN_PLATO :
                                                        ya_servido ? R_PLATO_OK  : R_NADA) :
                                         sin_sensor  ? R_BASCULA : R_NADA;
            S_LLENANDO:  resultado_sig = sin_medidas ? R_BASCULA :
                                         ya_llego    ? R_NADA    :
                                         tolva_vacia ? R_TOLVA   : R_NADA;
            S_VERIFICAR: resultado_sig = meta_ok     ? R_SERVIDO : R_INCOMPLETO;
            default:     resultado_sig = R_NADA;
        endcase
    end

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= S_REPOSO;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // (2) Logica de salida (Moore: la compuerta solo depende del estado)
    // -------------------------------------------------------------------
    wire en_reposo    = (estado == S_REPOSO);
    wire en_medir     = (estado == S_MEDIR);
    wire en_abrir     = (estado == S_ABRIR);
    wire en_llenando  = (estado == S_LLENANDO);
    wire en_verificar = (estado == S_VERIFICAR);

    assign servo_abrir = en_abrir | en_llenando;
    assign ocupado     = ~en_reposo;
    assign fin         = (estado == S_FIN);
    assign aceptado    = en_reposo & pedido;          // tomamos la orden al salir de REPOSO
    assign estado_o    = estado;

    // -------------------------------------------------------------------
    // Camino de datos: siguiente valor de cada registro
    // -------------------------------------------------------------------
    wire cambia     = (estado != estado_sig);
    wire sale_medir = en_medir & cambia;              // va a ABRIR o a FIN
    wire reintenta  = en_verificar & ~meta_ok & ~sin_reintentos;
    wire entra_fin  = ~fin & (estado_sig == S_FIN);

    // Temporizador: lo ponemos en cero cada vez que cambia el estado
    wire [15:0] t_ms_sig  = cambia ? 16'd0 :
                            (tick_1ms & (t_ms != 16'hFFFF)) ? t_ms + 1'b1 : t_ms;
    // Vigilancia: con la compuerta abierta, cuanto hace que no llega una medida
    wire [10:0] t_med_sig = (~en_llenando | nuevo) ? 11'd0 :
                            (tick_1ms & (t_medida != 11'h7FF)) ? t_medida + 1'b1 : t_medida;

    wire [2:0]  mues_sig  = aceptado ? 3'd0 : (en_medir & nuevo & ~medido) ? muestras + 1'b1 : muestras;
    wire [2:0]  rein_sig  = aceptado ? 3'd0 : reintenta ? reintentos + 1'b1 : reintentos;
    wire        abrio_sig = aceptado ? 1'b0 : (se_abrio | en_abrir);
    wire        manu_sig  = aceptado ? es_manual : manual;

    // Gramos que cayeron en este servicio (0 si no se abrio o si bajo el peso)
    wire [13:0] cayeron   = (se_abrio & (gramos_prom >= peso_ini)) ? gramos_prom - peso_ini : 14'd0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            t_ms <= 0;  t_medida <= 0;  muestras <= 0;  manual <= 0;  peso_ini <= 0;  peso_abrir <= 0;
            reintentos <= 0;  se_abrio <= 0;
            resultado <= R_NADA;  entregado <= 0;  meta <= 0;
        end else begin
            t_ms       <= t_ms_sig;
            t_medida   <= t_med_sig;
            muestras   <= mues_sig;
            reintentos <= rein_sig;
            se_abrio   <= abrio_sig;
            manual     <= manu_sig;
            peso_ini   <= sale_medir ? gramos_prom : peso_ini;
            meta       <= sale_medir ? meta_calc   : meta;
            peso_abrir <= en_abrir   ? gramos      : peso_abrir;
            // Al entrar a FIN anotamos el resultado y cuanto entregamos
            resultado  <= entra_fin  ? resultado_sig : resultado;
            entregado  <= entra_fin  ? cayeron       : entregado;
        end
    end
endmodule
