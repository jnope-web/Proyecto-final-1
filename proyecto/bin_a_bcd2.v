// =============================================================================
// bin_a_bcd2.v
// Con este modulo convertimos un numero binario pequeno (0 a 59) en dos
// digitos decimales. Lo usamos para mostrar la hora de la proxima comida.
//
// TEMA DE CLASE: logica combinacional con comparadores de magnitud, suma,
// resta y multiplicacion por 10 con corrimientos (10x = 8x + 2x).
// =============================================================================
module bin_a_bcd2 (
    input  wire [5:0] bin,                // 0..59
    output wire [7:0] bcd                 // {decenas, unidades}
);
    // Decenas: contamos cuantos de los cinco comparadores dan 1.
    // Ej.: 37 >= 10, 20 y 30 (tres unos) -> decenas = 3
    wire [3:0] dec = {3'd0, bin >= 6'd10} + {3'd0, bin >= 6'd20} + {3'd0, bin >= 6'd30}
                   + {3'd0, bin >= 6'd40} + {3'd0, bin >= 6'd50};

    // Unidades: al numero le restamos decenas*10
    wire [5:0] dec_x10 = ({2'b00, dec} << 3) + ({2'b00, dec} << 1);
    wire [5:0] uni     = bin - dec_x10;

    assign bcd = {dec, uni[3:0]};
endmodule
