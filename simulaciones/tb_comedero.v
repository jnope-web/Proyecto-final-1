// =============================================================================
// tb_comedero.v - Nuestro banco de prueba del COMEDERO completo
// (sin ESP32 ni DS3231). Manejamos todo con el teclado y revisamos la
// pantalla, igual que hicimos en la tarjeta. Pusimos la celda simulada AL
// REVES y el servo de GIRO CONTINUO (MG996R 360), como en nuestro montaje real.
// Tiempo acelerado: 1 segundo del comedero = 6 ms de simulacion (CICLOS_10US = 3).
// =============================================================================
`timescale 1ns/1ps
module tb_comedero;
    localparam SEG = 6_000_000;
    localparam MS  = 6_000;
    localparam integer K_REAL = 430;          // cuentas por gramo de la celda simulada
    localparam integer CERO   = -420000;      // lectura con el plato vacio (F9935F aprox.)

    reg  clk = 0;  always #10 clk = ~clk;
    reg  boton_n = 1;
    wire [3:0] fila, col, led;
    wire lcd_rs, lcd_e;  wire [3:0] lcd_d;
    wire hx_dout, hx_sck, servo, zumb_n;
    integer   hx_cuentas = CERO;
    reg       tec_on = 0;
    reg [1:0] tec_f = 0, tec_c = 0;
    integer   errores = 0, pruebas = 0;

    comedero_final #(.CICLOS_10US(3), .BITS_RESET(4)) dut (
        .clk_50m(clk), .boton_reset_n(boton_n), .tec_fila(fila), .tec_col(col),
        .lcd_rs(lcd_rs), .lcd_e(lcd_e), .lcd_d(lcd_d),
        .hx_dout(hx_dout), .hx_sck(hx_sck), .servo(servo),
        .zumbador_n(zumb_n), .led(led));
    modelo_hx711 #(.PERIODO_NS(100*MS)) hx (.cuentas(hx_cuentas[23:0]), .activo(1'b1),
                                            .sck(hx_sck), .dout(hx_dout));
    modelo_lcd     lcd (.rs(lcd_rs), .e(lcd_e), .d(lcd_d));
    modelo_teclado tec (.oprimida(tec_on), .tf(tec_f), .tc(tec_c), .col(col), .fila(fila));
    pullup(col[0]);  pullup(col[1]);  pullup(col[2]);  pullup(col[3]);

    // ---- Modelo de la tolva, la compuerta y el plato ----
    real    peso_g = 0, tolva_g = 5000, extra_g = 0;
    reg     abierto_cmd = 0, abierto = 0;
    integer aperturas = 0;
    time    t_sube;
    // Modelamos el servo de GIRO CONTINUO: cada pulso (20 ms) mueve la compuerta 20 ms de recorrido
    // hacia abrir (pulso > 1,55 ms) o hacia cerrar (pulso < 1,45 ms). El recorrido
    // completo dura 1300 ms; la comida cae cuando esta abierta mas del 75 %.
    integer pos_ms = 0, ancho_p;
    always @(posedge servo) t_sube = $time;
    always @(negedge servo) begin
        ancho_p = ($time - t_sube) / (MS / 100);           // en pasos de 10 us
        if (ancho_p > 155 && pos_ms < 1300) pos_ms = pos_ms + 20;
        if (ancho_p < 145 && pos_ms > 0)    pos_ms = pos_ms - 20;
        abierto = (pos_ms >= 975);
    end
    always @(posedge abierto) aperturas = aperturas + 1;
    always #(10 * MS) begin
        if (abierto && tolva_g > 0) begin peso_g = peso_g + 0.3; tolva_g = tolva_g - 0.3; end
        hx_cuentas = CERO - $rtoi((peso_g + extra_g) * K_REAL) + ($random % 40);   // celda al reves
    end

    // ---- Ayudas ----
    task tecla(input [7:0] c);
        begin
            case (c)
                "1": begin tec_f = 0; tec_c = 0; end   "2": begin tec_f = 0; tec_c = 1; end
                "3": begin tec_f = 0; tec_c = 2; end   "A": begin tec_f = 0; tec_c = 3; end
                "4": begin tec_f = 1; tec_c = 0; end   "5": begin tec_f = 1; tec_c = 1; end
                "6": begin tec_f = 1; tec_c = 2; end   "B": begin tec_f = 1; tec_c = 3; end
                "7": begin tec_f = 2; tec_c = 0; end   "8": begin tec_f = 2; tec_c = 1; end
                "9": begin tec_f = 2; tec_c = 2; end   "C": begin tec_f = 2; tec_c = 3; end
                "*": begin tec_f = 3; tec_c = 0; end   "0": begin tec_f = 3; tec_c = 1; end
                "#": begin tec_f = 3; tec_c = 2; end   "D": begin tec_f = 3; tec_c = 3; end
            endcase
            tec_on = 1;  #(60 * MS);  tec_on = 0;  #(60 * MS);
        end
    endtask
    task teclas(input [8*12-1:0] txt);           // varias teclas seguidas (texto)
        integer k;
        for (k = 11; k >= 0; k = k - 1)
            if (txt[8*k +: 8] != 0) tecla(txt[8*k +: 8]);
    endtask
    task revisa(input cond, input [8*64-1:0] texto);
        begin
            pruebas = pruebas + 1;
            if (cond) $display("   ok   %0s", texto);
            else begin $display("   MAL  %0s", texto); errores = errores + 1; end
        end
    endtask
    task muestra; $display("          |%s|  |%s|", lcd.linea0, lcd.linea1); endtask
    function integer num4; input [31:0] t;
        num4 = (t[31:24]-48)*1000 + (t[23:16]-48)*100 + (t[15:8]-48)*10 + (t[7:0]-48);
    endfunction
    // Linea 1 "HH:MM:SS P=0190g": gramos en el plato.  Linea 2 "GAT 0016g >06:00": porcion.
    function integer plato;   input d; plato   = num4(lcd.linea0[39:8]);   endfunction
    function integer porcion; input d; porcion = num4(lcd.linea1[95:64]);  endfunction

    integer ap0; real p0;
    initial begin
        $display("=== COMEDERO (teclado + pantalla + bascula + servo) ===");
        boton_n = 0; #(200); boton_n = 1;

        $display("1. Arranque");
        #(4 * SEG);  muestra;
        revisa(lcd.linea0[127:64] == "--:--:--", "sin hora puesta muestra --:--:--");
        revisa(plato(0) == 0, "tara automatica: P=0000g");
        revisa(lcd.linea1 == "GAT 0016g >06:00", "valores iniciales: gato, 16 g por comida, primera 06:00");

        $display("2. Calibrar con un peso patron de 500 g (celda al reves)");
        teclas("*1"); #(2 * SEG);
        extra_g = 500; #(2 * SEG);
        revisa(plato(0) == 0, "sin calibrar, la celda al reves marca 0");
        teclas("*20500#"); #(4 * SEG); muestra;
        revisa(plato(0) >= 498 && plato(0) <= 502, "calibrada: marca 500 g");
        extra_g = 0; #(2 * SEG);
        revisa(plato(0) <= 2, "sin peso: 0 g");

        $display("3. Poner la hora 05:59 y esperar la comida automatica de las 06:00");
        teclas("C0559#"); #(2 * SEG); muestra;
        revisa(lcd.linea0[127:88] == "05:59", "reloj en 05:59");
        ap0 = aperturas;
        #(70 * SEG); muestra;
        revisa(aperturas > ap0, "a las 06:00 abrio la compuerta sola");
        revisa(peso_g >= 13 && peso_g <= 24, "quedaron entre 13 y 24 g (porcion 16 g)");
        revisa(lcd.linea1[127:96] == "GAT " && lcd.linea1[39:0] == "12:00", "proxima comida 12:00");
        $display("   peso real en el plato: %0.1f g", peso_g);

        $display("4. Mascota con el teclado: perro de 12,0 kg, 360 kcal");
        teclas("A2120#360#"); #(3 * SEG); muestra;
        revisa(lcd.linea1[127:96] == "PER " && porcion(0) == 47, "perro guardado: 47 g por comida (4 comidas)");

        $display("5. Servir ahora con D");
        p0 = peso_g; ap0 = aperturas;
        tecla("D"); #(15 * SEG); muestra;
        revisa(aperturas > ap0 && peso_g - p0 >= 40 && peso_g - p0 <= 60, "D sirvio unos 47 g mas");
        $display("   el plato subio %0.1f g", peso_g - p0);

        $display("6. Horario con el teclado: 07:00, cada 12 h, 2 comidas");
        teclas("B0700#12#2#"); #(3 * SEG); muestra;
        revisa(porcion(0) == 95 && lcd.linea1[39:0] == "07:00", "95 g por comida, proxima 07:00");

        $display("7. Modo demo: comidas cada minuto");
        peso_g = 0; #(2 * SEG);
        // (entre un menu y otro esperamos a que se quite el mensaje "GUARDADO")
        teclas("B0701#01#3#"); #(3 * SEG);
        teclas("*3");          #(3 * SEG);
        teclas("C0700#");      #(3 * SEG); muestra;
        revisa(lcd.linea1[39:0] == "07:01", "horario 07:01 guardado y modo demo encendido");
        ap0 = aperturas;
        #(75 * SEG); muestra;
        revisa(aperturas == ap0 + 1, "en modo demo sirvio a las 07:01");
        peso_g = 0;
        #(60 * SEG); muestra;
        revisa(aperturas == ap0 + 2, "y otra vez a las 07:02 (cada 1 minuto)");

        $display("7b. Comida automatica con el plato lleno: no debe abrir");
        peso_g = 200;
        begin : espera_plato
            integer n, visto; visto = 0;
            for (n = 0; n < 60; n = n + 1) begin
                #(1 * SEG);
                if (lcd.linea1 == "PLATO YA SERVIDO") visto = 1;
            end
            revisa(visto == 1 && aperturas == ap0 + 2, "a las 07:03 avisa PLATO YA SERVIDO y no abre");
        end

        $display("8. Tolva vacia: debe cerrar y avisar");
        peso_g = 0; tolva_g = 0; #(2 * SEG);
        tecla("D");
        // esperamos hasta que aparezca el aviso (el servo tarda 1,3 s en abrir y en cerrar)
        begin : espera_tolva
            integer n; for (n = 0; n < 20 && lcd.linea1 != "TOLVA VACIA (#) "; n = n + 1) #(1 * SEG);
        end
        muestra;
        revisa(lcd.linea1 == "TOLVA VACIA (#) " && abierto == 0, "TOLVA VACIA y compuerta cerrada");
        begin : suena
            integer n, bajo; bajo = 0;
            for (n = 0; n < 100; n = n + 1) begin #(10 * MS); if (zumb_n == 1'b0) bajo = 1; end
            revisa(bajo == 1, "la alarma suena");
        end
        #(4 * SEG);
        begin : calla
            integer n, bajo; bajo = 0;
            for (n = 0; n < 100; n = n + 1) begin #(10 * MS); if (zumb_n == 1'b0) bajo = 1; end
            revisa(bajo == 0 && lcd.linea1 == "TOLVA VACIA (#) ", "a los 5 s la alarma ya no suena pero el aviso sigue");
        end
        tecla("#"); #(2 * SEG); muestra;
        revisa(lcd.linea1 != "TOLVA VACIA (#) ", "# borra el aviso");

        $display("RESULTADO: %0d comprobaciones, %0s", pruebas, errores == 0 ? "TODAS CORRECTAS" : "HAY ERRORES");
        $finish;
    end
endmodule
