// =============================================================================
// horario.v
// Este es nuestro planificador de comidas. Con la hora actual y el horario
// configurado respondemos dos preguntas:
//   1. Es hora de comer en este minuto?      -> es_hora
//   2. A que hora es la proxima comida?      -> prox_h : prox_m
//
// TEMA DE CLASE: acumulador (suma repetida), comparador de magnitud, resta,
// multiplicacion por corrimientos y maquina de estados.
//
// Las comidas del dia son:  primera, primera + intervalo, primera + 2*intervalo...
// Las recorremos una por una (acumulando el intervalo) y para cada una
// calculamos cuantos minutos faltan. La que tenga 0 minutos es "ahora"; la
// que tenga menos minutos (sin ser 0) es la proxima.
//
// Revisamos cada comida en tres pasos, uno por ciclo de reloj, guardando el
// resultado de cada paso en un registro:
//   H_MINUTOS : pasamos la hora de la comida a minutos desde la medianoche
//   H_FALTA   : calculamos cuantos minutos faltan
//   H_COMPARA : comparamos con la mejor encontrada y pasamos a la siguiente
// Asi ninguna cuenta tiene que encadenar muchas sumas en un solo ciclo.
//
// Modo demo: el intervalo lo contamos en MINUTOS en vez de horas, para poder
// mostrar varias comidas seguidas en la sustentacion sin esperar horas.
// =============================================================================
module horario (
    input  wire       clk,
    input  wire       rst,
    input  wire       iniciar,            // pulso: recalcular (una vez por segundo)
    input  wire [4:0] hora,               // hora actual   (0..23)
    input  wire [5:0] minuto,             // minuto actual (0..59)
    input  wire [4:0] h_ini,              // hora de la primera comida
    input  wire [5:0] m_ini,              // minuto de la primera comida
    input  wire [4:0] intervalo,          // cada cuantas horas (1..24)
    input  wire [2:0] ncom,               // comidas por dia (1..6)
    input  wire       demo,               // 1 = el intervalo son minutos
    output reg        es_hora,            // 1 = este minuto toca comida
    output reg  [4:0] prox_h,             // proxima comida: hora
    output reg  [5:0] prox_m              // proxima comida: minuto
);
    // Codificacion de estados
    localparam H_REPOSO  = 3'b000,
               H_CARGA   = 3'b001,        // toma la hora actual; empieza por la primera comida
               H_MINUTOS = 3'b010,        // comida k en minutos
               H_FALTA   = 3'b011,        // minutos que faltan para la comida k
               H_COMPARA = 3'b100,        // compara y pasa a la comida siguiente
               H_FIN     = 3'b101;        // publica los resultados

    reg  [2:0]  estado;
    reg  [2:0]  estado_sig;
    reg  [2:0]  k;                        // numero de la comida que estamos revisando
    reg  [4:0]  hk;                       // hora de la comida k
    reg  [5:0]  mk;                       // minuto de la comida k
    reg  [10:0] ahora_r;                  // hora actual en minutos
    reg  [10:0] tk_r;                     // comida k en minutos
    reg  [10:0] falta_r;                  // minutos que faltan para la comida k
    reg  [10:0] mejor;                    // menor espera encontrada (minutos)
    reg  [4:0]  cand_h;                   // hora candidata a "proxima"
    reg  [5:0]  cand_m;
    reg         coincide;                 // alguna comida es ahora mismo

    // -------------------------------------------------------------------
    // Logica combinacional
    // -------------------------------------------------------------------
    // Pasamos hora:minuto a "minutos desde la medianoche":  h*60 + m
    // h*60 = h*64 - h*4 = (h << 6) - (h << 2)     (corrimientos y resta)
    wire [10:0] ahora_min = ({6'd0, hora} << 6) - ({6'd0, hora} << 2) + {5'd0, minuto};
    wire [10:0] tk_min    = ({6'd0, hk}   << 6) - ({6'd0, hk}   << 2) + {5'd0, mk};

    // Minutos que faltan para la comida k. Si ya paso hoy, es manana (+1440).
    wire [10:0] falta = (tk_r >= ahora_r) ? (tk_r - ahora_r)
                                          : (tk_r + 11'd1440 - ahora_r);

    wire        es_ahora = (falta_r == 11'd0);
    // Si es ahora mismo, la "proxima" vez de esa comida es dentro de 24 horas
    wire [10:0] espera   = es_ahora ? 11'd1440 : falta_r;
    wire        es_mejor = (espera < mejor);

    // Avance a la comida siguiente (acumulador con vuelta a cero)
    // Modo normal: sumamos el intervalo a la HORA; si pasa de 23 restamos 24.
    wire [5:0] hk_suma  = {1'b0, hk} + {1'b0, intervalo};
    wire [5:0] hk_resta = hk_suma - 6'd24;
    wire [4:0] hk_norm  = (hk_suma >= 6'd24) ? hk_resta[4:0] : hk_suma[4:0];
    // Modo demo: sumamos el intervalo al MINUTO; si pasa de 59 restamos 60
    // y sumamos 1 a la hora.
    wire [6:0] mk_suma  = {1'b0, mk} + {2'b00, intervalo};
    wire       mk_pasa  = (mk_suma >= 7'd60);
    wire [6:0] mk_resta = mk_suma - 7'd60;
    wire [5:0] mk_demo  = mk_pasa ? mk_resta[5:0] : mk_suma[5:0];
    wire [4:0] hk_mas1  = (hk == 5'd23) ? 5'd0 : (hk + 5'd1);
    wire [4:0] hk_demo  = mk_pasa ? hk_mas1 : hk;

    wire [2:0] ncom_ok  = (ncom == 3'd0) ? 3'd1 : ncom;
    wire       ultima   = (k == ncom_ok - 3'd1);

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    //   Estado    Codigo  Condicion           Siguiente
    //   REPOSO    000     iniciar             CARGA
    //   CARGA     001     siempre             MINUTOS
    //   MINUTOS   010     siempre             FALTA
    //   FALTA     011     siempre             COMPARA
    //   COMPARA   100     no es la ultima     MINUTOS
    //                     es la ultima        FIN
    //   FIN       101     siempre             REPOSO
    // -------------------------------------------------------------------
    always @(*) begin
        case (estado)
            H_REPOSO:  estado_sig = iniciar ? H_CARGA : H_REPOSO;
            H_CARGA:   estado_sig = H_MINUTOS;
            H_MINUTOS: estado_sig = H_FALTA;
            H_FALTA:   estado_sig = H_COMPARA;
            H_COMPARA: estado_sig = ultima  ? H_FIN   : H_MINUTOS;
            default:   estado_sig = H_REPOSO;     // FIN y codigos no usados
        endcase
    end

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= H_REPOSO;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // (2) Salidas de la maquina: que hace el camino de datos en cada estado
    // -------------------------------------------------------------------
    wire en_carga   = (estado == H_CARGA);
    wire en_minutos = (estado == H_MINUTOS);
    wire en_falta   = (estado == H_FALTA);
    wire en_compara = (estado == H_COMPARA);
    wire en_fin     = (estado == H_FIN);

    // -------------------------------------------------------------------
    // Camino de datos: siguiente valor de cada registro
    // -------------------------------------------------------------------
    wire        guarda_mejor = en_compara & es_mejor;
    wire [4:0]  hk_paso      = demo ? hk_demo : hk_norm;     // comida siguiente
    wire [5:0]  mk_paso      = demo ? mk_demo : mk;

    wire [10:0] ahora_sig = en_carga ? ahora_min : ahora_r;
    wire [2:0]  k_sig     = en_carga ? 3'd0  : (en_compara ? k + 1'b1 : k);
    wire [4:0]  hk_sig    = en_carga ? h_ini : (en_compara ? hk_paso  : hk);
    wire [5:0]  mk_sig    = en_carga ? m_ini : (en_compara ? mk_paso  : mk);
    wire [10:0] tk_sig    = en_minutos ? tk_min : tk_r;
    wire [10:0] falta_sig = en_falta   ? falta  : falta_r;
    wire [10:0] mejor_sig = en_carga ? 11'd2047 : (guarda_mejor ? espera : mejor);
    wire [4:0]  candh_sig = guarda_mejor ? hk : cand_h;
    wire [5:0]  candm_sig = guarda_mejor ? mk : cand_m;
    wire        coin_sig  = en_carga ? 1'b0 : (coincide | (en_compara & es_ahora));

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            k <= 0;  hk <= 0;  mk <= 0;  mejor <= 11'd2047;
            ahora_r <= 0;  tk_r <= 0;  falta_r <= 0;
            cand_h <= 0;  cand_m <= 0;  coincide <= 0;
            es_hora <= 0;  prox_h <= 0;  prox_m <= 0;
        end else begin
            ahora_r <= ahora_sig;  k <= k_sig;  hk <= hk_sig;  mk <= mk_sig;
            tk_r <= tk_sig;  falta_r <= falta_sig;  mejor <= mejor_sig;
            cand_h <= candh_sig;  cand_m <= candm_sig;  coincide <= coin_sig;
            // publicamos los resultados en FIN
            es_hora <= en_fin ? coincide : es_hora;
            prox_h  <= en_fin ? cand_h   : prox_h;
            prox_m  <= en_fin ? cand_m   : prox_m;
        end
    end
endmodule
