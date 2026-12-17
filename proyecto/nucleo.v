// =============================================================================
// nucleo.v   (sin ESP32 y sin DS3231)
// Aqui unimos todos los modulos del comedero. Todo lo manejamos con el
// teclado y la pantalla; el reloj (interno) lo conectamos en el modulo
// superior.
//
// TEMA DE CLASE: diseno jerarquico (modulos dentro de modulos, conectados
// por nombre) y flip-flops para recordar pedidos pendientes.
//
// Recorrido de la informacion que disenamos:
//   teclado --> registros_config --> racion (gramos por comida)
//   reloj --> horario (es hora?) --> control_dispensador --> servo
//   HX711 --> bascula (gramos) --> control_dispensador
//   todo lo anterior --> pantalla (LCD), buzzer y LED
// =============================================================================
module nucleo #(
    parameter SERVO_CENTRO  = 150,        // servo de giro continuo: pulso detenido (x10 us)
    parameter SERVO_VEL     = 40,         // cuanto se aleja del centro al girar (x10 us)
    parameter SERVO_T_MS    = 1300,       // ms de giro para abrir (y para cerrar)
    parameter K_INICIAL     = 420,        // cuentas por gramo antes de calibrar
    parameter ZUMB_PASIVO   = 0,
    parameter ANTICIPO_G    = 5,
    parameter TOLERANCIA_G  = 3
)(
    input  wire         clk,
    input  wire         rst,
    // pulsos de tiempo (vienen de base_tiempos)
    input  wire         tick_10us,
    input  wire         tick_100us,
    input  wire         tick_1ms,
    input  wire         tick_1s,
    // ---- perifericos ----
    input  wire [3:0]   tec_fila,
    output wire [3:0]   tec_col,
    output wire         lcd_rs,
    output wire         lcd_e,
    output wire [3:0]   lcd_d,
    input  wire         hx_dout,
    output wire         hx_sck,
    output wire         servo,
    output wire         zumb,             // 1 = sonar
    output wire [3:0]   led,              // 1 = encendido
    // ---- reloj (lo conectamos desde el modulo superior) ----
    input  wire [7:0]   hora,             // BCD
    input  wire [7:0]   minuto,           // BCD
    input  wire [7:0]   segundo,          // BCD
    input  wire         reloj_ok,
    output wire         poner_hora,       // pulso: cambiar la hora
    output wire [7:0]   nueva_hora,
    output wire [7:0]   nueva_min,
    output wire [7:0]   nueva_seg
);
    // =====================================================================
    // 1. TECLADO Y MENUS
    // =====================================================================
    wire [3:0] tecla;
    wire       tecla_lista;

    teclado_4x4 u_teclado (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .fila(tec_fila), .col(tec_col),
        .tecla(tecla), .tecla_lista(tecla_lista)
    );

    // configuracion guardada (salidas del banco de registros)
    wire [1:0]  especie;
    wire [11:0] peso, dens;
    wire [7:0]  hini, mini, interv;
    wire [3:0]  ncom;
    wire [9:0]  peso_bin, dens_bin;
    wire [4:0]  hini_bin, interv_bin;
    wire [5:0]  mini_bin;
    wire        cfg_aceptado, cfg_rechazado;

    reg         demo;
    reg         alarma;

    wire [4:0]  pantalla_id;
    wire [15:0] ui_ent;
    wire [2:0]  ui_msg;
    wire        ui_esc_mascota, ui_esc_horario, ui_poner_hora, ui_tara, ui_calibrar;
    wire        ui_demo_cambia, ui_servir, ui_borra_alarma;
    wire [3:0]  ui_especie;
    wire [11:0] ui_peso, ui_dens;
    wire [15:0] ui_hhmm, ui_patron;
    wire [7:0]  ui_interv;
    wire [3:0]  ui_ncom;

    interfaz_teclado u_menus (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .tecla(tecla), .tecla_lista(tecla_lista),
        .peso(peso), .dens(dens), .hini(hini), .mini(mini), .interv(interv), .ncom(ncom),
        .demo(demo), .alarma(alarma),
        .aceptado(cfg_aceptado), .rechazado(cfg_rechazado),
        .pantalla_id(pantalla_id), .ent(ui_ent), .msg(ui_msg),
        .esc_mascota(ui_esc_mascota), .esc_horario(ui_esc_horario),
        .poner_hora(ui_poner_hora), .tara(ui_tara), .calibrar(ui_calibrar),
        .demo_cambia(ui_demo_cambia), .servir(ui_servir), .borra_alarma(ui_borra_alarma),
        .o_especie(ui_especie), .o_peso(ui_peso), .o_dens(ui_dens),
        .o_hhmm(ui_hhmm), .o_interv(ui_interv), .o_ncom(ui_ncom), .o_patron(ui_patron)
    );

    // =====================================================================
    // 2. BANCO DE REGISTROS DE CONFIGURACION
    // =====================================================================
    // Guardamos el dato del teclado en un registro y sacamos la orden de
    // escritura dos ciclos despues. Asi, cuando el banco de registros revisa
    // el dato, este ya lleva un ciclo completo sin cambiar.
    reg        pm1, pm2;                  // orden "escribir mascota" retrasada 1 y 2 ciclos
    reg        ph1, ph2;                  // orden "escribir horario" retrasada 1 y 2 ciclos
    reg [3:0]  r_especie, r_ncom;
    reg [11:0] r_peso, r_dens;
    reg [7:0]  r_hini, r_mini, r_interv;

    wire pide_masc = ui_esc_mascota;
    wire pide_hor  = ui_esc_horario;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pm1 <= 0;  pm2 <= 0;  ph1 <= 0;  ph2 <= 0;
            r_especie <= 0;  r_peso <= 0;  r_dens <= 0;
            r_hini <= 0;  r_mini <= 0;  r_interv <= 0;  r_ncom <= 0;
        end else begin
            pm1 <= pide_masc;    pm2 <= pm1;
            ph1 <= pide_hor;     ph2 <= ph1;
            // registro con habilitacion: guardamos el dato del teclado
            r_especie <= pide_masc ? ui_especie    : r_especie;
            r_peso    <= pide_masc ? ui_peso       : r_peso;
            r_dens    <= pide_masc ? ui_dens       : r_dens;
            r_hini    <= pide_hor  ? ui_hhmm[15:8] : r_hini;
            r_mini    <= pide_hor  ? ui_hhmm[7:0]  : r_mini;
            r_interv  <= pide_hor  ? ui_interv     : r_interv;
            r_ncom    <= pide_hor  ? ui_ncom       : r_ncom;
        end
    end

    registros_config u_config (
        .clk(clk), .rst(rst),
        .esc_mascota(pm2),
        .in_especie(r_especie), .in_peso(r_peso), .in_dens(r_dens),
        .esc_horario(ph2),
        .in_hini(r_hini), .in_mini(r_mini), .in_interv(r_interv), .in_ncom(r_ncom),
        .cargar(1'b0),                    // no usamos memoria permanente
        .c_especie(4'd0), .c_peso(12'd0), .c_dens(12'd0),
        .c_hini(8'd0), .c_mini(8'd0), .c_interv(8'd0), .c_ncom(4'd0),
        .aceptado(cfg_aceptado), .rechazado(cfg_rechazado),
        .especie(especie), .peso(peso), .dens(dens),
        .hini(hini), .mini(mini), .interv(interv), .ncom(ncom),
        .peso_bin(peso_bin), .dens_bin(dens_bin),
        .hini_bin(hini_bin), .mini_bin(mini_bin), .interv_bin(interv_bin)
    );

    // Ponemos el reloj desde el teclado (los segundos arrancan en 00)
    assign poner_hora = ui_poner_hora;
    assign nueva_hora = ui_hhmm[15:8];
    assign nueva_min  = ui_hhmm[7:0];
    assign nueva_seg  = 8'h00;

    // Modo demo: un flip-flop T que cambia con la tecla (* 3)
    wire demo_sig = demo ^ ui_demo_cambia;
    always @(posedge clk or posedge rst) begin
        if (rst) demo <= 1'b0;
        else     demo <= demo_sig;
    end

    // =====================================================================
    // 3. CALCULO DE LA RACION (lo repetimos cada segundo)
    // =====================================================================
    wire [13:0] gramos_dia, porcion;
    wire        racion_lista;

    racion u_racion (
        .clk(clk), .rst(rst), .calcular(tick_1s),
        .especie(especie), .peso10(peso_bin), .dens(dens_bin), .ncom(ncom[2:0]),
        .gramos_dia(gramos_dia), .porcion(porcion), .listo(racion_lista)
    );

    // =====================================================================
    // 4. HORARIO: es hora de comer? cual es la proxima comida?
    // =====================================================================
    wire [13:0] hora_b, min_b;
    bcd_a_bin u_hora_bin (.bcd({8'd0, hora}),   .bin(hora_b));
    bcd_a_bin u_min_bin  (.bcd({8'd0, minuto}), .bin(min_b));

    wire       es_hora;
    wire [4:0] prox_h_bin;
    wire [5:0] prox_m_bin;

    horario u_horario (
        .clk(clk), .rst(rst), .iniciar(tick_1s),
        .hora(hora_b[4:0]), .minuto(min_b[5:0]),
        .h_ini(hini_bin), .m_ini(mini_bin), .intervalo(interv_bin), .ncom(ncom[2:0]),
        .demo(demo),
        .es_hora(es_hora), .prox_h(prox_h_bin), .prox_m(prox_m_bin)
    );

    wire [7:0] prox_h, prox_m;            // en BCD para mostrar
    bin_a_bcd2 u_proxh (.bin({1'b0, prox_h_bin}), .bcd(prox_h));
    bin_a_bcd2 u_proxm (.bin(prox_m_bin),         .bcd(prox_m));

    // =====================================================================
    // 5. BASCULA (HX711 + conversion a gramos)
    // =====================================================================
    wire [23:0] hx_dato;
    wire        hx_listo;

    hx711 u_hx711 (
        .clk(clk), .rst(rst), .tick_10us(tick_10us),
        .dout(hx_dout), .sck(hx_sck), .dato(hx_dato), .listo(hx_listo)
    );

    // Tara automatica 2 segundos despues de encender
    reg [1:0] seg_arranque;
    wire [1:0] seg_sig = (tick_1s & (seg_arranque != 2'd3)) ? seg_arranque + 1'b1 : seg_arranque;
    always @(posedge clk or posedge rst) begin
        if (rst) seg_arranque <= 0;
        else     seg_arranque <= seg_sig;
    end
    wire tara_arranque = tick_1s & (seg_arranque == 2'd1);

    // Peso patron: llega en BCD del teclado y lo pasamos a binario. Igual que
    // con la configuracion, guardamos el dato y la orden sale dos ciclos despues.
    reg        cal1, cal2;
    reg [15:0] patron_bcd;
    wire pide_cal = ui_calibrar;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cal1 <= 0;  cal2 <= 0;  patron_bcd <= 0;
        end else begin
            cal1 <= pide_cal;     cal2 <= cal1;
            patron_bcd <= pide_cal ? ui_patron : patron_bcd;
        end
    end
    wire [13:0] patron_bin;
    bcd_a_bin u_patron (.bcd(patron_bcd), .bin(patron_bin));

    wire [13:0] gramos, gramos_prom;
    wire        bas_nuevo, sin_plato;
    wire [15:0] bas_k;

    bascula #(.K_INICIAL(K_INICIAL)) u_bascula (
        .clk(clk), .rst(rst),
        .dato(hx_dato), .listo(hx_listo),
        .tara(ui_tara | tara_arranque),
        .calibrar(cal2), .peso_patron(patron_bin),
        .cargar(1'b0),                    // no usamos memoria permanente
        .carga_cero(24'd0), .carga_k(16'd0), .carga_signo(1'b0),
        .gramos(gramos), .gramos_prom(gramos_prom), .nuevo(bas_nuevo), .sin_plato(sin_plato),
        .cero(), .k(bas_k), .signo(), .cambio()   // cero, signo y cambio solo los usabamos para la memoria
    );

    // =====================================================================
    // 6. CONTROL DEL DISPENSADOR
    // =====================================================================
    // Pedidos pendientes: con estos flip-flops recordamos la orden hasta que
    // el control la toma (por si llega mientras esta ocupado)
    reg  pend_auto, pend_manual;
    wire ctrl_aceptado, ctrl_ocupado, ctrl_fin, servo_abrir;
    wire [2:0]  resultado;
    wire [13:0] entregado;

    // En los 3 primeros segundos despues de encender no aceptamos pedidos:
    // la bascula todavia esta cargando su cero o haciendo la tara inicial.
    wire arrancado = (seg_arranque == 2'd3);

    // Una comida por cada minuto de comida: lo revisamos una sola vez por
    // minuto, en el pulso de 1 s que termina el segundo 01 (para entonces
    // 'horario' ya calculo es_hora con el minuto actual). Antes usabamos el
    // flanco de subida de es_hora, pero en la simulacion vimos que en modo demo
    // con intervalo de 1 minuto solo servia la primera comida; asi lo corregimos.
    wire revisa_min  = tick_1s & (segundo == 8'h01);
    wire sube_hora   = arrancado & reloj_ok & es_hora & revisa_min;
    wire pide_servir = arrancado & ui_servir;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pend_auto <= 0;  pend_manual <= 0;
        end else begin
            // el pedido queda guardado hasta que la maquina principal lo acepta
            pend_auto   <= ~ctrl_aceptado & (pend_auto   | sube_hora);
            pend_manual <= ~ctrl_aceptado & (pend_manual | pide_servir);
        end
    end

    // Ajustamos los tiempos al servo de giro continuo, que tarda SERVO_T_MS en
    // abrir o cerrar: el plazo de "tolva vacia" cuenta tambien el giro de
    // apertura, esperamos a que termine de cerrar antes de pesar, y
    // reintentamos solo 2 veces.
    control_dispensador #(
        .ANTICIPO_G(ANTICIPO_G), .TOLERANCIA_G(TOLERANCIA_G),
        .T_SIN_FLUJO_MS(SERVO_T_MS + 8000),
        .T_ASENTAR_MS(SERVO_T_MS + 1500),
        .MAX_REINTENTOS(2)
    ) u_control (
        .clk(clk), .rst(rst), .tick_1ms(tick_1ms),
        .pedir_auto(pend_auto), .pedir_manual(pend_manual), .aceptado(ctrl_aceptado),
        .porcion(porcion), .gramos(gramos), .gramos_prom(gramos_prom),
        .nuevo(bas_nuevo), .sin_plato(sin_plato),
        .servo_abrir(servo_abrir), .ocupado(ctrl_ocupado), .fin(ctrl_fin),
        .resultado(resultado), .entregado(entregado), .meta(), .estado_o()
    );

    // Servo de giro continuo: gira T_MS hacia un lado para abrir y hacia el otro para cerrar
    servo_giro #(.CENTRO(SERVO_CENTRO), .VEL(SERVO_VEL), .T_MS(SERVO_T_MS)) u_servo (
        .clk(clk), .rst(rst), .tick_10us(tick_10us), .tick_1ms(tick_1ms),
        .abrir(servo_abrir), .pwm(servo), .girando()
    );

    // Alarma: la encendemos si el servicio termino en tolva vacia (3), bascula
    // sin respuesta (5) o falta de plato (6). El aviso en pantalla queda hasta
    // oprimir # o empezar un servicio nuevo; el buzzer suena solo 4 segundos
    // (en la tarjeta vimos que sonar sin parar era molesto).
    reg [12:0] ms_alarma;                 // ms que le quedan de sonido a la alarma (4 s)
    reg [11:0] res_tiempo;                // ms que mostramos el resultado en pantalla
    reg        muestra_res;               // 1 = mostrar el resultado del ultimo servicio
    wire termina_mal  = ctrl_fin & ((resultado == 3'd3) | (resultado == 3'd5) | (resultado == 3'd6));
    wire apaga_alarma = ui_borra_alarma | ctrl_aceptado;
    wire [11:0] res_sig = ctrl_fin ? 12'd4000 :
                          (tick_1ms & (res_tiempo != 12'd0)) ? res_tiempo - 1'b1 : res_tiempo;
    // Temporizador del sonido de la alarma: carga 4000 ms al encenderse y baja hasta 0
    wire [12:0] ms_alarma_sig = termina_mal  ? 13'd4000 :
                                apaga_alarma ? 13'd0    :
                                (tick_1ms & (ms_alarma != 13'd0)) ? ms_alarma - 1'b1 : ms_alarma;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            alarma <= 0;  res_tiempo <= 0;  muestra_res <= 0;  ms_alarma <= 0;
        end else begin
            alarma      <= termina_mal | (alarma & ~apaga_alarma);   // encender gana sobre apagar
            res_tiempo  <= res_sig;
            ms_alarma   <= ms_alarma_sig;
            muestra_res <= (res_tiempo != 12'd0);
        end
    end

    // =====================================================================
    // 7. NUMEROS EN DECIMAL PARA MOSTRAR (binario -> BCD)
    // =====================================================================
    wire [19:0] plato_bcd, porcion_bcd, dia_bcd, entregado_bcd, k_bcd;
    bin_a_bcd u_bcd_plato (.clk(clk), .rst(rst), .bin({2'd0, gramos_prom}), .bcd(plato_bcd));
    bin_a_bcd u_bcd_porc  (.clk(clk), .rst(rst), .bin({2'd0, porcion}),     .bcd(porcion_bcd));
    bin_a_bcd u_bcd_dia   (.clk(clk), .rst(rst), .bin({2'd0, gramos_dia}),  .bcd(dia_bcd));
    bin_a_bcd u_bcd_entr  (.clk(clk), .rst(rst), .bin({2'd0, entregado}),   .bcd(entregado_bcd));
    bin_a_bcd u_bcd_k     (.clk(clk), .rst(rst), .bin(bas_k),               .bcd(k_bcd));

    // =====================================================================
    // 8. PANTALLA LCD
    // =====================================================================
    wire       lcd_fila;
    wire [3:0] lcd_col;
    wire [7:0] lcd_car;

    pantalla u_pantalla (
        .clk(clk),
        .fila(lcd_fila), .col(lcd_col),
        .pantalla_id(pantalla_id), .ent(ui_ent), .msg(ui_msg),
        .hora(hora), .minuto(minuto), .segundo(segundo), .reloj_ok(reloj_ok),
        .plato(plato_bcd[15:0]), .porcion(porcion_bcd[15:0]),
        .gramos_dia(dia_bcd[15:0]), .entregado(entregado_bcd[15:0]),
        .especie(especie), .interv(interv), .ncom(ncom),
        .prox_h(prox_h), .prox_m(prox_m), .k(k_bcd), .demo(demo),
        .ocupado(ctrl_ocupado), .alarma(alarma), .resultado(resultado),
        .muestra_res(muestra_res),
        .caracter(lcd_car)
    );

    lcd_1602 u_lcd (
        .clk(clk), .rst(rst), .tick_100us(tick_100us),
        .lcd_rs(lcd_rs), .lcd_e(lcd_e), .lcd_d(lcd_d),
        .fila(lcd_fila), .col(lcd_col), .caracter(lcd_car)
    );

    // =====================================================================
    // 9. BUZZER Y LEDS
    // =====================================================================
    zumbador #(.PASIVO(ZUMB_PASIVO)) u_zumbador (
        .clk(clk), .rst(rst), .tick_10us(tick_10us), .tick_1ms(tick_1ms),
        .bip_corto(tecla_lista),
        .bip_largo(ctrl_fin & (resultado == 3'd1)),
        .alarma(alarma & (ms_alarma != 13'd0)),   // la alarma suena solo 4 s
        .suena(zumb)
    );

    reg latido;                           // cambia cada segundo: "la FPGA esta viva"
    always @(posedge clk or posedge rst) begin
        if (rst) latido <= 1'b0;
        else     latido <= latido ^ tick_1s;      // lo invertimos una vez por segundo
    end
    assign led[0] = latido;
    assign led[1] = servo_abrir;
    assign led[2] = alarma;
    assign led[3] = reloj_ok;
endmodule
