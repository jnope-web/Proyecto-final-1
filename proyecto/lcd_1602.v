// =============================================================================
// lcd_1602.v
// Con este modulo manejamos la pantalla LCD de 16x2 caracteres (controlador
// HD44780) usando solo 4 lineas de datos (modo de 4 bits) para ahorrar cables.
//
// TEMA DE CLASE: maquina de estados, contadores (retardos), memoria ROM
// (secuencia de arranque) y multiplexor.
//
// Como le hablamos a la pantalla:
//   - RS = 0: lo que enviamos es una ORDEN (borrar, mover cursor...).
//     RS = 1: lo que enviamos es un CARACTER para mostrar.
//   - Ponemos 4 bits en D7..D4 y damos un pulso en E. La pantalla los toma
//     cuando E baja. Un byte completo son dos envios: mitad alta y mitad baja.
//   - Conectamos RW a tierra (solo escribimos, nunca leemos). Asi la
//     pantalla, que va a 5 V, nunca le manda voltaje a la FPGA.
//   - El contraste lo dejamos con un divisor de 10 k (a 5 V) y 1 k (a GND)
//     en el pin 3 de la pantalla; con el pin 3 directo a GND se veian los
//     cuadros de fondo y solo se leia de lado.
//
// Funcionamiento:
//   1. Esperamos 50 ms a que la pantalla encienda.
//   2. Enviamos la secuencia de arranque (pasos 0 a 7, guardados en una ROM).
//   3. Repetimos sin parar: ir a la linea 1, escribir 16 caracteres, ir a la
//      linea 2, escribir 16 caracteres. El caracter de cada posicion se lo
//      pedimos al modulo pantalla.v con las salidas 'fila' y 'col'.
// =============================================================================
module lcd_1602 (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_100us,
    // pines hacia la pantalla
    output reg        lcd_rs,
    output reg        lcd_e,
    output reg  [3:0] lcd_d,              // D7..D4 de la pantalla
    // pedido de caracter al modulo pantalla
    output wire       fila,               // 0 = linea de arriba, 1 = linea de abajo
    output wire [3:0] col,                // columna 0..15
    input  wire [7:0] caracter
);
    // Codificacion de estados
    localparam L_ARRANQUE = 3'b000,       // espera inicial de 50 ms
               L_CARGA    = 3'b001,       // espera 100 us y toma el byte del paso actual
               L_PONE     = 3'b010,       // pone RS y los 4 bits en los pines
               L_E_ALTO   = 3'b011,       // E = 1
               L_E_BAJO   = 3'b100;       // E = 0 y espera

    reg  [2:0] estado;
    reg  [2:0] estado_sig;
    reg  [5:0] paso;                      // paso de la secuencia (0..41)
    reg        mitad;                     // 0 = mitad alta del byte, 1 = mitad baja
    reg  [8:0] cnt;                       // cuenta pulsos de 100 us dentro del estado
    reg  [7:0] byte_r;                    // byte que estamos enviando
    reg        rs_r;

    // -------------------------------------------------------------------
    // ROM de la secuencia: que enviamos en cada paso
    // -------------------------------------------------------------------
    reg [7:0] byte_p;                     // byte del paso
    reg       rs_p;                       // 0 = orden, 1 = caracter
    reg       solo_p;                     // 1 = solo enviamos la mitad alta
    reg [5:0] espera_p;                   // espera despues del envio (x100 us)
    always @(*) begin
        rs_p     = 1'b0;
        solo_p   = 1'b0;
        espera_p = 6'd2;
        case (paso)
            // --- arranque en modo de 4 bits (lo pide el fabricante) ---
            6'd0:  begin byte_p = 8'h30; solo_p = 1'b1; espera_p = 6'd50; end
            6'd1:  begin byte_p = 8'h30; solo_p = 1'b1; espera_p = 6'd10; end
            6'd2:  begin byte_p = 8'h30; solo_p = 1'b1; espera_p = 6'd10; end
            6'd3:  begin byte_p = 8'h20; solo_p = 1'b1; espera_p = 6'd10; end   // pasar a 4 bits
            6'd4:  begin byte_p = 8'h28; espera_p = 6'd10; end   // 2 lineas, letra 5x8
            6'd5:  begin byte_p = 8'h0C; espera_p = 6'd10; end   // pantalla encendida, sin cursor
            6'd6:  begin byte_p = 8'h01; espera_p = 6'd30; end   // borrar pantalla
            6'd7:  begin byte_p = 8'h06; espera_p = 6'd10; end   // escribir de izquierda a derecha
            // --- refresco continuo ---
            6'd8:  begin byte_p = 8'h80; end                     // cursor al inicio de la linea 1
            6'd25: begin byte_p = 8'hC0; end                     // cursor al inicio de la linea 2
            default: begin byte_p = caracter; rs_p = 1'b1; end   // pasos 9..24 y 26..41
        endcase
    end

    // Que caracter le pedimos a pantalla.v
    assign fila = (paso >= 6'd26);
    wire [5:0] resta_col = fila ? (paso - 6'd26) : (paso - 6'd9);
    assign col  = resta_col[3:0];

    // Falta enviar la mitad baja de este byte?
    wire falta_baja = ~solo_p & ~mitad;
    // Espera que necesitamos en L_E_BAJO (entre mitades nos basta un pulso)
    wire [5:0] espera_act = falta_baja ? 6'd0 : espera_p;

    wire fin_arranque = (cnt == 9'd499);                  // 500 x 100 us = 50 ms
    wire fin_espera   = (cnt >= {3'd0, espera_act});

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    //   Estado     Codigo  Condicion                          Siguiente
    //   ARRANQUE   000     pulso y pasaron 50 ms              CARGA
    //   CARGA      001     pulso de 100 us                    PONE
    //   PONE       010     pulso de 100 us                    E_ALTO
    //   E_ALTO     011     pulso de 100 us                    E_BAJO
    //   E_BAJO     100     pulso, espera cumplida y falta     PONE
    //                      la mitad baja del byte
    //                      pulso, espera cumplida y byte      CARGA
    //                      completo
    //   (en cualquier otro caso lo dejamos en el mismo estado)
    // -------------------------------------------------------------------
    always @(*) begin
        case (estado)
            L_ARRANQUE: estado_sig = (tick_100us & fin_arranque) ? L_CARGA  : L_ARRANQUE;
            L_CARGA:    estado_sig =  tick_100us                 ? L_PONE   : L_CARGA;
            L_PONE:     estado_sig =  tick_100us                 ? L_E_ALTO : L_PONE;
            L_E_ALTO:   estado_sig =  tick_100us                 ? L_E_BAJO : L_E_ALTO;
            L_E_BAJO:   estado_sig = ~(tick_100us & fin_espera)  ? L_E_BAJO :
                                      falta_baja                 ? L_PONE   : L_CARGA;
            default:    estado_sig = L_ARRANQUE;
        endcase
    end

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= L_ARRANQUE;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    wire cambia  = (estado != estado_sig);
    wire termina = (estado == L_E_BAJO) & cambia;        // termino un envio de 4 bits

    // contador de tiempo dentro del estado
    wire [8:0] cnt_sig   = cambia ? 9'd0 : (tick_100us ? cnt + 1'b1 : cnt);
    // al terminar un envio: pasar a la mitad baja o al paso siguiente
    wire       mitad_sig = termina ? falta_baja : mitad;
    wire [5:0] paso_mas  = (paso == 6'd41) ? 6'd8 : paso + 1'b1;   // del 41 vuelve al 8 (refresco)
    wire [5:0] paso_sig  = (termina & ~falta_baja) ? paso_mas : paso;
    // Mientras esperamos en CARGA vamos tomando el byte; el que queda es el del
    // ultimo ciclo, cuando pantalla.v ya tuvo tiempo de sobra para responder
    wire       en_carga  = (estado == L_CARGA);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            paso <= 0;  mitad <= 0;  cnt <= 0;  byte_r <= 0;  rs_r <= 0;
            lcd_e <= 1'b0;  lcd_rs <= 1'b0;  lcd_d <= 4'd0;
        end else begin
            cnt    <= cnt_sig;
            mitad  <= mitad_sig;
            paso   <= paso_sig;
            byte_r <= en_carga ? byte_p : byte_r;
            rs_r   <= en_carga ? rs_p   : rs_r;
            // (2) Salidas hacia la pantalla (registradas, sin pulsos falsos)
            lcd_e  <= (estado_sig == L_E_ALTO);
            lcd_rs <= rs_r;
            lcd_d  <= mitad ? byte_r[3:0] : byte_r[7:4];   // multiplexor de mitades
        end
    end
endmodule
