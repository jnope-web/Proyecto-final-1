// Modelo de simulacion de la pantalla LCD 16x2 en modo de 4 bits.
// Guardamos lo que la FPGA escribe para poder imprimirlo en la simulacion.
`timescale 1ns/1ps
module modelo_lcd (
    input wire       rs,
    input wire       e,
    input wire [3:0] d
);
    reg [7:0]  mem [0:31];
    reg [127:0] linea0, linea1;
    integer    dir, nib_ini, i;
    reg        mitad;
    reg [3:0]  alta;
    reg [7:0]  b;
    integer    bytes_cmd;
    reg        vivo;                      // ignora el flanco falso del instante 0
    initial begin vivo = 0; #1000; vivo = 1; end
    initial begin
        dir = 0; nib_ini = 0; mitad = 0; bytes_cmd = 0;
        for (i = 0; i < 32; i = i + 1) mem[i] = " ";
    end
    // La pantalla real arranca en modo de 8 bits; la orden "function set"
    // (001x xxxx) la pasa a 4 bits (bit 4 = 0) o a 8 bits (bit 4 = 1).
    reg modo8;
    initial modo8 = 1;
    task procesa(input [7:0] v);
        begin
            if (rs) begin
                if (dir >= 0 && dir < 32) mem[dir] = v;
                dir = dir + 1;
            end else begin
                bytes_cmd = bytes_cmd + 1;
                if (v[7])              dir = (v[6] ? 16 : 0) + v[3:0];
                else if (v[7:5] == 3'b001) begin modo8 = v[4]; mitad = 0; end
            end
        end
    endtask
    always @(negedge e) if (vivo) begin
        if (modo8) procesa({d, 4'h0});
        else if (!mitad) begin alta = d; mitad = 1; end
        else begin mitad = 0; b = {alta, d}; procesa(b); end
        for (i = 0; i < 16; i = i + 1) begin
            linea0[8*(15-i) +: 8] = mem[i];
            linea1[8*(15-i) +: 8] = mem[16+i];
        end
    end
endmodule
