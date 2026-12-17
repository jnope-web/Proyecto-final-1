// =============================================================================
// teclado_4x4.v
// Con este modulo leemos el teclado matricial de 16 teclas.
//
// TEMA DE CLASE: contador, decodificador (activa una columna a la vez),
// codificador con prioridad (que fila se presiono), antirrebote con
// contador, memoria ROM (que tecla es) y maquina de estados (Moore).
//
// El teclado es una rejilla de 4 filas x 4 columnas. Al oprimir una tecla se
// unen su fila y su columna. Para saber cual es:
//   - A las filas les activamos la resistencia interna hacia 3,3 V (leen 1 si
//     nadie las toca).
//   - Ponemos UNA columna en 0 y dejamos las demas "sueltas" (alta impedancia).
//   - Si alguna fila lee 0, la tecla oprimida esta en esa fila y esa columna.
//   - Repetimos con la columna siguiente, una cada milisegundo.
//
// Antirrebote: solo aceptamos una tecla si la leemos igual en 5 barridos
// seguidos (20 ms), y avisamos UNA sola vez hasta que la suelten.
// En la prueba del paso 3 vimos que la columna 3 (teclas 3, 6, 9 y #) no
// respondia: era un cable flojo en el n.7 del conector, no el codigo.
//
// Codigo de tecla que entrega:  0..9 = numeros, 10 = A, 11 = B, 12 = C,
//                               13 = D, 14 = *, 15 = #
//
// Maquina de estados:  BARRE = 00 -> CARGA = 01 -> AVISA = 10 -> SUELTA = 11
//   Entradas: C = tecla confirmada (la misma en 5 barridos seguidos)
//             L = teclado libre    (5 barridos seguidos sin tecla)
//
//   S1 S0  C L | S1' S0'          (1) S1' = ~S1.S0 + S1.~S0 + S1.~L
//   0  0   0 x |  0   0               S0' = ~S1.~S0.C + S1.~S0 + S1.~L
//   0  0   1 x |  0   1
//   0  1   x x |  1   0           (2) tecla_lista = S1.~S0      (AVISA)
//   1  0   x x |  1   1               guardar     = ~S1.~S0.C   (BARRE -> CARGA)
//   1  1   x 0 |  1   1
//   1  1   x 1 |  0   0
// =============================================================================
module teclado_4x4 (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_1ms,
    input  wire [3:0] fila,               // filas (entradas con pull-up)
    output wire [3:0] col,                // columnas (0 o alta impedancia)
    output reg  [3:0] tecla,              // codigo de la tecla
    output wire       tecla_lista         // pulso: se oprimio una tecla
);
    // Codificacion de estados
    localparam K_BARRE  = 2'b00,          // recorre las columnas
               K_CARGA  = 2'b01,          // tecla confirmada: guardamos su codigo
               K_AVISA  = 2'b10,          // avisa una vez (el codigo ya lleva un ciclo quieto)
               K_SUELTA = 2'b11;          // espera a que suelten la tecla

    reg  [1:0] estado;
    wire [1:0] estado_sig;
    reg  [1:0] columna;                   // columna activa (contador 0..3)
    reg        vista;                     // en este barrido se vio una tecla
    reg  [3:0] pos_vista;                 // {fila, columna} de la tecla vista
    reg  [3:0] pos_ant;                   // la del barrido anterior
    reg  [2:0] repetidas;                 // barridos seguidos con la misma tecla

    // Sincronizador de las filas (dos flip-flops D)
    reg [3:0] fila_a, fila_s;
    always @(posedge clk) begin
        fila_a <= fila;
        fila_s <= fila_a;
    end

    // -------------------------------------------------------------------
    // Logica combinacional del teclado
    // -------------------------------------------------------------------
    // Decodificador 2 a 4 con salidas de tres estados: solo la columna
    // activa la ponemos en 0; las otras las dejamos en alta impedancia (Z)
    assign col[0] = (columna == 2'd0) ? 1'b0 : 1'bz;
    assign col[1] = (columna == 2'd1) ? 1'b0 : 1'bz;
    assign col[2] = (columna == 2'd2) ? 1'b0 : 1'bz;
    assign col[3] = (columna == 2'd3) ? 1'b0 : 1'bz;

    // Codificador con prioridad: numero de la fila que esta en 0
    // (fila 0 tiene prioridad; las filas activas valen 0)
    //   num_fila[1] = f0.f1            num_fila[0] = f0.(~f1 + f2)
    wire       alguna_fila = ~(fila_s[0] & fila_s[1] & fila_s[2] & fila_s[3]);
    wire [1:0] num_fila;
    assign num_fila[1] = fila_s[0] & fila_s[1];
    assign num_fila[0] = fila_s[0] & (~fila_s[1] | fila_s[2]);

    wire fin_col     = (columna == 2'd3);
    wire fin_barrido = tick_1ms & fin_col;

    // Lo visto en el barrido, contando tambien la columna que leemos ahora
    wire       vista_total = vista | alguna_fila;
    wire [3:0] pos_total   = vista ? pos_vista : {num_fila, columna};
    wire       misma       = vista_total & (pos_total == pos_ant);
    wire       rep_4       = (repetidas == 3'd4);

    // Entradas de la maquina de estados
    wire confirmada = fin_barrido & misma & rep_4;           // C
    wire libre      = fin_barrido & ~vista_total & rep_4;    // L

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    // -------------------------------------------------------------------
    assign estado_sig[1] = (~estado[1] & estado[0]) | (estado[1] & ~estado[0]) | (estado[1] & ~libre);
    assign estado_sig[0] = (~estado[1] & ~estado[0] & confirmada) | (estado[1] & ~estado[0]) | (estado[1] & ~libre);

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= K_BARRE;
        else     estado <= estado_sig;
    end

    // -------------------------------------------------------------------
    // (2) Logica de salida
    // -------------------------------------------------------------------
    wire en_barre   = ~estado[1] & ~estado[0];
    assign tecla_lista = estado[1] & ~estado[0];
    wire guardar    = en_barre & confirmada;

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    // Primera tecla vista en este barrido (en una columna que no es la ultima)
    wire captura = tick_1ms & ~fin_col & alguna_fila & ~vista;

    // Contador de barridos: en BARRE cuenta barridos con la MISMA tecla (hasta 4);
    // en los demas estados cuenta barridos SIN tecla y vuelve a 0 al llegar a 4
    wire [2:0] rep_mas1   = repetidas + 1'b1;
    wire [2:0] rep_barre  = misma ? (rep_4 ? repetidas : rep_mas1) : 3'd0;
    wire [2:0] rep_soltar = ~vista_total ? (rep_4 ? 3'd0 : rep_mas1) : 3'd0;
    wire [2:0] rep_cuenta = en_barre ? rep_barre : rep_soltar;

    wire [1:0] columna_sig = tick_1ms ? columna + 1'b1 : columna;       // siguiente columna
    wire       vista_sig   = fin_barrido ? 1'b0 : (captura ? 1'b1 : vista);
    wire [3:0] pvista_sig  = captura ? {num_fila, columna} : pos_vista;
    wire [3:0] pant_sig    = fin_barrido ? pos_total : pos_ant;
    wire [2:0] rep_sig     = fin_barrido ? rep_cuenta :
                             (tecla_lista & ~tick_1ms) ? 3'd0 : repetidas;

    // ROM: que tecla hay en cada posicion {fila, columna}
    //            col0  col1  col2  col3
    //   fila0     1     2     3     A
    //   fila1     4     5     6     B
    //   fila2     7     8     9     C
    //   fila3     *     0     #     D
    reg [3:0] codigo;
    always @(*) begin
        case (pos_total)
            4'b00_00: codigo = 4'd1;    4'b00_01: codigo = 4'd2;
            4'b00_10: codigo = 4'd3;    4'b00_11: codigo = 4'd10;   // A
            4'b01_00: codigo = 4'd4;    4'b01_01: codigo = 4'd5;
            4'b01_10: codigo = 4'd6;    4'b01_11: codigo = 4'd11;   // B
            4'b10_00: codigo = 4'd7;    4'b10_01: codigo = 4'd8;
            4'b10_10: codigo = 4'd9;    4'b10_11: codigo = 4'd12;   // C
            4'b11_00: codigo = 4'd14;   4'b11_01: codigo = 4'd0;    // *, 0
            4'b11_10: codigo = 4'd15;   4'b11_11: codigo = 4'd13;   // #, D
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            columna <= 0;  vista <= 0;  pos_vista <= 0;  pos_ant <= 0;  repetidas <= 0;  tecla <= 0;
        end else begin
            columna   <= columna_sig;
            vista     <= vista_sig;
            pos_vista <= pvista_sig;
            pos_ant   <= pant_sig;
            repetidas <= rep_sig;
            tecla     <= guardar ? codigo : tecla;
        end
    end
endmodule
