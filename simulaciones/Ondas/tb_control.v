// tb_control.v - Prueba de control_dispensador.v con los parametros que
// usamos en la tarjeta (ANTICIPO 12 g, T_SIN_FLUJO 9300 ms, T_ASENTAR 2800 ms,
// 2 reintentos). Aqui el control solo cuenta milisegundos, asi que pusimos
// el reloj en 1 ms y tick_1ms siempre en 1: el eje de GTKWave queda en
// tiempo real. Modelamos la compuerta (tarda 1300 ms en abrir o cerrar), la
// tolva (la comida cae a 30 g/s, como en tb_comedero, cuando la compuerta esta abierta mas del
// 75 %) y la bascula (10 medidas por segundo, promedio de 4).
// Probamos tres casos: servicio normal (tecla D), comida automatica con el
// plato ya servido, y tolva vacia.
`timescale 1us/1ns
module tb_control;
    reg clk = 0, rst = 1;
    always #500 clk = ~clk;                        // periodo de 1 ms

    reg  pedir_auto = 0, pedir_manual = 0;
    reg  [13:0] porcion = 14'd40;
    reg  [13:0] gramos = 0, gramos_prom = 0;
    reg  nuevo = 0;
    wire aceptado, servo_abrir, ocupado, fin;
    wire [2:0] resultado, estado;
    wire [13:0] entregado;
    wire [14:0] meta;

    control_dispensador #(.ANTICIPO_G(12), .TOLERANCIA_G(3),
        .T_SIN_FLUJO_MS(1300 + 8000), .T_ASENTAR_MS(1300 + 1500), .MAX_REINTENTOS(2)) dut (
        .clk(clk), .rst(rst), .tick_1ms(1'b1),
        .pedir_auto(pedir_auto), .pedir_manual(pedir_manual), .aceptado(aceptado),
        .porcion(porcion), .gramos(gramos), .gramos_prom(gramos_prom),
        .nuevo(nuevo), .sin_plato(1'b0),
        .servo_abrir(servo_abrir), .ocupado(ocupado), .fin(fin),
        .resultado(resultado), .entregado(entregado), .meta(meta), .estado_o(estado));

    // ---- compuerta, tolva y plato ----
    integer apertura = 0;                          // 0..1300 (ms de recorrido)
    integer plato_mg = 0;                          // peso en el plato (miligramos)
    reg     tolva_llena = 1;
    reg [13:0] m0 = 0, m1 = 0, m2 = 0, m3 = 0;
    integer ms_medida = 0;
    always @(posedge clk) begin
        if (servo_abrir && apertura < 1300) apertura = apertura + 1;
        if (!servo_abrir && apertura > 0)   apertura = apertura - 1;
        if (apertura > 975 && tolva_llena)  plato_mg = plato_mg + 30;   // 30 g/s
        nuevo <= 0;
        ms_medida = ms_medida + 1;
        if (ms_medida == 100) begin                // 10 medidas por segundo
            ms_medida = 0;
            m3 = m2; m2 = m1; m1 = m0; m0 = plato_mg / 1000;
            gramos      <= m0;
            gramos_prom <= (m0 + m1 + m2 + m3) / 4;
            nuevo       <= 1;
        end
    end
    wire [10:0] apertura_ms = apertura;

    task pide(input integer automatica); begin
        @(negedge clk); if (automatica) pedir_auto = 1; else pedir_manual = 1;
        #1;                                        // dejamos que se actualice 'aceptado'
        while (!aceptado) @(negedge clk);          // el control la toma en el siguiente flanco
        @(negedge clk); pedir_auto = 0; pedir_manual = 0;
    end endtask

    always @(posedge clk) if (fin) $display("t=%0d ms  FIN  resultado=%0d  entregado=%0d g  plato=%0d g", $time/1000, resultado, entregado, plato_mg/1000);

    initial begin
        $dumpfile("ondas_control.vcd");
        $dumpvars(0, tb_control.pedir_manual, tb_control.pedir_auto, tb_control.estado,
                     tb_control.servo_abrir, tb_control.apertura_ms, tb_control.gramos,
                     tb_control.meta, tb_control.resultado, tb_control.fin, tb_control.tolva_llena);
        #3000 rst = 0;
        #(1000*1000) pide(0);                      // 1) tecla D con el plato vacio
        wait (fin); #(3000*1000);
        pide(1);                                   // 2) comida automatica, el plato ya tiene la porcion
        wait (fin); #(2000*1000);
        tolva_llena = 0;
        pide(0);                                   // 3) tolva vacia
        wait (fin); #(3000*1000);
        $finish;
    end
endmodule
