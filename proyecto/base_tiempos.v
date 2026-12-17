// =============================================================================
// base_tiempos.v
// Aqui generamos los "pulsos de tiempo" que usa todo el proyecto a partir
// del reloj de 50 MHz de la tarjeta.
//
// TEMA DE CLASE: contadores sincronos en cascada / divisor de frecuencia.
// Usamos la misma idea del "divisor por 3" del taller: un contador que cuenta
// ciclos de reloj y entrega un '1' durante UN solo ciclo cada N ciclos.
// Encadenamos cinco contadores: cada uno avanza solo cuando el anterior
// entrega su pulso.
//
//   50 MHz --(/500)--> 10 us --(/10)--> 100 us --(/10)--> 1 ms
//                                  1 ms --(/100)--> 100 ms --(/10)--> 1 s
//
// Estructura que seguimos en todos los modulos del proyecto:
//   (1) logica del siguiente valor : ecuaciones con assign (combinacional)
//   registros                      : guardan el siguiente valor en cada flanco
//                                    de reloj; reinicio asincrono
//   (2) logica de salida
// =============================================================================
module base_tiempos #(
    parameter CICLOS_10US = 500      // 500 ciclos de 20 ns = 10 us
)(
    input  wire clk,
    input  wire rst,
    output reg  tick_10us,           // pulso cada 10 microsegundos
    output reg  tick_100us,          // pulso cada 100 microsegundos
    output reg  tick_1ms,            // pulso cada milisegundo
    output reg  tick_100ms,          // pulso cada 100 milisegundos
    output reg  tick_1s              // pulso cada segundo
);
    reg [8:0] cnt_a;                 // cuenta ciclos de reloj (0..499)
    reg [3:0] cnt_b;                 // cuenta pulsos de 10 us  (0..9)
    reg [3:0] cnt_c;                 // cuenta pulsos de 100 us (0..9)
    reg [6:0] cnt_d;                 // cuenta pulsos de 1 ms   (0..99)
    reg [3:0] cnt_e;                 // cuenta pulsos de 100 ms (0..9)

    // -------------------------------------------------------------------
    // (1) Logica del siguiente valor
    // -------------------------------------------------------------------
    // Cada contador llego a su ultimo valor? (comparadores)
    wire fin_a = (cnt_a == CICLOS_10US - 1);
    wire fin_b = (cnt_b == 4'd9);
    wire fin_c = (cnt_c == 4'd9);
    wire fin_d = (cnt_d == 7'd99);
    wire fin_e = (cnt_e == 4'd9);

    // Habilitacion de cada contador: avanza cuando TODOS los anteriores terminan
    wire hab_b = fin_a;
    wire hab_c = hab_b & fin_b;
    wire hab_d = hab_c & fin_c;
    wire hab_e = hab_d & fin_d;
    wire hab_s = hab_e & fin_e;

    // Siguiente valor: si esta habilitado, suma 1 o vuelve a 0; si no, se queda
    wire [8:0] a_sig = fin_a ? 9'd0 : cnt_a + 1'b1;
    wire [3:0] b_sig = ~hab_b ? cnt_b : (fin_b ? 4'd0 : cnt_b + 1'b1);
    wire [3:0] c_sig = ~hab_c ? cnt_c : (fin_c ? 4'd0 : cnt_c + 1'b1);
    wire [6:0] d_sig = ~hab_d ? cnt_d : (fin_d ? 7'd0 : cnt_d + 1'b1);
    wire [3:0] e_sig = ~hab_e ? cnt_e : (fin_e ? 4'd0 : cnt_e + 1'b1);

    // -------------------------------------------------------------------
    // Registros (reinicio asincrono)
    // -------------------------------------------------------------------
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_a <= 0;  cnt_b <= 0;  cnt_c <= 0;  cnt_d <= 0;  cnt_e <= 0;
            tick_10us <= 0;  tick_100us <= 0;  tick_1ms <= 0;  tick_100ms <= 0;  tick_1s <= 0;
        end else begin
            cnt_a <= a_sig;  cnt_b <= b_sig;  cnt_c <= c_sig;  cnt_d <= d_sig;  cnt_e <= e_sig;
            // (2) Salidas: un '1' de un ciclo cada vez que se cumple el tiempo
            tick_10us  <= hab_b;
            tick_100us <= hab_c;
            tick_1ms   <= hab_d;
            tick_100ms <= hab_e;
            tick_1s    <= hab_s;
        end
    end
endmodule
