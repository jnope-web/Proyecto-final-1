// tb_teclado.v - Prueba de teclado_4x4.v: oprimimos la tecla 5 con rebotes y
// luego la tecla D. Reloj de 2 us y base_tiempos con 5 ciclos = 10 us, para
// que GTKWave muestre el tiempo real.
`timescale 1ns/1ps
module tb_teclado;
    reg clk = 0, rst = 1;
    always #1000 clk = ~clk;

    wire t10, t100, t1ms, t100ms, t1s;
    base_tiempos #(.CICLOS_10US(5)) bt (.clk(clk), .rst(rst), .tick_10us(t10),
        .tick_100us(t100), .tick_1ms(t1ms), .tick_100ms(t100ms), .tick_1s(t1s));

    reg        oprimida = 0;
    reg  [1:0] tf = 0, tc = 0;
    wire [3:0] fila, col, tecla;
    wire       tecla_lista;
    modelo_teclado mt (.oprimida(oprimida), .tf(tf), .tc(tc), .col(col), .fila(fila));
    teclado_4x4 dut (.clk(clk), .rst(rst), .tick_1ms(t1ms), .fila(fila), .col(col),
                     .tecla(tecla), .tecla_lista(tecla_lista));

    localparam MS = 1000000;
    task rebota; integer i; begin
        for (i = 0; i < 4; i = i + 1) begin oprimida = ~oprimida; #(MS*3/4); end
    end endtask

    always @(posedge clk) if (tecla_lista) $display("t=%t  tecla_lista, codigo = %0d", $realtime, tecla);

    initial begin
        $timeformat(-3, 0, " ms", 8);
        $dumpfile("ondas_teclado.vcd");
        $dumpvars(0, tb_teclado.oprimida, tb_teclado.col, tb_teclado.fila, tb_teclado.dut.estado,
                     tb_teclado.dut.repetidas, tb_teclado.tecla, tb_teclado.tecla_lista);
        #50000 rst = 0;
        #(10*MS);
        tf = 1; tc = 1;                            // tecla 5
        oprimida = 0; rebota; oprimida = 1;        // rebotes al oprimir
        #(60*MS);
        rebota; oprimida = 0;                      // rebotes al soltar
        #(40*MS);
        tf = 3; tc = 3; oprimida = 1;              // tecla D
        #(50*MS); oprimida = 0;
        #(40*MS);
        $finish;
    end
endmodule
