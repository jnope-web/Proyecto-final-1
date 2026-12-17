// tb_lcd.v - Prueba de lcd_1602.v: arranque de la pantalla y escritura de
// dos lineas de texto. Reloj de 2 us y base_tiempos con 5 ciclos = 10 us:
// GTKWave muestra el tiempo real.
`timescale 1ns/1ps
module tb_lcd;
    reg clk = 0, rst = 1;
    always #1000 clk = ~clk;

    wire t10, t100, t1ms, t100ms, t1s;
    base_tiempos #(.CICLOS_10US(5)) bt (.clk(clk), .rst(rst), .tick_10us(t10),
        .tick_100us(t100), .tick_1ms(t1ms), .tick_100ms(t100ms), .tick_1s(t1s));

    wire lcd_rs, lcd_e, fila;
    wire [3:0] lcd_d, col;
    reg  [7:0] caracter;
    reg  [8*16-1:0] l0 = "COMEDERO  FPGA  ", l1 = "UNAL - ED1 2026 ";
    always @(*) caracter = fila ? l1[8*(15-col) +: 8] : l0[8*(15-col) +: 8];

    lcd_1602 dut (.clk(clk), .rst(rst), .tick_100us(t100), .lcd_rs(lcd_rs), .lcd_e(lcd_e),
                  .lcd_d(lcd_d), .fila(fila), .col(col), .caracter(caracter));
    modelo_lcd pantalla (.rs(lcd_rs), .e(lcd_e), .d(lcd_d));

    initial begin
        $dumpfile("ondas_lcd.vcd");
        $dumpvars(0, tb_lcd.dut.estado, tb_lcd.dut.paso, tb_lcd.lcd_rs, tb_lcd.lcd_e,
                     tb_lcd.lcd_d, tb_lcd.dut.byte_r, tb_lcd.fila, tb_lcd.col, tb_lcd.caracter);
        #50000 rst = 0;
        #(140*1000000);
        $display("pantalla: [%s]", pantalla.linea0);
        $display("          [%s]", pantalla.linea1);
        $finish;
    end
endmodule
