// =============================================================================
// comedero_final.v   --  MODULO SUPERIOR DEL PROYECTO
// Nuestro comedero con teclado 4x4, pantalla LCD, bascula (HX711), servo,
// buzzer y LED. Usamos el reloj interno (contadores de decadas); decidimos
// dejar por fuera el ESP32 y el DS3231. La configuracion queda en registros
// de la FPGA (la perdemos al apagar).
//
// En este archivo solo conectamos los pines de la tarjeta con:
//   reset_arranque -> senal de reinicio
//   base_tiempos   -> pulsos de 10 us, 100 us, 1 ms, 100 ms y 1 s
//   reloj_interno  -> la hora
//   nucleo         -> todo lo demas
//
// En los parametros de abajo dejamos los ajustes que podemos cambiar sin
// tocar el resto del diseno.
// =============================================================================
module comedero_final #(
    parameter CICLOS_10US    = 500,       // no cambiar (reloj de 50 MHz)
    parameter BITS_RESET     = 20,        // no cambiar
    parameter SERVO_CENTRO   = 150,       // servo MG996R de giro continuo: pulso detenido (x10 us), lo medimos
    parameter SERVO_VEL      = 40,        // pulso al girar = centro +/- VEL (x10 us)
    parameter SERVO_T_MS     = 1300,      // ms de giro para abrir o cerrar la compuerta
    parameter K_INICIAL      = 420,       // cuentas del HX711 por gramo (ver calibracion)
    parameter ZUMB_PASIVO    = 0,         // 1 si el buzzer solo hace "clic"
    parameter ANTICIPO_G     = 12,        // cerramos 12 g antes: la comida sigue cayendo mientras el servo cierra (1,3 s)
    parameter TOLERANCIA_G   = 3,         // error aceptado en la porcion
    parameter LED_ACTIVO_BAJO = 1         // los LED de la tarjeta encienden con 0
)(
    input  wire       clk_50m,            // PIN_23  : reloj de 50 MHz de la tarjeta
    input  wire       boton_reset_n,      // PIN_125 : boton RESET (0 al oprimir)
    // teclado 4x4
    input  wire [3:0] tec_fila,
    output wire [3:0] tec_col,
    // pantalla LCD (modo 4 bits)
    output wire       lcd_rs,
    output wire       lcd_e,
    output wire [3:0] lcd_d,
    // sensor de peso HX711
    input  wire       hx_dout,
    output wire       hx_sck,
    // servomotor
    output wire       servo,
    // buzzer y LEDs de las tarjetas
    output wire       zumbador_n,         // PIN_1 : suena con 0
    output wire [3:0] led
);
    wire rst;
    reset_arranque #(.BITS(BITS_RESET)) u_reset (
        .clk(clk_50m), .boton_n(boton_reset_n), .rst(rst)
    );

    wire tick_10us, tick_100us, tick_1ms, tick_100ms, tick_1s;
    base_tiempos #(.CICLOS_10US(CICLOS_10US)) u_tiempos (
        .clk(clk_50m), .rst(rst),
        .tick_10us(tick_10us), .tick_100us(tick_100us), .tick_1ms(tick_1ms),
        .tick_100ms(tick_100ms), .tick_1s(tick_1s)
    );

    // ---- Reloj interno ----
    wire [7:0] hora, minuto, segundo;
    wire       ajustado;
    wire       poner_hora;
    wire [7:0] nueva_hora, nueva_min, nueva_seg;

    reloj_interno u_reloj (
        .clk(clk_50m), .rst(rst), .tick_1s(tick_1s),
        .poner(poner_hora), .nueva_hora(nueva_hora), .nueva_min(nueva_min), .nueva_seg(nueva_seg),
        .hora(hora), .minuto(minuto), .segundo(segundo), .ajustado(ajustado)
    );

    // ---- Nucleo ----
    wire         zumb;
    wire [3:0]   led_int;

    nucleo #(
        .SERVO_CENTRO(SERVO_CENTRO), .SERVO_VEL(SERVO_VEL), .SERVO_T_MS(SERVO_T_MS),
        .K_INICIAL(K_INICIAL), .ZUMB_PASIVO(ZUMB_PASIVO),
        .ANTICIPO_G(ANTICIPO_G), .TOLERANCIA_G(TOLERANCIA_G)
    ) u_nucleo (
        .clk(clk_50m), .rst(rst),
        .tick_10us(tick_10us), .tick_100us(tick_100us), .tick_1ms(tick_1ms), .tick_1s(tick_1s),
        .tec_fila(tec_fila), .tec_col(tec_col),
        .lcd_rs(lcd_rs), .lcd_e(lcd_e), .lcd_d(lcd_d),
        .hx_dout(hx_dout), .hx_sck(hx_sck),
        .servo(servo),
        .zumb(zumb), .led(led_int),
        .hora(hora), .minuto(minuto), .segundo(segundo), .reloj_ok(ajustado),
        .poner_hora(poner_hora),
        .nueva_hora(nueva_hora), .nueva_min(nueva_min), .nueva_seg(nueva_seg)
    );

    // El buzzer del DVK601 suena con 0 (transistor PNP)
    assign zumbador_n = ~zumb;
    // Los LED de la tarjeta encienden con 0
    assign led = (LED_ACTIVO_BAJO != 0) ? ~led_int : led_int;
endmodule
