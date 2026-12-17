// =============================================================================
// registros_config.v
// BANCO DE REGISTROS: aqui guardamos la configuracion que damos con el teclado
// (mascota y horario) hasta que la cambie. Antes de guardar revisamos que
// los datos sean validos.
//
// TEMA DE CLASE: registros con habilitacion de escritura (memoria volatil),
// comparadores y conversion BCD-binario.
//
// Los datos llegan y los guardamos en BCD (como los tecleamos).
// Tambien los entregamos en binario para los calculos.
// La entrada 'cargar' sirve para traer los datos desde una memoria externa
// (una EEPROM); como no usamos memoria, la dejamos en 0.
//
// Valores iniciales que escogimos (al encender):
//   gato de 4,5 kg, alimento de 380 kcal/100 g, primera comida 06:00,
//   cada 6 horas, 4 comidas al dia (06:00, 12:00, 18:00 y 00:00).
// =============================================================================
module registros_config (
    input  wire        clk,
    input  wire        rst,
    // ---- escritura de los datos de la mascota ----
    input  wire        esc_mascota,       // pulso de escritura
    input  wire [3:0]  in_especie,        // 1 gato, 2 perro, 3 conejo
    input  wire [11:0] in_peso,           // BCD, 3 digitos: decenas, unidades, decimas de kg
    input  wire [11:0] in_dens,           // BCD, 3 digitos: kcal por 100 g
    // ---- escritura del horario ----
    input  wire        esc_horario,       // pulso de escritura
    input  wire [7:0]  in_hini,           // BCD: hora de la primera comida
    input  wire [7:0]  in_mini,           // BCD: minuto de la primera comida
    input  wire [7:0]  in_interv,         // BCD: cada cuantas horas
    input  wire [3:0]  in_ncom,           // comidas por dia
    // ---- carga desde la memoria (EEPROM) ----
    input  wire        cargar,            // pulso: cargar todo de una vez
    input  wire [3:0]  c_especie,
    input  wire [11:0] c_peso,
    input  wire [11:0] c_dens,
    input  wire [7:0]  c_hini,
    input  wire [7:0]  c_mini,
    input  wire [7:0]  c_interv,
    input  wire [3:0]  c_ncom,
    // ---- respuesta ----
    output reg         aceptado,          // pulso: dato guardado
    output reg         rechazado,         // pulso: dato invalido, no lo guardamos
    // ---- contenido de los registros (BCD) ----
    output reg  [1:0]  especie,
    output reg  [11:0] peso,
    output reg  [11:0] dens,
    output reg  [7:0]  hini,
    output reg  [7:0]  mini,
    output reg  [7:0]  interv,
    output reg  [3:0]  ncom,
    // ---- los mismos datos en binario (para calcular) ----
    output wire [9:0]  peso_bin,
    output wire [9:0]  dens_bin,
    output wire [4:0]  hini_bin,
    output wire [5:0]  mini_bin,
    output wire [4:0]  interv_bin
);
    // -------------------------------------------------------------------
    // Multiplexor de entrada: lo que vamos a revisar viene del teclado o de
    // la memoria
    // -------------------------------------------------------------------
    wire [3:0]  v_especie = cargar ? c_especie : in_especie;
    wire [11:0] v_peso    = cargar ? c_peso    : in_peso;
    wire [11:0] v_dens    = cargar ? c_dens    : in_dens;
    wire [7:0]  v_hini    = cargar ? c_hini    : in_hini;
    wire [7:0]  v_mini    = cargar ? c_mini    : in_mini;
    wire [7:0]  v_interv  = cargar ? c_interv  : in_interv;
    wire [3:0]  v_ncom    = cargar ? c_ncom    : in_ncom;

    // -------------------------------------------------------------------
    // Validacion (logica combinacional)
    // -------------------------------------------------------------------
    // Cada digito BCD debe ser 0..9
    wire peso_dig_ok = (v_peso[11:8] <= 4'd9) & (v_peso[7:4] <= 4'd9) & (v_peso[3:0] <= 4'd9);
    wire dens_dig_ok = (v_dens[11:8] <= 4'd9) & (v_dens[7:4] <= 4'd9) & (v_dens[3:0] <= 4'd9);
    wire int_dig_ok  = (v_interv[7:4] <= 4'd9) & (v_interv[3:0] <= 4'd9);

    // Conversion a binario de lo que queremos guardar
    wire [13:0] vb_dens, vb_interv;
    bcd_a_bin u_vdens (.bcd({4'd0, v_dens}),   .bin(vb_dens));
    bcd_a_bin u_vint  (.bcd({8'd0, v_interv}), .bin(vb_interv));

    wire especie_ok = (v_especie >= 4'd1) & (v_especie <= 4'd3);
    wire peso_ok    = peso_dig_ok & (v_peso != 12'd0);                       // 0,1 a 99,9 kg
    wire dens_ok    = dens_dig_ok & (vb_dens >= 14'd200) & (vb_dens <= 14'd600);
    wire mascota_ok = especie_ok & peso_ok & dens_ok;

    wire hora_ok;
    valida_hora u_vh (.hh(v_hini), .mm(v_mini), .ss(8'h00), .ok(hora_ok));
    wire interv_ok  = int_dig_ok & (vb_interv >= 14'd1) & (vb_interv <= 14'd24);
    wire ncom_ok    = (v_ncom >= 4'd1) & (v_ncom <= 4'd6);

    // Las comidas del dia deben caber en 24 horas: (ncom - 1) * intervalo < 24
    // Armamos el producto con corrimientos y sumas (ncom - 1 vale de 0 a 5).
    wire [7:0] iv = vb_interv[7:0];
    reg  [7:0] ultimo_inicio;
    always @(*) begin
        case (v_ncom)
            4'd1:    ultimo_inicio = 8'd0;
            4'd2:    ultimo_inicio = iv;
            4'd3:    ultimo_inicio = (iv << 1);
            4'd4:    ultimo_inicio = (iv << 1) + iv;
            4'd5:    ultimo_inicio = (iv << 2);
            4'd6:    ultimo_inicio = (iv << 2) + iv;
            default: ultimo_inicio = 8'd255;
        endcase
    end
    wire caben_ok   = (ultimo_inicio < 8'd24);
    wire horario_ok = hora_ok & interv_ok & ncom_ok & caben_ok;

    // -------------------------------------------------------------------
    // Que grabamos (logica combinacional)
    //   - De la memoria cargamos todo, solo si TODO es valido, sin avisar.
    //   - Del teclado: si el dato es valido lo grabamos y avisamos "aceptado";
    //     si no, no lo grabamos y avisamos "rechazado".
    //   - 'cargar' tiene prioridad sobre 'esc_mascota', y esta sobre 'esc_horario'.
    // -------------------------------------------------------------------
    wire todo_ok    = mascota_ok & horario_ok;
    wire pide_masc  = ~cargar & esc_mascota;
    wire pide_hor   = ~cargar & ~esc_mascota & esc_horario;

    wire graba_masc = (cargar & todo_ok) | (pide_masc & mascota_ok);
    wire graba_hor  = (cargar & todo_ok) | (pide_hor  & horario_ok);
    wire acepta     = (pide_masc &  mascota_ok) | (pide_hor &  horario_ok);
    wire rechaza    = (pide_masc & ~mascota_ok) | (pide_hor & ~horario_ok);

    // -------------------------------------------------------------------
    // Los registros: con habilitacion de escritura (reinicio asincrono)
    // -------------------------------------------------------------------
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            especie <= 2'd1;       // gato
            peso    <= 12'h045;    // 4,5 kg
            dens    <= 12'h380;    // 380 kcal / 100 g
            hini    <= 8'h06;      // 06:00
            mini    <= 8'h00;
            interv  <= 8'h06;      // cada 6 horas
            ncom    <= 4'd4;       // 4 comidas
            aceptado  <= 1'b0;
            rechazado <= 1'b0;
        end else begin
            especie   <= graba_masc ? v_especie[1:0] : especie;
            peso      <= graba_masc ? v_peso         : peso;
            dens      <= graba_masc ? v_dens         : dens;
            hini      <= graba_hor  ? v_hini         : hini;
            mini      <= graba_hor  ? v_mini         : mini;
            interv    <= graba_hor  ? v_interv       : interv;
            ncom      <= graba_hor  ? v_ncom         : ncom;
            aceptado  <= acepta;
            rechazado <= rechaza;
        end
    end

    // -------------------------------------------------------------------
    // Salidas en binario
    // -------------------------------------------------------------------
    wire [13:0] b_peso, b_dens, b_hini, b_mini, b_interv;
    bcd_a_bin u_bpeso (.bcd({4'd0, peso}),   .bin(b_peso));
    bcd_a_bin u_bdens (.bcd({4'd0, dens}),   .bin(b_dens));
    bcd_a_bin u_bhini (.bcd({8'd0, hini}),   .bin(b_hini));
    bcd_a_bin u_bmini (.bcd({8'd0, mini}),   .bin(b_mini));
    bcd_a_bin u_bint  (.bcd({8'd0, interv}), .bin(b_interv));

    assign peso_bin   = b_peso[9:0];
    assign dens_bin   = b_dens[9:0];
    assign hini_bin   = b_hini[4:0];
    assign mini_bin   = b_mini[5:0];
    assign interv_bin = b_interv[4:0];
endmodule
