// =============================================================================
// bin_a_bcd.v
// Aqui convertimos un numero binario de 16 bits en 5 digitos decimales (BCD)
// para poder mostrarlo en la pantalla.
//
// TEMA DE CLASE: conversion binario-decimal, codigo BCD, registro de
// desplazamiento, suma y maquina de estados (Moore).
//
// Usamos el metodo "desplazar y sumar 3":
//   - Corremos el numero binario hacia la izquierda, un bit por ciclo,
//     metiendolo por la derecha en el registro BCD.
//   - Antes de cada corrimiento, a todo digito BCD que valga 5 o mas le
//     sumamos 3. Asi, al duplicarse con el corrimiento, pasa bien a la decena
//     siguiente (por ejemplo 5 -> 8 -> corrimiento -> 16 = "1" y "0").
//   - Despues de 16 corrimientos el registro BCD tiene los 5 digitos.
//
// Lo dejamos trabajando solo, sin pulso de inicio: convierte, entrega y
// vuelve a empezar.
//
// Maquina de estados:   CARGA = 00 -> DESPLAZA = 01 -> ENTREGA = 10 -> CARGA
//   Entrada: U = ultimo corrimiento (cuenta == 1)
//
//   S1 S0  U | S1' S0'          (1) S1' = S0.U
//   0  0   x |  0   1               S0' = ~S1.~S0 + S0.~U
//   0  1   0 |  0   1
//   0  1   1 |  1   0           (2) entregar = S1
//   1  0   x |  0   0
// =============================================================================
module bin_a_bcd (
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] bin,               // numero binario (0..65535)
    output reg  [19:0] bcd                // 5 digitos BCD: [19:16] es el mas alto
);
    // Codificacion de estados
    localparam C_CARGA    = 2'b00,
               C_DESPLAZA = 2'b01,
               C_ENTREGA  = 2'b10;

    reg  [1:0]  estado;
    wire [1:0]  estado_sig;
    reg  [15:0] reg_bin;                  // lo que falta por meter
    reg  [19:0] reg_bcd;                  // digitos que vamos formando
    reg  [4:0]  cuenta;

    wire ultimo = (cuenta == 5'd1);

    // (1) Logica de transicion de estados
    assign estado_sig[1] = estado[0] & ultimo;
    assign estado_sig[0] = (~estado[1] & ~estado[0]) | (estado[0] & ~ultimo);

    // Registro de estado (reinicio asincrono)
    always @(posedge clk or posedge rst) begin
        if (rst) estado <= C_CARGA;
        else     estado <= estado_sig;
    end

    // (2) Logica de salida
    wire cargar    = ~estado[1] & ~estado[0];
    wire desplazar = estado[0];
    wire entregar  = estado[1];

    // -------------------------------------------------------------------
    // Camino de datos
    // -------------------------------------------------------------------
    // Un bloque de ajuste por digito (instanciacion por nombre, como en clase)
    wire [19:0] ajustado;
    ajuste_bcd aj0 (.d(reg_bcd[3:0]),   .q(ajustado[3:0]));
    ajuste_bcd aj1 (.d(reg_bcd[7:4]),   .q(ajustado[7:4]));
    ajuste_bcd aj2 (.d(reg_bcd[11:8]),  .q(ajustado[11:8]));
    ajuste_bcd aj3 (.d(reg_bcd[15:12]), .q(ajustado[15:12]));
    ajuste_bcd aj4 (.d(reg_bcd[19:16]), .q(ajustado[19:16]));

    // corrimiento a la izquierda de {BCD ajustado, binario}
    wire [15:0] bin_sig = cargar    ? bin :
                          desplazar ? {reg_bin[14:0], 1'b0} : reg_bin;
    wire [19:0] bcd_sig = cargar    ? 20'd0 :
                          desplazar ? {ajustado[18:0], reg_bin[15]} : reg_bcd;
    wire [4:0]  cue_sig = cargar    ? 5'd16 :
                          desplazar ? cuenta - 1'b1 : cuenta;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            reg_bin <= 0;  reg_bcd <= 0;  cuenta <= 0;  bcd <= 0;
        end else begin
            reg_bin <= bin_sig;  reg_bcd <= bcd_sig;  cuenta <= cue_sig;
            bcd     <= entregar ? reg_bcd : bcd;
        end
    end
endmodule
