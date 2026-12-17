// =============================================================================
// pantalla.v
// Aqui decidimos que caracter va en cada posicion de la pantalla LCD
// (2 lineas de 16 caracteres) segun el menu en que estemos y los
// datos actuales.
//
// TEMA DE CLASE: memoria ROM (los textos fijos), multiplexores, corrimiento
// (para escoger un caracter de la linea) y codigo ASCII. Es casi todo
// combinacional; solo le pusimos un registro en la mitad del camino (entre
// el paso 2 y el paso 3) para que cada mitad tenga un ciclo de reloj completo.
//
// Lo hicimos en tres pasos:
//   1. Con el menu, la linea y el estado del comedero escogemos una PLANTILLA.
//   2. La ROM entrega el texto fijo de esa plantilla (16 caracteres = 128 bits).
//      Para sacar el caracter de la columna 'col' corremos el texto col*8
//      bits a la izquierda y tomamos los 8 bits de arriba.
//   3. En las posiciones donde va un dato (hora, gramos...), un multiplexor
//      reemplaza el caracter fijo por el digito. Volvemos ASCII un digito
//      BCD poniendole un 3 adelante (5 -> 0x35 = '5').
// =============================================================================
module pantalla (
    input  wire        clk,
    // lo que nos pide lcd_1602
    input  wire        fila,              // 0 = linea de arriba, 1 = linea de abajo
    input  wire [3:0]  col,               // columna 0..15
    // menu actual
    input  wire [4:0]  pantalla_id,
    input  wire [15:0] ent,               // digitos que estamos tecleando
    input  wire [2:0]  msg,
    // datos (todos en BCD)
    input  wire [7:0]  hora, minuto, segundo,
    input  wire        reloj_ok,
    input  wire [15:0] plato,
    input  wire [15:0] porcion,
    input  wire [15:0] gramos_dia,
    input  wire [15:0] entregado,
    input  wire [1:0]  especie,
    input  wire [7:0]  interv,
    input  wire [3:0]  ncom,
    input  wire [7:0]  prox_h, prox_m,
    input  wire [19:0] k,
    input  wire        demo,
    // estado del dispensador
    input  wire        ocupado,
    input  wire        alarma,
    input  wire [2:0]  resultado,
    input  wire        muestra_res,       // mostrar el resultado del ultimo servicio
    // respuesta
    output reg  [7:0]  caracter
);
    // Menus (los mismos numeros que los estados de interfaz_teclado.v)
    localparam U_PRINCIPAL = 5'd0;
    localparam U_INFO = 5'd1;
    localparam U_ESPECIE = 5'd2;
    localparam U_PESO = 5'd3;
    localparam U_DENS = 5'd4;
    localparam U_HINI = 5'd5;
    localparam U_INTERV = 5'd6;
    localparam U_NCOM = 5'd7;
    localparam U_RELOJ = 5'd8;
    localparam U_SERVICIO = 5'd9;
    localparam U_PATRON = 5'd10;
    localparam U_ESPERA = 5'd11;
    localparam U_MENSAJE = 5'd12;

    // -------------------------------------------------------------------
    // Paso 1: escoger la plantilla
    // -------------------------------------------------------------------
    // Pantalla principal. Linea 1: hora (o "--:--:--" si el reloj no funciona).
    // Linea 2, con prioridad: sirviendo > alarmas > resultado reciente > normal
    wire [4:0] pl_linea1 = reloj_ok ? 5'd0 : 5'd1;
    wire [4:0] pl_linea2 = ocupado                             ? 5'd3 :   // SIRVIENDO
                           (alarma & (resultado == 3'd3))      ? 5'd4 :   // TOLVA VACIA
                           (alarma & (resultado == 3'd5))      ? 5'd5 :   // ERROR BASCULA
                           alarma                              ? 5'd6 :   // FALTA PLATO
                           (muestra_res & (resultado == 3'd1)) ? 5'd7 :   // SERVIDO
                           (muestra_res & (resultado == 3'd2)) ? 5'd8 :   // PLATO YA SERVIDO
                           (muestra_res & (resultado == 3'd4)) ? 5'd9 :   // INCOMPLETO
                                                                 5'd2;    // especie y proxima comida

    reg [4:0] pl;
    always @(*) begin
        case (pantalla_id)
            U_PRINCIPAL: pl = fila ? pl_linea2 : pl_linea1;
            U_INFO:     pl = fila ? 5'd11 : 5'd10;
            U_ESPECIE:  pl = fila ? 5'd13 : 5'd12;
            U_PESO:     pl = fila ? 5'd15 : 5'd14;
            U_DENS:     pl = fila ? 5'd17 : 5'd16;
            U_HINI:     pl = fila ? 5'd19 : 5'd18;
            U_INTERV:   pl = fila ? 5'd21 : 5'd20;
            U_NCOM:     pl = fila ? 5'd23 : 5'd22;
            U_RELOJ:    pl = fila ? 5'd19 : 5'd24;
            U_SERVICIO: pl = fila ? 5'd26 : 5'd25;
            U_PATRON:   pl = fila ? 5'd28 : 5'd27;
            U_ESPERA:   pl = fila ? 5'd31 : 5'd30;
            U_MENSAJE:  pl = fila ? 5'd31 : 5'd29;
            default:    pl = 5'd31;
        endcase
    end

    // -------------------------------------------------------------------
    // Paso 2: ROM de textos (cada uno tiene exactamente 16 caracteres)
    // -------------------------------------------------------------------
    reg [127:0] texto;
    always @(*) begin
        case (pl)
            5'd0:  texto = "00:00:00 P=0000g";
            5'd1:  texto = "--:--:-- P=0000g";
            5'd2:  texto = "GAT 0000g >00:00";
            5'd3:  texto = "SIRVIENDO  0000g";
            5'd4:  texto = "TOLVA VACIA (#) ";
            5'd5:  texto = "ERROR BASCULA(#)";
            5'd6:  texto = "FALTA PLATO (#) ";
            5'd7:  texto = "SERVIDO    0000g";
            5'd8:  texto = "PLATO YA SERVIDO";
            5'd9:  texto = "INCOMPLETO 0000g";
            5'd10: texto = "DIA 0000g x0 c00";
            5'd11: texto = "K=00000 DEMO:NO ";
            5'd12: texto = "1=GATO  2=PERRO ";
            5'd13: texto = "3=CONEJO  *=SALE";
            5'd14: texto = "PESO MASCOTA kg ";
            5'd15: texto = "  00.0   #=OK   ";
            5'd16: texto = "KCAL POR 100 g  ";
            5'd17: texto = "  000    #=OK   ";
            5'd18: texto = "1a COMIDA (HHMM)";
            5'd19: texto = "  00:00  #=OK   ";
            5'd20: texto = "CADA CUANTAS H? ";
            5'd21: texto = "  00     #=OK   ";
            5'd22: texto = "COMIDAS POR DIA ";
            5'd23: texto = "  0      #=OK   ";
            5'd24: texto = "HORA ACTUAL HHMM";
            5'd25: texto = "1=TARA 2=CALIBRA";
            5'd26: texto = "3=DEMO   *=SALE ";
            5'd27: texto = "PESO PATRON (g) ";
            5'd28: texto = " 0000    #=OK   ";
            5'd29: begin
                case (msg)
                    3'd0:    texto = "    GUARDADO    ";
                    3'd1:    texto = " DATO NO VALIDO ";
                    3'd2:    texto = "   TARA LISTA   ";
                    3'd3:    texto = "  CALIBRANDO... ";
                    3'd4:    texto = " DEMO ENCENDIDO ";
                    3'd5:    texto = "  DEMO APAGADO  ";
                    3'd6:    texto = " HORA AJUSTADA  ";
                    default: texto = "                ";
                endcase
            end
            5'd30: texto = "  GUARDANDO...  ";
            default: texto = "                ";
        endcase
    end

    // Corrimiento a la izquierda de col*8 bits: el caracter pedido queda arriba
    wire [127:0] corrido = texto << {col, 3'b000};
    wire [7:0]   fijo    = corrido[127:120];

    // Abreviatura de la especie (3 letras)
    reg [23:0] abrev;
    always @(*) begin
        case (especie)
            2'd2:    abrev = "PER";
            2'd3:    abrev = "CON";
            default: abrev = "GAT";
        endcase
    end

    // -------------------------------------------------------------------
    // Registro intermedio: guarda la plantilla, la columna y el caracter fijo
    // -------------------------------------------------------------------
    reg [4:0] pl_r;
    reg [3:0] col_r;
    reg [7:0] fijo_r;
    always @(posedge clk) begin
        pl_r   <= pl;
        col_r  <= col;
        fijo_r <= fijo;
    end

    // -------------------------------------------------------------------
    // Paso 3: poner los datos sobre el texto fijo
    // -------------------------------------------------------------------
    always @(*) begin
        caracter = fijo_r;
        case (pl_r)
            5'd0: begin                                   // HH:MM:SS P=0000g
                case (col_r)
                    4'd0:  caracter = {4'h3, hora[7:4]};
                    4'd1:  caracter = {4'h3, hora[3:0]};
                    4'd3:  caracter = {4'h3, minuto[7:4]};
                    4'd4:  caracter = {4'h3, minuto[3:0]};
                    4'd6:  caracter = {4'h3, segundo[7:4]};
                    4'd7:  caracter = {4'h3, segundo[3:0]};
                    4'd11: caracter = {4'h3, plato[15:12]};
                    4'd12: caracter = {4'h3, plato[11:8]};
                    4'd13: caracter = {4'h3, plato[7:4]};
                    4'd14: caracter = {4'h3, plato[3:0]};
                    default: ;
                endcase
            end
            5'd1: begin                                   // --:--:-- P=0000g
                case (col_r)
                    4'd11: caracter = {4'h3, plato[15:12]};
                    4'd12: caracter = {4'h3, plato[11:8]};
                    4'd13: caracter = {4'h3, plato[7:4]};
                    4'd14: caracter = {4'h3, plato[3:0]};
                    default: ;
                endcase
            end
            5'd2: begin                                   // GAT 0000g >00:00
                case (col_r)
                    4'd0:  caracter = abrev[23:16];
                    4'd1:  caracter = abrev[15:8];
                    4'd2:  caracter = abrev[7:0];
                    4'd4:  caracter = {4'h3, porcion[15:12]};
                    4'd5:  caracter = {4'h3, porcion[11:8]};
                    4'd6:  caracter = {4'h3, porcion[7:4]};
                    4'd7:  caracter = {4'h3, porcion[3:0]};
                    4'd11: caracter = {4'h3, prox_h[7:4]};
                    4'd12: caracter = {4'h3, prox_h[3:0]};
                    4'd14: caracter = {4'h3, prox_m[7:4]};
                    4'd15: caracter = {4'h3, prox_m[3:0]};
                    default: ;
                endcase
            end
            5'd3: begin                                   // SIRVIENDO  0000g
                case (col_r)
                    4'd11: caracter = {4'h3, porcion[15:12]};
                    4'd12: caracter = {4'h3, porcion[11:8]};
                    4'd13: caracter = {4'h3, porcion[7:4]};
                    4'd14: caracter = {4'h3, porcion[3:0]};
                    default: ;
                endcase
            end
            5'd7, 5'd9: begin                             // SERVIDO / INCOMPLETO 0000g
                case (col_r)
                    4'd11: caracter = {4'h3, entregado[15:12]};
                    4'd12: caracter = {4'h3, entregado[11:8]};
                    4'd13: caracter = {4'h3, entregado[7:4]};
                    4'd14: caracter = {4'h3, entregado[3:0]};
                    default: ;
                endcase
            end
            5'd10: begin                                  // DIA 0000g x0 c00
                case (col_r)
                    4'd4:  caracter = {4'h3, gramos_dia[15:12]};
                    4'd5:  caracter = {4'h3, gramos_dia[11:8]};
                    4'd6:  caracter = {4'h3, gramos_dia[7:4]};
                    4'd7:  caracter = {4'h3, gramos_dia[3:0]};
                    4'd11: caracter = {4'h3, ncom};
                    4'd14: caracter = {4'h3, interv[7:4]};
                    4'd15: caracter = {4'h3, interv[3:0]};
                    default: ;
                endcase
            end
            5'd11: begin                                  // K=00000 DEMO:NO
                case (col_r)
                    4'd2:  caracter = {4'h3, k[19:16]};
                    4'd3:  caracter = {4'h3, k[15:12]};
                    4'd4:  caracter = {4'h3, k[11:8]};
                    4'd5:  caracter = {4'h3, k[7:4]};
                    4'd6:  caracter = {4'h3, k[3:0]};
                    4'd13: caracter = demo ? "S" : "N";
                    4'd14: caracter = demo ? "I" : "O";
                    default: ;
                endcase
            end
            5'd15: begin                                  //   00.0   (peso)
                case (col_r)
                    4'd2:  caracter = {4'h3, ent[11:8]};
                    4'd3:  caracter = {4'h3, ent[7:4]};
                    4'd5:  caracter = {4'h3, ent[3:0]};
                    default: ;
                endcase
            end
            5'd17: begin                                  //   000    (kcal)
                case (col_r)
                    4'd2:  caracter = {4'h3, ent[11:8]};
                    4'd3:  caracter = {4'h3, ent[7:4]};
                    4'd4:  caracter = {4'h3, ent[3:0]};
                    default: ;
                endcase
            end
            5'd19: begin                                  //   00:00  (hora)
                case (col_r)
                    4'd2:  caracter = {4'h3, ent[15:12]};
                    4'd3:  caracter = {4'h3, ent[11:8]};
                    4'd5:  caracter = {4'h3, ent[7:4]};
                    4'd6:  caracter = {4'h3, ent[3:0]};
                    default: ;
                endcase
            end
            5'd21: begin                                  //   00     (intervalo)
                case (col_r)
                    4'd2:  caracter = {4'h3, ent[7:4]};
                    4'd3:  caracter = {4'h3, ent[3:0]};
                    default: ;
                endcase
            end
            5'd23: begin                                  //   0      (comidas)
                case (col_r)
                    4'd2:  caracter = {4'h3, ent[3:0]};
                    default: ;
                endcase
            end
            5'd28: begin                                  //  0000    (peso patron)
                case (col_r)
                    4'd1:  caracter = {4'h3, ent[15:12]};
                    4'd2:  caracter = {4'h3, ent[11:8]};
                    4'd3:  caracter = {4'h3, ent[7:4]};
                    4'd4:  caracter = {4'h3, ent[3:0]};
                    default: ;
                endcase
            end
            default: ;
        endcase
    end
endmodule
