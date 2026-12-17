// Modelo de simulacion del HX711 que hicimos para probar (NO va a la FPGA).
// Le damos el numero 'cuentas' (24 bits, complemento a 2) y lo entrega cada PERIODO_NS.
`timescale 1ns/1ps
module modelo_hx711 #(parameter PERIODO_NS = 400000) (
    input  wire [23:0] cuentas,          // valor que debe entregar
    input  wire        activo,           // 0 = sensor desconectado (no entrega nada)
    input  wire        sck,
    output reg         dout
);
    reg [23:0] sr;
    integer    n;
    initial begin
        dout = 1;
        forever begin
            #(PERIODO_NS);
            if (activo) begin
                sr = cuentas;  dout = 0;          // dato listo
                for (n = 0; n < 25; n = n + 1) begin
                    @(posedge sck);
                    #5;
                    if (n < 24) begin dout = sr[23]; sr = sr << 1; end
                    else        dout = 1;
                end
                @(negedge sck);
            end
        end
    end
endmodule
