// tb_servo.v - Prueba de servo_giro.v para ver las ondas en GTKWave.
// Usamos los mismos valores que medimos en la tarjeta (CENTRO 150, VEL 40,
// T 1300 ms). Para que la simulacion sea corta pusimos el reloj en 2 us y
// base_tiempos con 5 ciclos por cada 10 us: asi el eje de tiempo de GTKWave
// muestra el tiempo REAL (ms y s), igual que en la tarjeta.
`timescale 1ns/1ps
module tb_servo;
    reg clk = 0, rst = 1;
    always #1000 clk = ~clk;                       // periodo de 2 us

    wire t10, t100, t1ms, t100ms, t1s;
    base_tiempos #(.CICLOS_10US(5)) bt (.clk(clk), .rst(rst), .tick_10us(t10),
        .tick_100us(t100), .tick_1ms(t1ms), .tick_100ms(t100ms), .tick_1s(t1s));

    reg  abrir = 0;
    wire pwm, girando;
    servo_giro #(.CENTRO(150), .VEL(40), .T_MS(1300)) dut (.clk(clk), .rst(rst),
        .tick_10us(t10), .tick_1ms(t1ms), .abrir(abrir), .pwm(pwm), .girando(girando));

    // Medimos el ancho de cada pulso en microsegundos (solo para verlo)
    reg  [15:0] ancho_pulso_us = 0;
    time t_sube;
    always @(posedge pwm) t_sube = $time;
    always @(negedge pwm) ancho_pulso_us = ($time - t_sube) / 1000;

    initial begin
        $dumpfile("ondas_servo.vcd");
        $dumpvars(0, tb_servo.rst, tb_servo.abrir, tb_servo.dut.estado, tb_servo.pwm,
                     tb_servo.ancho_pulso_us, tb_servo.girando, tb_servo.dut.resta);
        #50000 rst = 0;
        #(200*1000000) abrir = 1;                  // a los 200 ms pedimos abrir
        #(2000*1000000) abrir = 0;                 // a los 2,2 s pedimos cerrar
        #(1800*1000000);
        $display("servo: listo, estado al terminar = %b", dut.estado);
        $finish;
    end
endmodule
