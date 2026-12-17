#!/bin/bash
# generar_ondas.sh - Con este script compilamos y corremos nuestros bancos de
# prueba cortos y dejamos los archivos .vcd para abrirlos en GTKWave.
# Uso (desde la carpeta sim/ondas):   bash generar_ondas.sh
# Luego, por ejemplo:                 gtkwave ondas_control.vcd ondas_control.gtkw
cd "$(dirname "$0")"
RAIZ=../..
for t in servo teclado bascula lcd control; do
    echo "=== tb_$t"
    iverilog -g2005 -s tb_$t -o tb_$t.vvp tb_$t.v $(ls $RAIZ/*.v) $RAIZ/sim/modelo_*.v || exit 1
    vvp -n tb_$t.vvp | grep -v "VCD info"
done
rm -f tb_*.vvp
