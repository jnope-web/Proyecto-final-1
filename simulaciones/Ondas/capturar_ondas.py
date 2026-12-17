# capturar_ondas.py - Con este script escribimos los archivos .gtkw (que senales
# ver y en que formato) y, con la opcion --capturar, abrimos GTKWave en una
# pantalla virtual (Xvfb) y guardamos una captura PNG de cada vista en
# docs/capturas/.
# Uso (desde sim/ondas):  python3 capturar_ondas.py            -> solo .gtkw
#                         python3 capturar_ondas.py --capturar -> .gtkw y PNG
#                         python3 capturar_ondas.py --capturar lcd_detalle -> solo esa vista
import os, sys, subprocess, time, atexit
AQUI = os.path.dirname(os.path.abspath(__file__))
CAPTURAS = os.path.join(AQUI, '..', '..', 'docs', 'capturas')

# Formatos de GTKWave: bit, hex, dec, con signo, ASCII, analogico y traducido
B, H, D, SD, ASC = '@28', '@22', '@24', '@420', '@820'
ANALOGO = '@8024'
def tr(filtro):   return ('@2024', filtro)        # decimal traducido a nombres
def comentario(txt): return ('@200', '-' + txt)

def gtkw(vcd, filas):
    lineas = [f'[dumpfile] "{vcd}"', '[timestart] 0', '[size] 1600 900', '[pos] 0 0',
              '[sst_width] 1', '[signals_width] 250', '[sst_expanded] 0']
    altura = 0
    for f in filas:
        if isinstance(f, tuple) and f[0] == '@2024':     # (formato, filtro, senal)
            lineas += ['@2024', f'^1 filtros/{f[1]}', f[2]]; altura += 1
        elif isinstance(f, tuple) and f[0] == ANALOGO:   # (ANALOGO, senal, filas extra)
            lineas += [ANALOGO, f[1], '@20000'] + ['-'] * f[2]; altura += 1 + f[2]
        elif isinstance(f, tuple) and f[0] == '@200':
            lineas += list(f); altura += 1
        else:
            lineas += [f[0], f[1]]; altura += 1
    return '\n'.join(lineas) + '\n', altura

VISTAS = {
  # nombre: (vcd, [filas], (inicio, fin) en unidades del VCD o None = todo)
  'control_completo': ('ondas_control.vcd', [
      comentario('Pedidos'),
      (B, 'tb_control.pedir_manual'), (B, 'tb_control.pedir_auto'), (B, 'tb_control.tolva_llena'),
      comentario('Maquina de estados'),
      ('@2024', 'estados_control.txt', 'tb_control.estado[2:0]'),
      (B, 'tb_control.servo_abrir'),
      (ANALOGO, 'tb_control.apertura_ms[10:0]', 2),
      comentario('Bascula'),
      (ANALOGO, 'tb_control.gramos[13:0]', 3),
      (D, 'tb_control.gramos[13:0]'), (D, 'tb_control.meta[14:0]'),
      comentario('Resultado'),
      (B, 'tb_control.fin'),
      ('@2024', 'resultados.txt', 'tb_control.resultado[2:0]'),
  ], None),
  'control_servicio': ('ondas_control.vcd', None, (900000000, 6600000000)),
  'servo_completo': ('ondas_servo.vcd', [
      (B, 'tb_servo.abrir'),
      ('@2024', 'estados_servo.txt', 'tb_servo.dut.estado[1:0]'),
      (B, 'tb_servo.girando'),
      (ANALOGO, 'tb_servo.dut.resta[11:0]', 2),
      (B, 'tb_servo.pwm'),
      (D, 'tb_servo.ancho_pulso_us[15:0]'),
  ], None),
  'servo_detalle': ('ondas_servo.vcd', None, (150000000000, 290000000000)),
  'teclado_completo': ('ondas_teclado.vcd', [
      (B, 'tb_teclado.oprimida'),
      ('@28', 'tb_teclado.col[3:0]'), ('@28', 'tb_teclado.fila[3:0]'),
      ('@2024', 'estados_teclado.txt', 'tb_teclado.dut.estado[1:0]'),
      (D, 'tb_teclado.dut.repetidas[2:0]'),
      (D, 'tb_teclado.tecla[3:0]'), (B, 'tb_teclado.tecla_lista'),
  ], None),
  'teclado_detalle': ('ondas_teclado.vcd', None, (8000000000, 40000000000)),
  'hx711_trama': ('ondas_bascula.vcd', [
      (B, 'tb_bascula.dout'), (B, 'tb_bascula.sck'),
      ('@2024', 'estados_hx711.txt', 'tb_bascula.hx.estado[2:0]'),
      (D, 'tb_bascula.hx.pulsos[4:0]'),
      (H, 'tb_bascula.dato[23:0]'), (SD, 'tb_bascula.dato[23:0]'),
      (B, 'tb_bascula.listo'),
  ], (99900000000, 100700000000)),
  'bascula_completo': ('ondas_bascula.vcd', [
      comentario('Ordenes'),
      (B, 'tb_bascula.tara'), (B, 'tb_bascula.calibrar'),
      comentario('Medida cruda del HX711 (celda al reves)'),
      (SD, 'tb_bascula.dato[23:0]'), (B, 'tb_bascula.listo'),
      comentario('Calibracion guardada'),
      (SD, 'tb_bascula.cero[23:0]'), (D, 'tb_bascula.k[15:0]'), (B, 'tb_bascula.signo'),
      comentario('Peso en gramos'),
      (ANALOGO, 'tb_bascula.gramos_prom[13:0]', 3),
      (D, 'tb_bascula.gramos_prom[13:0]'), (B, 'tb_bascula.sin_plato'),
  ], None),
  'lcd_completo': ('ondas_lcd.vcd', [
      ('@2024', 'estados_lcd.txt', 'tb_lcd.dut.estado[2:0]'),
      (D, 'tb_lcd.dut.paso[5:0]'),
      (B, 'tb_lcd.lcd_rs'), (B, 'tb_lcd.lcd_e'), (H, 'tb_lcd.lcd_d[3:0]'),
      (H, 'tb_lcd.dut.byte_r[7:0]'),
      (B, 'tb_lcd.fila'), (D, 'tb_lcd.col[3:0]'), (ASC, 'tb_lcd.caracter[7:0]'),
  ], None),
  'lcd_detalle': ('ondas_lcd.vcd', None, (69200000000, 71200000000)),
}
# En las vistas de detalle usamos las mismas senales que en la vista completa
for n, (v, f, z) in list(VISTAS.items()):
    if f is None:
        base = n.replace('_detalle', '_completo').replace('_servicio', '_completo')
        VISTAS[n] = (v, VISTAS[base][1], z)

def escribe_gtkw():
    hechos = {}
    for n, (vcd, filas, zoom) in VISTAS.items():
        texto, altura = gtkw(vcd, filas)
        nombre_gtkw = vcd.replace('.vcd', '.gtkw')
        if nombre_gtkw not in hechos:                    # un .gtkw por cada VCD (vista completa)
            open(os.path.join(AQUI, nombre_gtkw), 'w').write(texto)
            hechos[nombre_gtkw] = True
        open(os.path.join('/tmp', f'vista_{n}.gtkw'), 'w').write(texto)
        VISTAS[n] = (vcd, filas, zoom, altura)
    print('archivos .gtkw listos')

def captura():
    os.makedirs(CAPTURAS, exist_ok=True)
    xvfb = subprocess.Popen(['Xvfb', ':98', '-screen', '0', '1600x1200x24'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    atexit.register(xvfb.terminate)          # cerramos Xvfb al salir
    time.sleep(2)
    entorno = dict(os.environ, DISPLAY=':98')
    solo = [a for a in sys.argv[1:] if not a.startswith('--')]
    for n, (vcd, filas, zoom, altura) in VISTAS.items():
        if solo and n not in solo: continue
        alto = 130 + 21 * altura + 25
        texto = open(f'/tmp/vista_{n}.gtkw').read().replace('[size] 1600 900', f'[size] 1600 {alto}')
        open(f'/tmp/vista_{n}.gtkw', 'w').write(texto)
        tcl = 'gtkwave::/Time/Zoom/Zoom_Full\n' if zoom is None else f'gtkwave::setZoomRangeTimes {zoom[0]} {zoom[1]}\n'
        open('/tmp/vista.tcl', 'w').write(tcl)
        g = subprocess.Popen(['gtkwave', vcd, f'/tmp/vista_{n}.gtkw', '-S', '/tmp/vista.tcl'],
                             cwd=AQUI, env=entorno, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(5)
        salida = os.path.join(CAPTURAS, f'gtkwave_{n}.png')
        subprocess.run(['import', '-window', 'root', '-crop', f'1600x{alto}+0+0', '+repage', salida], env=entorno, check=True)
        g.terminate(); g.wait()
        print('captura', salida)

escribe_gtkw()
if '--capturar' in sys.argv:
    captura()
