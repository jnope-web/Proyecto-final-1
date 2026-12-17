// tb_bascula.v - Prueba de hx711.v + bascula.v con el modelo del HX711.
// La celda simulada esta montada AL REVES (como la nuestra): al poner peso
// las cuentas BAJAN. Hacemos la tara, calibramos con 190 g (el celular),
// quitamos el celular, ponemos 500 g y por ultimo quitamos el plato.
// El HX711 entrega 10 medidas por segundo, como el real. Reloj de 2 us y
// base_tiempos con 5 ciclos = 10 us: GTKWave muestra el tiempo real.
`timescale 1ns/1ps
module tb_bascula;
    reg clk = 0, rst = 1;
    always #1000 clk = ~clk;

    wire t10, t100, t1ms, t100ms, t1s;
    base_tiempos #(.CICLOS_10US(5)) bt (.clk(clk), .rst(rst), .tick_10us(t10),
        .tick_100us(t100), .tick_1ms(t1ms), .tick_100ms(t100ms), .tick_1s(t1s));

    localparam integer K_REAL = 430, CERO = -420000;
    localparam MS = 1000000;
    reg  signed [23:0] cuentas = CERO;
    wire dout, sck, listo;
    wire [23:0] dato;
    modelo_hx711 #(.PERIODO_NS(100000000)) mh (.cuentas(cuentas), .activo(1'b1), .sck(sck), .dout(dout));
    hx711 hx (.clk(clk), .rst(rst), .tick_10us(t10), .dout(dout), .sck(sck), .dato(dato), .listo(listo));

    reg tara = 0, calibrar = 0;
    wire [13:0] gramos, gramos_prom;
    wire nuevo, sin_plato, signo, cambio;
    wire [23:0] cero; wire [15:0] k;
    bascula #(.K_INICIAL(16'd420)) bas (.clk(clk), .rst(rst), .dato(dato), .listo(listo),
        .tara(tara), .calibrar(calibrar), .peso_patron(14'd190),
        .cargar(1'b0), .carga_cero(24'd0), .carga_k(16'd0), .carga_signo(1'b0),
        .gramos(gramos), .gramos_prom(gramos_prom), .nuevo(nuevo), .sin_plato(sin_plato),
        .cero(cero), .k(k), .signo(signo), .cambio(cambio));

    task pulso_tara;     begin @(negedge clk) tara = 1;     @(negedge clk) tara = 0;     end endtask
    task pulso_calibrar; begin @(negedge clk) calibrar = 1; @(negedge clk) calibrar = 0; end endtask

    initial begin
        $timeformat(-3, 0, " ms", 8);
        $dumpfile("ondas_bascula.vcd");
        $dumpvars(0, tb_bascula.dout, tb_bascula.sck, tb_bascula.dato, tb_bascula.listo,
                     tb_bascula.tara, tb_bascula.calibrar, tb_bascula.bas.estado,
                     tb_bascula.cero, tb_bascula.k, tb_bascula.signo,
                     tb_bascula.gramos, tb_bascula.gramos_prom, tb_bascula.sin_plato,
                     tb_bascula.hx.estado, tb_bascula.hx.pulsos);
        #50000 rst = 0;
        #(700*MS)  pulso_tara;                                            // plato vacio: tara
        #(100*MS)  cuentas = CERO - 190*K_REAL;                        // ponemos el celular
        #(600*MS)  pulso_calibrar;                                    // * 2 0190 #
        #(200*MS)  cuentas = CERO;                                     // quitamos el celular
        #(600*MS)  cuentas = CERO - 500*K_REAL;                        // ponemos 500 g
        #(800*MS)  cuentas = CERO + 100*K_REAL;                        // quitamos el plato
        #(600*MS);
        $display("bascula: K = %0d  signo = %0d  gramos = %0d  sin_plato = %0d", k, signo, gramos_prom, sin_plato);
        $finish;
    end
    always @(posedge clk) if (bas.cambio) $display("t=%t  cambio: cero=%0d K=%0d signo=%0d", $realtime, $signed(cero), k, signo);
endmodule
