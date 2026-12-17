// =============================================================================
// valida_hora.v
// Con este circuito combinacional revisamos que una hora escrita en BCD
// exista (de 00:00:00 a 23:59:59).
//
// TEMA DE CLASE: logica combinacional con comparadores. Lo pensamos como el
// detector de numeros primos del taller: entra un numero y sale 1 si cumple
// la condicion.
// =============================================================================
module valida_hora (
    input  wire [7:0] hh,                 // {decenas, unidades} de la hora
    input  wire [7:0] mm,                 // minutos
    input  wire [7:0] ss,                 // segundos
    output wire       ok
);
    // Horas: 00..19 (unidades 0..9) o 20..23 (unidades 0..3)
    wire hora_ok = ((hh[7:4] <= 4'd1) & (hh[3:0] <= 4'd9)) |
                   ((hh[7:4] == 4'd2) & (hh[3:0] <= 4'd3));
    // Minutos y segundos: decenas 0..5, unidades 0..9
    wire min_ok  = (mm[7:4] <= 4'd5) & (mm[3:0] <= 4'd9);
    wire seg_ok  = (ss[7:4] <= 4'd5) & (ss[3:0] <= 4'd9);

    assign ok = hora_ok & min_ok & seg_ok;
endmodule
