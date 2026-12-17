// =============================================================================
// bcd_a_bin.v
// Aqui convertimos 4 digitos decimales (BCD) en un numero binario.
// Lo que tecleamos llega en decimal, pero nosotros operamos en
// binario dentro de la FPGA.
//
// TEMA DE CLASE: conversion decimal-binario, corrimientos y sumas (circuito
// combinacional, no usa reloj).
//
// numero = ((mil*10 + cen)*10 + dec)*10 + uni
// Multiplicamos por 10 sin multiplicador:  x*10 = x*8 + x*2
//                                                     = (x << 3) + (x << 1)
// =============================================================================
module bcd_a_bin (
    input  wire [15:0] bcd,               // {millares, centenas, decenas, unidades}
    output wire [13:0] bin                // 0..9999
);
    wire [3:0] mil = bcd[15:12];
    wire [3:0] cen = bcd[11:8];
    wire [3:0] dec = bcd[7:4];
    wire [3:0] uni = bcd[3:0];

    // paso 1: mil*10 + cen            (maximo 99)
    wire [13:0] p1 = ({10'd0, mil} << 3) + ({10'd0, mil} << 1) + {10'd0, cen};
    // paso 2: p1*10 + dec             (maximo 999)
    wire [13:0] p2 = (p1 << 3) + (p1 << 1) + {10'd0, dec};
    // paso 3: p2*10 + uni             (maximo 9999)
    assign bin = (p2 << 3) + (p2 << 1) + {10'd0, uni};
endmodule
