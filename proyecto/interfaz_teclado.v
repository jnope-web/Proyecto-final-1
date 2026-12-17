// =============================================================================
// interfaz_teclado.v
// Aqui hicimos los menus del comedero, que manejamos con el teclado 4x4.
// Con ellos configuramos todo sin necesidad del celular.
//
// TEMA DE CLASE: maquina de estados finitos tipo Moore, registro de
// desplazamiento de digitos (lo que vamos tecleando) y temporizador.
//
// Teclas en la pantalla principal:
//   A = configurar mascota  (especie -> peso -> kcal del alimento)
//   B = configurar horario  (primera comida -> cada cuantas horas -> comidas)
//   C = poner el reloj      (HHMM)
//   D = servir una porcion ahora
//   * = menu de servicio    (1 tara, 2 calibrar, 3 modo demo)
//   # = ver segunda pantalla de informacion (o apagar la alarma si suena)
// Dentro de los menus:  # = aceptar   * = cancelar
//
// Los numeros los tecleamos en decimal. Cada digito entra por la derecha de un
// registro de 4 digitos BCD y empuja los anteriores a la izquierda.
// Sacamos las ordenes hacia el resto del sistema en estados de un solo ciclo
// (U_ESC_MASC, U_TARA, ...): asi cada salida depende solo del estado.
// =============================================================================
module interfaz_teclado (
    input  wire        clk,
    input  wire        rst,
    input  wire        tick_1ms,
    // teclado
    input  wire [3:0]  tecla,
    input  wire        tecla_lista,
    // configuracion actual (para mostrarla antes de cambiarla)
    input  wire [11:0] peso,
    input  wire [11:0] dens,
    input  wire [7:0]  hini,
    input  wire [7:0]  mini,
    input  wire [7:0]  interv,
    input  wire [3:0]  ncom,
    input  wire        demo,
    input  wire        alarma,
    // respuesta del banco de registros
    input  wire        aceptado,
    input  wire        rechazado,
    // hacia la pantalla
    output wire [4:0]  pantalla_id,       // en que menu esta (es el estado)
    output reg  [15:0] ent,               // digitos tecleados (BCD)
    output reg  [2:0]  msg,               // mensaje a mostrar
    // ordenes hacia el resto del sistema (pulsos de un ciclo)
    output wire        esc_mascota,
    output wire        esc_horario,
    output wire        poner_hora,
    output wire        tara,
    output wire        calibrar,
    output wire        demo_cambia,
    output wire        servir,
    output wire        borra_alarma,
    // datos de las ordenes (BCD)
    output reg  [3:0]  o_especie,
    output reg  [11:0] o_peso,
    output reg  [11:0] o_dens,
    output reg  [15:0] o_hhmm,            // primera comida o reloj: {HH, MM}
    output reg  [7:0]  o_interv,
    output reg  [3:0]  o_ncom,
    output wire [15:0] o_patron
);
    // Codificacion de estados (el codigo es tambien el numero de pantalla)
    localparam U_PRINCIPAL = 5'd0,
               U_INFO      = 5'd1,
               U_ESPECIE   = 5'd2,
               U_PESO      = 5'd3,
               U_DENS      = 5'd4,
               U_HINI      = 5'd5,
               U_INTERV    = 5'd6,
               U_NCOM      = 5'd7,
               U_RELOJ     = 5'd8,
               U_SERVICIO  = 5'd9,
               U_PATRON    = 5'd10,
               U_ESPERA    = 5'd11,       // espera la respuesta del banco de registros
               U_MENSAJE   = 5'd12,       // muestra un mensaje 1,5 s
               // estados de un ciclo que dan una orden
               U_ESC_MASC  = 5'd13,
               U_ESC_HOR   = 5'd14,
               U_PON_HORA  = 5'd15,
               U_TARA      = 5'd16,
               U_CALIBRA   = 5'd17,
               U_DEMO      = 5'd18,
               U_SERVIR    = 5'd19,
               U_ALARMA    = 5'd20;
    // Teclas
    localparam T_A = 4'd10, T_B = 4'd11, T_C = 4'd12, T_D = 4'd13,
               T_AST = 4'd14,             // *
               T_NUM = 4'd15;             // #
    // Mensajes
    localparam MSG_GUARDADO = 3'd0, MSG_INVALIDO = 3'd1, MSG_TARA    = 3'd2, MSG_CALIBRA = 3'd3,
               MSG_DEMO_SI  = 3'd4, MSG_DEMO_NO  = 3'd5, MSG_HORA    = 3'd6;

    reg  [4:0]  estado;
    reg  [4:0]  estado_sig;
    reg         tecleo;                   // ya tecleamos al menos un digito
    reg  [10:0] t_ms;                     // tiempo en el estado (ms)

    // -------------------------------------------------------------------
    // Condiciones de las flechas (ecuaciones)
    // -------------------------------------------------------------------
    wire es_digito = (tecla <= 4'd9);
    wire t_dig     = tecla_lista & es_digito;
    wire t_ok      = tecla_lista & (tecla == T_NUM);                 // # = aceptar
    wire t_sale    = tecla_lista & (tecla == T_AST);                 // * = cancelar
    wire t_especie = tecla_lista & (tecla >= 4'd1) & (tecla <= 4'd3);
    wire es_conejo = (o_especie == 4'd3);                            // el conejo no pide kcal
    wire hay_patron    = (ent != 16'd0);
    wire respuesta     = aceptado | rechazado;
    wire espera_vencio = (t_ms == 11'd500);                          // por seguridad
    wire mensaje_visto = (t_ms == 11'd1500) | tecla_lista;

    // La hora tecleada existe?
    wire hora_ok;
    valida_hora u_vh (.hh(ent[15:8]), .mm(ent[7:0]), .ss(8'h00), .ok(hora_ok));

    // Decodificadores de tecla: a que menu lleva cada tecla
    reg [4:0] destino_principal;          // desde la pantalla principal
    always @(*) begin
        case (tecla)
            T_A:     destino_principal = U_ESPECIE;
            T_B:     destino_principal = U_HINI;
            T_C:     destino_principal = U_RELOJ;
            T_D:     destino_principal = U_SERVIR;
            T_AST:   destino_principal = U_SERVICIO;
            T_NUM:   destino_principal = alarma ? U_ALARMA : U_INFO;
            default: destino_principal = U_PRINCIPAL;
        endcase
    end
    reg [4:0] destino_servicio;           // desde el menu de servicio
    always @(*) begin
        case (tecla)
            4'd1:    destino_servicio = U_TARA;
            4'd2:    destino_servicio = U_PATRON;
            4'd3:    destino_servicio = U_DEMO;
            T_AST:   destino_servicio = U_PRINCIPAL;
            default: destino_servicio = U_SERVICIO;
        endcase
    end

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados: una linea por estado
    // -------------------------------------------------------------------
    always @(*) begin
        case (estado)
            U_PRINCIPAL: estado_sig = tecla_lista   ? destino_principal : U_PRINCIPAL;
            U_INFO:      estado_sig = tecla_lista   ? U_PRINCIPAL : U_INFO;
            // menu A: mascota
            U_ESPECIE:   estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_especie     ? U_PESO      : U_ESPECIE;
            U_PESO:      estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? (es_conejo ? U_ESC_MASC : U_DENS) : U_PESO;
            U_DENS:      estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? U_ESC_MASC  : U_DENS;
            // menu B: horario
            U_HINI:      estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? U_INTERV    : U_HINI;
            U_INTERV:    estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? U_NCOM      : U_INTERV;
            U_NCOM:      estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? U_ESC_HOR   : U_NCOM;
            // menu C: reloj
            U_RELOJ:     estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? (hora_ok ? U_PON_HORA : U_MENSAJE) : U_RELOJ;
            // menu *: servicio
            U_SERVICIO:  estado_sig = tecla_lista   ? destino_servicio : U_SERVICIO;
            U_PATRON:    estado_sig = t_sale        ? U_PRINCIPAL :
                                      t_ok          ? (hay_patron ? U_CALIBRA : U_MENSAJE) : U_PATRON;
            // estados de un ciclo
            U_ESC_MASC:  estado_sig = U_ESPERA;
            U_ESC_HOR:   estado_sig = U_ESPERA;
            U_PON_HORA:  estado_sig = U_MENSAJE;
            U_TARA:      estado_sig = U_MENSAJE;
            U_CALIBRA:   estado_sig = U_MENSAJE;
            U_DEMO:      estado_sig = U_MENSAJE;
            // respuesta y mensajes
            U_ESPERA:    estado_sig = respuesta     ? U_MENSAJE   :
                                      espera_vencio ? U_PRINCIPAL : U_ESPERA;
            U_MENSAJE:   estado_sig = mensaje_visto ? U_PRINCIPAL : U_MENSAJE;
            default:     estado_sig = U_PRINCIPAL;              // SERVIR, ALARMA y codigos no usados
        endcase
    end

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= U_PRINCIPAL;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // (2) Logica de salida (Moore)
    // -------------------------------------------------------------------
    assign pantalla_id  = estado;
    assign esc_mascota  = (estado == U_ESC_MASC);
    assign esc_horario  = (estado == U_ESC_HOR);
    assign poner_hora   = (estado == U_PON_HORA);
    assign tara         = (estado == U_TARA);
    assign calibrar     = (estado == U_CALIBRA);
    assign demo_cambia  = (estado == U_DEMO);
    assign servir       = (estado == U_SERVIR);
    assign borra_alarma = (estado == U_ALARMA);
    assign o_patron     = ent;

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    wire cambia = (estado != estado_sig);

    // Menus en los que tecleamos digitos
    wire en_tecleo = (estado == U_PESO)   | (estado == U_DENS) | (estado == U_HINI) |
                     (estado == U_INTERV) | (estado == U_NCOM) | (estado == U_RELOJ) |
                     (estado == U_PATRON);
    wire digito = t_dig & en_tecleo;

    // Cuantos digitos tiene el dato de cada menu (mascara)
    reg [15:0] mascara;
    always @(*) begin
        case (estado)
            U_PESO:   mascara = 16'h0FFF;     // 3 digitos
            U_DENS:   mascara = 16'h0FFF;     // 3 digitos
            U_INTERV: mascara = 16'h00FF;     // 2 digitos
            U_NCOM:   mascara = 16'h000F;     // 1 digito
            default:  mascara = 16'hFFFF;     // 4 digitos
        endcase
    end

    // El digito nuevo entra por la derecha (corrimiento de 4 bits a la izquierda).
    // El primer digito borra lo que estabamos mostrando.
    wire [15:0] ent_corrida = tecleo ? {ent[11:0], tecla} : {12'd0, tecla};

    // Valor que aparece al entrar a cada menu (el que esta guardado)
    reg [15:0] ent_inicial;
    always @(*) begin
        case (estado_sig)
            U_PESO:   ent_inicial = {4'd0, peso};
            U_DENS:   ent_inicial = {4'd0, dens};
            U_HINI:   ent_inicial = {hini, mini};
            U_INTERV: ent_inicial = {8'd0, interv};
            U_NCOM:   ent_inicial = {12'd0, ncom};
            U_RELOJ:  ent_inicial = 16'd0;
            U_PATRON: ent_inicial = 16'd0;
            default:  ent_inicial = ent;      // los demas menus no cambian 'ent'
        endcase
    end

    // Mensaje que mostraremos, segun a donde vamos y de donde venimos
    reg [2:0] msg_nuevo;
    always @(*) begin
        case (estado_sig)
            U_PON_HORA: msg_nuevo = MSG_HORA;
            U_TARA:     msg_nuevo = MSG_TARA;
            U_CALIBRA:  msg_nuevo = MSG_CALIBRA;
            U_DEMO:     msg_nuevo = demo ? MSG_DEMO_NO : MSG_DEMO_SI;
            U_MENSAJE:  msg_nuevo = (estado == U_ESPERA) ? (aceptado ? MSG_GUARDADO : MSG_INVALIDO) :
                                    ((estado == U_RELOJ) | (estado == U_PATRON)) ? MSG_INVALIDO : msg;
            default:    msg_nuevo = msg;
        endcase
    end

    // Al salir de cada menu guardamos lo tecleado
    wire sale_peso   = cambia & (estado == U_PESO);
    wire sale_dens   = cambia & (estado == U_DENS);
    wire sale_hora   = cambia & ((estado == U_HINI) | (estado == U_RELOJ));
    wire sale_interv = cambia & (estado == U_INTERV);
    wire sale_ncom   = cambia & (estado == U_NCOM);
    wire elige_esp   = (estado == U_ESPECIE) & (estado_sig == U_PESO);

    // Siguiente valor de cada registro
    wire [10:0] t_ms_sig   = cambia ? 11'd0 :
                             (tick_1ms & (t_ms != 11'd2047)) ? t_ms + 1'b1 : t_ms;
    wire [15:0] ent_sig    = cambia ? ent_inicial : (digito ? (ent_corrida & mascara) : ent);
    wire        tecleo_sig = cambia ? 1'b0 : (tecleo | digito);
    wire [11:0] dens_sig   = sale_peso ? dens : (sale_dens ? ent[11:0] : o_dens);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ent <= 0;  tecleo <= 0;  msg <= 0;  t_ms <= 0;
            o_especie <= 4'd1;  o_peso <= 0;  o_dens <= 0;
            o_hhmm <= 0;  o_interv <= 0;  o_ncom <= 0;
        end else begin
            t_ms      <= t_ms_sig;
            ent       <= ent_sig;
            tecleo    <= tecleo_sig;
            msg       <= cambia ? msg_nuevo : msg;
            o_especie <= elige_esp   ? tecla     : o_especie;
            o_peso    <= sale_peso   ? ent[11:0] : o_peso;
            o_dens    <= dens_sig;
            o_hhmm    <= sale_hora   ? ent       : o_hhmm;
            o_interv  <= sale_interv ? ent[7:0]  : o_interv;
            o_ncom    <= sale_ncom   ? ent[3:0]  : o_ncom;
        end
    end
endmodule
