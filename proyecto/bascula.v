// =============================================================================
// bascula.v
// Aqui convertimos las medidas crudas del HX711 en GRAMOS.
//
// TEMA DE CLASE: resta en complemento a 2, extension de signo, registros
// (memoria volatil), registro de desplazamiento de palabras, acumulador,
// corrimiento a la derecha (dividir entre 4), division y maquina de estados.
//
//   gramos = (medida - cero) / K
//
//   cero : medida con el plato vacio. La guardamos al hacer la TARA.
//   K    : cuantas cuentas del HX711 equivalen a 1 gramo. La calculamos en la
//          CALIBRACION con un peso conocido:  K = (medida - cero) / peso_patron
//          (nosotros calibramos con un celular de 190 g).
//   signo: sentido de la celda. Si al poner peso la medida BAJA en vez de
//          subir (celda montada al reves), guardamos signo = 1 e invertimos
//          la resta. Justo eso nos paso: nuestra celda quedo montada al reves
//          y, hasta calibrar, la pantalla marcaba 0 g aunque hubiera peso.
//
// Entregamos dos pesos:
//   gramos      : de la ultima medida (rapido, para cerrar la compuerta)
//   gramos_prom : promedio de las ultimas 4 medidas (estable, para mostrar)
//
// Hacemos las cuentas en tres etapas separadas por registros (promedio,
// resta, valor absoluto). Asi cada etapa es corta y le sobra tiempo dentro
// de un ciclo de reloj de 20 ns.
// =============================================================================
module bascula #(
    parameter K_INICIAL = 16'd420         // valor tipico para una celda de 5 kg
)(
    input  wire        clk,
    input  wire        rst,
    // medidas del HX711
    input  wire [23:0] dato,
    input  wire        listo,
    // ordenes
    input  wire        tara,              // pulso: el peso actual es el cero
    input  wire        calibrar,          // pulso: hay un peso patron en el plato
    input  wire [13:0] peso_patron,       // gramos del peso patron
    // carga desde la memoria (EEPROM) al encender
    input  wire        cargar,
    input  wire [23:0] carga_cero,
    input  wire [15:0] carga_k,
    input  wire        carga_signo,
    // resultados
    output reg  [13:0] gramos,
    output reg  [13:0] gramos_prom,
    output wire        nuevo,             // pulso: gramos y gramos_prom actualizados
    output reg         sin_plato,         // 1 = el peso esta muy por debajo del cero
    // valores de calibracion (para guardarlos)
    output reg  [23:0] cero,
    output reg  [15:0] k,
    output reg         signo,
    output reg         cambio             // pulso: cambio cero, k o signo
);
    // ---- Estados ----
    localparam B_REPOSO   = 3'b000,
               B_INI_INST = 3'b001,       // arranca division: ultima medida / K
               B_ESP_INST = 3'b010,
               B_INI_PROM = 3'b011,       // arranca division: promedio / K
               B_ESP_PROM = 3'b100,
               B_INI_CAL  = 3'b101,       // arranca division: promedio / patron
               B_ESP_CAL  = 3'b110,
               B_PUBLICA  = 3'b111;

    reg  [2:0] estado;
    reg  [2:0] estado_sig;

    // -------------------------------------------------------------------
    // Registro de desplazamiento de palabras: las 4 ultimas medidas
    // -------------------------------------------------------------------
    reg [23:0] m0, m1, m2, m3;
    reg [3:0]  retardo;                   // la medida nueva espera 4 ciclos a las etapas
    reg        hay_muestra;               // llego una medida y falta procesarla
    reg        hay_cal;                   // pidieron calibrar y falta hacerlo
    reg [13:0] patron_r;

    // -------------------------------------------------------------------
    // ETAPA 1: promedio de 4 medidas
    // -------------------------------------------------------------------
    // Extension de signo de 24 a 26 bits (repetimos el bit de signo)
    wire [25:0] e0 = {{2{m0[23]}}, m0};
    wire [25:0] e1 = {{2{m1[23]}}, m1};
    wire [25:0] e2 = {{2{m2[23]}}, m2};
    wire [25:0] e3 = {{2{m3[23]}}, m3};
    // La suma de las 4 la hacemos en dos tiempos: primero por parejas...
    reg  [25:0] s01, s23;
    // ...y luego las dos parejas. Dividir entre 4 = correr 2 bits a la derecha
    // (descartamos los 2 de abajo)
    wire [25:0] suma4 = s01 + s23;
    reg  [23:0] prom;

    // -------------------------------------------------------------------
    // ETAPA 2: restas en complemento a 2 (25 bits para no perder el signo)
    // -------------------------------------------------------------------
    reg  [24:0] dif_inst;                 // ultima medida - cero
    reg  [24:0] dif_prom;                 // promedio      - cero

    // -------------------------------------------------------------------
    // ETAPA 3: valor absoluto y peso en cuentas
    // -------------------------------------------------------------------
    // Valor absoluto: si es negativo, complemento a 2 (invertir y sumar 1)
    wire [24:0] abs_inst = dif_inst[24] ? (~dif_inst + 25'd1) : dif_inst;
    wire [24:0] abs_prom = dif_prom[24] ? (~dif_prom + 25'd1) : dif_prom;
    // El peso es "negativo" si la diferencia va en sentido contrario al de la celda
    wire neg_inst = (abs_inst != 25'd0) & (dif_inst[24] != signo);
    wire neg_prom = (abs_prom != 25'd0) & (dif_prom[24] != signo);

    reg  [23:0] cuentas_inst;             // peso en cuentas (nunca negativo)
    reg  [23:0] cuentas_prom;
    reg  [23:0] abs_prom_r;               // para la calibracion
    reg         falta_plato;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            s01 <= 0;  s23 <= 0;  prom <= 0;  dif_inst <= 0;  dif_prom <= 0;
            cuentas_inst <= 0;  cuentas_prom <= 0;  abs_prom_r <= 0;  falta_plato <= 0;
        end else begin
            // etapa 1
            s01          <= e0 + e1;
            s23          <= e2 + e3;
            prom         <= suma4[25:2];
            // etapa 2
            dif_inst     <= {m0[23],   m0}   - {cero[23], cero};
            dif_prom     <= {prom[23], prom} - {cero[23], cero};
            // etapa 3 (si baja del cero tomamos 0)
            cuentas_inst <= neg_inst ? 24'd0 : abs_inst[23:0];
            cuentas_prom <= neg_prom ? 24'd0 : abs_prom[23:0];
            abs_prom_r   <= abs_prom[23:0];
            // Plato ausente: el promedio esta mas de 16 g por debajo del cero.
            // 16*K lo hacemos con un corrimiento de 4 bits a la izquierda.
            falta_plato  <= neg_prom & (abs_prom[23:0] > {4'd0, k, 4'd0});
        end
    end

    // -------------------------------------------------------------------
    // Un solo divisor para las tres divisiones (multiplexor en las entradas)
    // -------------------------------------------------------------------
    wire div_inicio = (estado == B_INI_INST) | (estado == B_INI_PROM) | (estado == B_INI_CAL);

    reg  [23:0] div_a, div_b;
    always @(*) begin
        case (estado)
            B_INI_PROM: begin div_a = cuentas_prom;  div_b = {8'd0, k};         end
            B_INI_CAL:  begin div_a = abs_prom_r;    div_b = {10'd0, patron_r}; end
            default:    begin div_a = cuentas_inst;  div_b = {8'd0, k};         end
        endcase
    end

    wire [23:0] div_coc;
    wire [23:0] div_res;
    wire        div_listo;

    divisor #(.N(24)) u_div (
        .clk(clk), .rst(rst),
        .inicio(div_inicio), .dividendo(div_a), .divisor_in(div_b),
        .cociente(div_coc), .residuo(div_res), .listo(div_listo)
    );

    // Limitamos a 9999 g (lo que cabe en 4 digitos)
    wire [13:0] coc_lim = (div_coc > 24'd9999) ? 14'd9999 : div_coc[13:0];

    // -------------------------------------------------------------------
    // (1) Logica de transicion de estados
    //   Estado     Codigo  Condicion                  Siguiente
    //   REPOSO     000     pidieron calibrar          INI_CAL   (prioridad)
    //                      llego una medida           INI_INST
    //   INI_INST   001     siempre                    ESP_INST
    //   ESP_INST   010     division lista             INI_PROM
    //   INI_PROM   011     siempre                    ESP_PROM
    //   ESP_PROM   100     division lista             PUBLICA
    //   INI_CAL    101     siempre                    ESP_CAL
    //   ESP_CAL    110     division lista             REPOSO
    //   PUBLICA    111     siempre                    REPOSO
    // -------------------------------------------------------------------
    always @(*) begin
        case (estado)
            B_REPOSO:   estado_sig = hay_cal     ? B_INI_CAL  :
                                     hay_muestra ? B_INI_INST : B_REPOSO;
            B_INI_INST: estado_sig = B_ESP_INST;
            B_ESP_INST: estado_sig = div_listo   ? B_INI_PROM : B_ESP_INST;
            B_INI_PROM: estado_sig = B_ESP_PROM;
            B_ESP_PROM: estado_sig = div_listo   ? B_PUBLICA  : B_ESP_PROM;
            B_INI_CAL:  estado_sig = B_ESP_CAL;
            B_ESP_CAL:  estado_sig = div_listo   ? B_REPOSO   : B_ESP_CAL;
            default:    estado_sig = B_REPOSO;              // PUBLICA
        endcase
    end

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= B_REPOSO;
        else     estado <= estado_sig;
    end

    // (2) Logica de salida
    assign nuevo = (estado == B_PUBLICA);

    // -------------------------------------------------------------------
    // Camino de datos: siguiente valor de cada registro
    // -------------------------------------------------------------------
    wire fin_inst = (estado == B_ESP_INST) & div_listo;
    wire fin_prom = (estado == B_ESP_PROM) & div_listo;
    wire fin_cal  = (estado == B_ESP_CAL)  & div_listo;
    // Calibracion: K = cuentas del peso patron / gramos del peso patron.
    // Solo la aceptamos si K quedo entre 1 y 65535.
    wire k_valido = fin_cal & (div_coc != 24'd0) & (div_coc[23:16] == 8'd0);
    wire pide_cal = calibrar & (peso_patron != 14'd0);

    // La medida nueva espera 4 ciclos a que las etapas terminen, y luego la procesamos
    wire [3:0]  retardo_sig = {retardo[2:0], listo};
    wire        muestra_sig = (estado == B_INI_INST) ? 1'b0 : (hay_muestra | retardo[3]);
    wire        cal_sig     = (estado == B_INI_CAL)  ? 1'b0 : (hay_cal | pide_cal);

    // Multiplexores con prioridad: la carga desde la memoria gana; luego la
    // tara o la calibracion
    wire [23:0] cero_sig  = cargar ? carga_cero : (tara ? prom : cero);
    wire [15:0] k_sig     = (cargar & (carga_k != 16'd0)) ? carga_k :
                            k_valido ? div_coc[15:0] : k;
    wire        signo_sig = cargar ? carga_signo : (k_valido ? dif_prom[24] : signo);   // 1 si con peso la medida baja

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            m0 <= 0;  m1 <= 0;  m2 <= 0;  m3 <= 0;
            retardo <= 0;  hay_muestra <= 0;  hay_cal <= 0;  patron_r <= 0;
            gramos <= 0;  gramos_prom <= 0;  sin_plato <= 0;
            cero <= 0;  k <= K_INICIAL;  signo <= 0;  cambio <= 0;
        end else begin
            // Registro de desplazamiento de palabras: entra cada medida nueva
            m0 <= listo ? dato : m0;
            m1 <= listo ? m0   : m1;
            m2 <= listo ? m1   : m2;
            m3 <= listo ? m2   : m3;
            retardo     <= retardo_sig;
            hay_muestra <= muestra_sig;
            hay_cal     <= cal_sig;
            patron_r    <= pide_cal ? peso_patron : patron_r;
            // Resultados de las divisiones
            gramos      <= fin_inst ? coc_lim     : gramos;
            gramos_prom <= fin_prom ? coc_lim     : gramos_prom;
            sin_plato   <= fin_prom ? falta_plato : sin_plato;
            // Calibracion, tara y carga desde la memoria
            cero        <= cero_sig;
            k           <= k_sig;
            signo       <= signo_sig;
            cambio      <= k_valido | tara;      // pulso: cambio cero, k o signo
        end
    end
endmodule
