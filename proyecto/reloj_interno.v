// =============================================================================
// reloj_interno.v
// Hicimos un reloj de 24 horas con contadores dentro de la FPGA (lo usamos
// en lugar del modulo DS3231).
//
// TEMA DE CLASE: contadores sincronos en cascada, contador de decadas.
//
// Encadenamos seis contadores de un digito por medio del acarreo:
//
//   pulso de 1 s -> [unid. seg 0-9] -> [dec. seg 0-5] -> [unid. min 0-9]
//                -> [dec. min 0-5]  -> [horas 00-23]
//
// La hora sale directamente en BCD (un digito por contador), lista para la
// pantalla. Como los contadores son memoria volatil, al apagar la tarjeta la
// hora se pierde: 'ajustado' vale 0 hasta que ponemos la hora con el teclado.
// =============================================================================
module reloj_interno (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_1s,
    // ajuste de la hora
    input  wire       poner,              // pulso: cargar la hora nueva
    input  wire [7:0] nueva_hora,         // BCD
    input  wire [7:0] nueva_min,
    input  wire [7:0] nueva_seg,
    // hora actual (BCD)
    output wire [7:0] hora,
    output wire [7:0] minuto,
    output wire [7:0] segundo,
    output reg        ajustado            // 1 = la hora ya fue puesta
);
    wire [3:0] su, sd, mu, md;            // digitos de segundos y minutos
    wire       c_su, c_sd, c_mu, c_md;    // acarreos

    contador_modulo #(.MODULO(10)) u_su (.clk(clk), .rst(rst), .habilita(tick_1s),
        .cargar(poner), .valor(nueva_seg[3:0]), .q(su), .acarreo(c_su));
    contador_modulo #(.MODULO(6))  u_sd (.clk(clk), .rst(rst), .habilita(c_su),
        .cargar(poner), .valor(nueva_seg[7:4]), .q(sd), .acarreo(c_sd));
    contador_modulo #(.MODULO(10)) u_mu (.clk(clk), .rst(rst), .habilita(c_sd),
        .cargar(poner), .valor(nueva_min[3:0]), .q(mu), .acarreo(c_mu));
    contador_modulo #(.MODULO(6))  u_md (.clk(clk), .rst(rst), .habilita(c_mu),
        .cargar(poner), .valor(nueva_min[7:4]), .q(md), .acarreo(c_md));

    // -------------------------------------------------------------------
    // Horas: dos digitos que cuentan de 00 a 23 (no es un modulo 10 x
    // modulo 10, por eso lo escribimos aparte)
    // -------------------------------------------------------------------
    reg [3:0] hu, hd;

    // (1) Logica del siguiente valor
    wire       fin_dia = (hd == 4'd2) & (hu == 4'd3);       // 23 -> 00
    wire       hu_9    = (hu == 4'd9);                      // 09 -> 10, 19 -> 20
    wire [3:0] hu_mas  = (fin_dia | hu_9) ? 4'd0 : hu + 1'b1;
    wire [3:0] hd_mas  = fin_dia ? 4'd0 : (hu_9 ? hd + 1'b1 : hd);
    // multiplexor con prioridad: poner la hora > paso una hora > quedarse
    wire [3:0] hu_sig  = poner ? nueva_hora[3:0] : (c_md ? hu_mas : hu);
    wire [3:0] hd_sig  = poner ? nueva_hora[7:4] : (c_md ? hd_mas : hd);

    // Registros (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            hu <= 0;  hd <= 0;  ajustado <= 1'b0;
        end else begin
            hu <= hu_sig;
            hd <= hd_sig;
            ajustado <= ajustado | poner;             // queda en 1 desde que ponemos la hora
        end
    end

    // (2) Salidas
    assign segundo = {sd, su};
    assign minuto  = {md, mu};
    assign hora    = {hd, hu};
endmodule
