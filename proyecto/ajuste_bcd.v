// =============================================================================
// ajuste_bcd.v
// Hicimos este bloque combinacional pequeno: si el digito es 5 o mas, le
// sumamos 3.
//
// TEMA DE CLASE: logica combinacional (comparador + sumador), codigo BCD.
// Es la pieza basica de nuestro conversor de binario a BCD (bin_a_bcd.v).
// Lo instanciamos una vez por cada digito decimal, igual que en clase
// armamos el sumador de 4 bits con 4 sumadores completos.
// =============================================================================
module ajuste_bcd (
    input  wire [3:0] d,
    output wire [3:0] q
);
    assign q = (d > 4'd4) ? (d + 4'd3) : d;
endmodule
