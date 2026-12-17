// =============================================================================
// racion.v
// EL CALCULO PRINCIPAL DEL PROYECTO: aqui calculamos cuantos gramos de comida
// necesita la mascota por dia y cuantos gramos servimos en cada comida.
//
// TEMA DE CLASE: suma, multiplicacion, division, corrimientos, memoria ROM,
// multiplexor y maquina de estados que usa un multiplicador y un divisor.
//
// Formulas (ver la guia, seccion 2):
//   Gato  : gramos_dia = (30*peso + 70) * 1,2 / (kcal por gramo)
//   Perro : gramos_dia = (30*peso + 70) * 1,6 / (kcal por gramo)
//   Conejo: gramos_dia = 25 * peso
//   porcion = gramos_dia / numero_de_comidas
//
// Con numeros enteros (peso10 = peso en decimas de kilo, dens = kcal/100 g):
//   Gato  : gramos_dia = (3*peso10 + 70) * 120 / dens
//   Perro : gramos_dia = (3*peso10 + 70) * 160 / dens
//   Conejo: gramos_dia =  peso10         *  25 / 10
// Nos dimos cuenta de que las tres tienen la misma forma:
//   gramos_dia = X * M / DV
// asi que nos bastan un solo multiplicador y un solo divisor para todas.
// =============================================================================
module racion (
    input  wire        clk,
    input  wire        rst,
    input  wire        calcular,          // pulso: hacer el calculo
    input  wire [1:0]  especie,           // 1 = gato, 2 = perro, 3 = conejo
    input  wire [9:0]  peso10,            // peso en decimas de kg (45 = 4,5 kg)
    input  wire [9:0]  dens,              // kcal por cada 100 g de alimento
    input  wire [2:0]  ncom,              // comidas por dia
    output reg  [13:0] gramos_dia,
    output reg  [13:0] porcion,
    output wire        listo              // pulso: resultados actualizados
);
    localparam GATO   = 2'd1,
               PERRO  = 2'd2,
               CONEJO = 2'd3;

    // Codificacion de estados: van en orden, uno detras de otro
    localparam R_REPOSO   = 3'b000,
               R_MULT     = 3'b001,       // arranca el multiplicador
               R_ESP_MULT = 3'b010,       // espera el producto
               R_DIV1     = 3'b011,       // arranca division 1 (gramos por dia)
               R_ESP_DIV1 = 3'b100,
               R_DIV2     = 3'b101,       // arranca division 2 (porcion)
               R_ESP_DIV2 = 3'b110,
               R_FIN      = 3'b111;

    reg  [2:0] estado;
    wire [2:0] estado_sig;

    // -------------------------------------------------------------------
    // Logica combinacional: preparar los operandos X, M y DV
    // -------------------------------------------------------------------
    // 3*peso10 lo hacemos con un corrimiento y una suma: 3x = 2x + x
    wire [11:0] triple = {1'b0, peso10, 1'b0} + {2'b00, peso10};
    wire [11:0] rer    = triple + 12'd70;                 // energia en reposo

    // Multiplexor: que entra al multiplicador segun la especie
    wire [15:0] op_x = (especie == CONEJO) ? {6'd0, peso10} : {4'd0, rer};

    // ROM pequena: constante M de cada especie
    reg [15:0] op_m;
    always @(*) begin
        case (especie)
            GATO:    op_m = 16'd120;      // factor 1,2 (x100)
            PERRO:   op_m = 16'd160;      // factor 1,6 (x100)
            CONEJO:  op_m = 16'd25;       // 25 g por kg
            default: op_m = 16'd120;
        endcase
    end

    // Divisor de la primera division (lo protegemos contra el cero)
    wire [9:0]  dens_ok = (dens == 10'd0) ? 10'd1 : dens;
    wire [23:0] op_dv   = (especie == CONEJO) ? 24'd10 : {14'd0, dens_ok};

    // Divisor de la segunda division (minimo 1 comida)
    wire [2:0]  ncom_ok = (ncom == 3'd0) ? 3'd1 : ncom;

    // -------------------------------------------------------------------
    // Multiplicador y divisor (instanciacion por nombre)
    // -------------------------------------------------------------------
    wire        mult_inicio = (estado == R_MULT);
    wire [31:0] mult_prod;
    wire        mult_listo;

    multiplicador #(.N(16)) u_mult (
        .clk(clk), .rst(rst),
        .inicio(mult_inicio), .a(op_x), .b(op_m),
        .producto(mult_prod), .listo(mult_listo)
    );

    wire        div_inicio = (estado == R_DIV1) | (estado == R_DIV2);
    // Multiplexor de operandos del divisor segun el estado
    wire [23:0] div_a = (estado == R_DIV1) ? mult_prod[23:0] : {10'd0, gramos_dia};
    wire [23:0] div_b = (estado == R_DIV1) ? op_dv           : {21'd0, ncom_ok};
    wire [23:0] div_coc;
    wire [23:0] div_res;
    wire        div_listo;

    divisor #(.N(24)) u_div (
        .clk(clk), .rst(rst),
        .inicio(div_inicio), .dividendo(div_a), .divisor_in(div_b),
        .cociente(div_coc), .residuo(div_res), .listo(div_listo)
    );

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    // Numeramos los estados en el orden en que los recorremos, asi que la
    // maquina es un CONTADOR CON HABILITACION: avanza (+1) cuando vale 1 la
    // condicion del estado actual, y de FIN (111) pasa a REPOSO (000) al sumar 1.
    //
    //   Estado        Codigo  Avanza cuando
    //   REPOSO        000     calcular
    //   MULT          001     siempre
    //   ESP_MULT      010     mult_listo
    //   DIV1          011     siempre
    //   ESP_DIV1      100     div_listo
    //   DIV2          101     siempre
    //   ESP_DIV2      110     div_listo
    //   FIN           111     siempre
    //
    //   avanza = S0 + ~S2.~S1.calcular + ~S2.S1.mult_listo + S2.div_listo
    //   (los estados impares avanzan siempre; los pares esperan su condicion)
    // -------------------------------------------------------------------
    wire avanza = estado[0]
                | (~estado[2] & ~estado[1] & calcular)
                | (~estado[2] &  estado[1] & mult_listo)
                | ( estado[2] & div_listo);
    assign estado_sig = estado + {2'b00, avanza};

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= R_REPOSO;
        else     estado <= estado_sig;
    end

    // (2) Logica de salida
    assign listo = (estado == R_FIN);

    // -------------------------------------------------------------------
    // Registros de resultado
    // -------------------------------------------------------------------
    // Resultado de la division 1 (lo limitamos a 9999 g, lo que cabe en pantalla)
    wire [13:0] coc_lim  = (div_coc > 24'd9999) ? 14'd9999 : div_coc[13:0];
    wire [13:0] gdia_sig = ((estado == R_ESP_DIV1) & div_listo) ? coc_lim       : gramos_dia;
    wire [13:0] porc_sig = ((estado == R_ESP_DIV2) & div_listo) ? div_coc[13:0] : porcion;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            gramos_dia <= 0;
            porcion    <= 0;
        end else begin
            gramos_dia <= gdia_sig;
            porcion    <= porc_sig;
        end
    end
endmodule
