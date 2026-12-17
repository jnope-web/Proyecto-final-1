# Con este script dibujamos los diagramas de estados y el diagrama de bloques
# del comedero (con Graphviz).
# Uso: python3 genera_diagramas.py   (deja los PNG en docs/diagramas/)
import subprocess, os
AQUI = os.path.dirname(os.path.abspath(__file__))
SALIDA = os.path.dirname(AQUI)

ESTILO = '''
  graph [fontname="Helvetica", fontsize=13, labelloc=t, pad=0.3, nodesep=0.55, ranksep=0.7, dpi=150];
  node  [fontname="Helvetica", fontsize=11, shape=circle, style=filled, fillcolor="#EAF2FB", color="#1F4E79", penwidth=1.4, fixedsize=false];
  edge  [fontname="Helvetica", fontsize=9.5, color="#404040", arrowsize=0.8];
'''

def estado(nombre, codigo, salida=None, inicial=False, color=None):
    etiqueta = f'<<b>{nombre}</b><br/><font point-size="9">{codigo}</font>'
    if salida:
        etiqueta += f'<br/><font point-size="8.5" color="#7A2E00">{salida}</font>'
    etiqueta += '>'
    extra = ', fillcolor="#FFF2CC", color="#B45F06"' if inicial else ''
    if color: extra = f', fillcolor="{color}"'
    return f'  {nombre} [label={etiqueta}{extra}];\n'

def dibuja(archivo, titulo, cuerpo, rankdir='LR'):
    dot = f'digraph G {{\n  rankdir={rankdir};\n  label=<<b>{titulo}</b>>;\n{ESTILO}{cuerpo}}}\n'
    ruta_dot = os.path.join(AQUI, archivo + '.dot')
    open(ruta_dot, 'w').write(dot)
    subprocess.run(['dot', '-Tpng', ruta_dot, '-o', os.path.join(SALIDA, archivo + '.png')], check=True)
    print('listo', archivo)

# ---------------------------------------------------------------------------
# 1. control_dispensador (maquina principal)
c = ''
c += estado('REPOSO', '000', 'compuerta cerrada', inicial=True)
c += estado('MEDIR', '001', 'compuerta cerrada')
c += estado('ABRIR', '010', 'abrir = 1')
c += estado('LLENANDO', '011', 'abrir = 1')
c += estado('ASENTAR', '100', 'compuerta cerrada')
c += estado('VERIFICAR', '101', 'compuerta cerrada')
c += estado('FIN', '110', 'anota resultado')
c += '''
  REPOSO -> MEDIR [label="pedido\\n(comida o tecla D)"];
  MEDIR -> ABRIR [label="4 medidas y\\nhay que servir"];
  MEDIR -> FIN [label="falta plato o ya servido (2/6)\\no 3 s sin medidas (5)"];
  ABRIR -> LLENANDO [label="siempre"];
  LLENANDO -> ASENTAR [label="peso + ANTICIPO >= meta\\no 30 s abierta"];
  LLENANDO -> FIN [label="9,3 s sin subir el peso (3)\\no 1 s sin medidas (5)"];
  ASENTAR -> VERIFICAR [label="paso 2,8 s"];
  VERIFICAR -> FIN [label="peso en tolerancia (1)\\no 2 reintentos (4)"];
  VERIFICAR -> ABRIR [label="falta comida:\\nreintenta", style=dashed];
  FIN -> REPOSO [label="siempre"];
  REPOSO -> REPOSO [label="sin pedido"];
  LLENANDO -> LLENANDO [label="vigila el peso"];
'''
dibuja('fsm_control_dispensador', 'control_dispensador.v: maquina de estados principal (Moore)', c)

# ---------------------------------------------------------------------------
# 2. servo_giro (servo de giro continuo, codigo Gray). Lo dibujamos con neato
#    y posiciones fijas para que quede como un cuadrado.
c = ''
c += estado('CERRADA', '00', 'pulso 1,5 ms (quieto)', inicial=True).replace('];', ', pos="0,3.4!"];')
c += estado('ABRIENDO', '01', 'pulso 1,9 ms (gira)').replace('];', ', pos="5.2,3.4!"];')
c += estado('ABIERTA', '11', 'pulso 1,5 ms (quieto)').replace('];', ', pos="5.2,0!"];')
c += estado('CERRANDO', '10', 'pulso 1,1 ms (gira al reves)').replace('];', ', pos="0,0!"];')
c += '''
  CERRADA -> ABRIENDO [label="abrir = 1\\n(carga 1300 ms)"];
  ABRIENDO -> ABIERTA [label="pasaron\\n1300 ms"];
  ABIERTA -> CERRANDO [label="abrir = 0\\n(carga 1300 ms)"];
  CERRANDO -> CERRADA [label="pasaron\\n1300 ms"];
  CERRADA:w -> CERRADA:n [label="abrir = 0"];
  ABIERTA:e -> ABIERTA:s [label="abrir = 1"];
  ABRIENDO:e -> ABRIENDO:n [label="cuenta"];
  CERRANDO:w -> CERRANDO:s [label="cuenta"];
'''
dot = 'digraph G {\n  layout=neato; splines=true; overlap=true;\n  label=<<b>servo_giro.v: compuerta con servo de giro continuo (Moore, codigo Gray)</b>>;\n' + ESTILO + '  node [width=2.1, fixedsize=true];\n' + c + '}\n'
ruta = os.path.join(AQUI, 'fsm_servo_giro.dot'); open(ruta, 'w').write(dot)
subprocess.run(['neato', '-Tpng', ruta, '-o', os.path.join(SALIDA, 'fsm_servo_giro.png')], check=True)
print('listo fsm_servo_giro')

# ---------------------------------------------------------------------------
# 3. teclado_4x4
c = ''
c += estado('BARRE', '00', 'recorre columnas', inicial=True)
c += estado('CARGA', '01', 'guarda el codigo')
c += estado('AVISA', '10', 'tecla_lista = 1')
c += estado('SUELTA', '11', 'espera soltar')
c += '''
  BARRE -> CARGA [label="C: misma tecla en\\n5 barridos (~20 ms)"];
  CARGA -> AVISA [label="siempre"];
  AVISA -> SUELTA [label="siempre"];
  SUELTA -> BARRE [label="L: 5 barridos\\nsin tecla"];
  BARRE -> BARRE [label="~C"];
  SUELTA -> SUELTA [label="~L"];
'''
dibuja('fsm_teclado_4x4', 'teclado_4x4.v: barrido y antirrebote (Moore)', c)

# ---------------------------------------------------------------------------
# 4. lcd_1602
c = ''
c += estado('ARRANQUE', '000', 'espera 50 ms', inicial=True)
c += estado('CARGA', '001', 'toma el byte')
c += estado('PONE', '010', 'RS y D7..D4')
c += estado('E_ALTO', '011', 'E = 1')
c += estado('E_BAJO', '100', 'E = 0, espera')
c += '''
  ARRANQUE -> CARGA [label="pasaron 50 ms"];
  CARGA -> PONE [label="100 us"];
  PONE -> E_ALTO [label="100 us"];
  E_ALTO -> E_BAJO [label="100 us"];
  E_BAJO -> PONE [label="falta la\\nmitad baja"];
  E_BAJO -> CARGA [label="byte completo\\n(paso + 1)"];
'''
dibuja('fsm_lcd_1602', 'lcd_1602.v: envio en modo de 4 bits (Moore)', c)

# ---------------------------------------------------------------------------
# 5. hx711
c = ''
c += estado('ESPERA', '000', 'SCK = 0', inicial=True)
c += estado('ALTO', '001', 'SCK = 1')
c += estado('BAJO', '010', 'SCK = 0, lee bit')
c += estado('FIN', '011', 'listo = 1')
c += estado('PAUSA', '100', 'descanso 1 ms')
c += '''
  ESPERA -> ALTO [label="DOUT = 0\\n(hay medida)"];
  ALTO -> BAJO [label="10 us"];
  BAJO -> ALTO [label="faltan pulsos"];
  BAJO -> FIN [label="van 25 pulsos"];
  FIN -> PAUSA [label="siempre"];
  PAUSA -> ESPERA [label="paso 1 ms"];
'''
dibuja('fsm_hx711', 'hx711.v: lectura serie de 24 bits (Moore)', c)

# ---------------------------------------------------------------------------
# 6. racion (contador con habilitacion)
c = ''
nombres = [('REPOSO','000'),('MULT','001'),('ESP_MULT','010'),('DIV1','011'),('ESP_DIV1','100'),('DIV2','101'),('ESP_DIV2','110'),('FIN','111')]
salidas = {'REPOSO':None,'MULT':'inicia X*M','ESP_MULT':None,'DIV1':'inicia /DV','ESP_DIV1':None,'DIV2':'inicia /ncom','ESP_DIV2':None,'FIN':'listo = 1'}
for i,(n,k) in enumerate(nombres):
    c += estado(n, k, salidas[n], inicial=(i==0))
c += '''
  REPOSO -> MULT [label="calcular"];
  MULT -> ESP_MULT [label="siempre"];
  ESP_MULT -> DIV1 [label="mult_listo"];
  DIV1 -> ESP_DIV1 [label="siempre"];
  ESP_DIV1 -> DIV2 [label="div_listo"];
  DIV2 -> ESP_DIV2 [label="siempre"];
  ESP_DIV2 -> FIN [label="div_listo"];
  FIN -> REPOSO [label="siempre"];
'''
dibuja('fsm_racion', 'racion.v: calculo de gramos por dia y por comida (contador con habilitacion)', c)

# ---------------------------------------------------------------------------
# 7. bascula
c = ''
c += estado('REPOSO', '000', None, inicial=True)
c += estado('INI_INST', '001', 'divide medida/K')
c += estado('ESP_INST', '010')
c += estado('INI_PROM', '011', 'divide prom/K')
c += estado('ESP_PROM', '100')
c += estado('PUBLICA', '111', 'nuevo = 1')
c += estado('INI_CAL', '101', 'divide prom/patron')
c += estado('ESP_CAL', '110')
c += '''
  REPOSO -> INI_CAL [label="calibrar\\n(prioridad)"];
  REPOSO -> INI_INST [label="llego medida"];
  INI_INST -> ESP_INST [label="siempre"];
  ESP_INST -> INI_PROM [label="div_listo"];
  INI_PROM -> ESP_PROM [label="siempre"];
  ESP_PROM -> PUBLICA [label="div_listo"];
  PUBLICA -> REPOSO [label="siempre"];
  INI_CAL -> ESP_CAL [label="siempre"];
  ESP_CAL -> REPOSO [label="div_listo\\n(K nuevo)"];
'''
dibuja('fsm_bascula', 'bascula.v: de cuentas del HX711 a gramos (Moore)', c)

# ---------------------------------------------------------------------------
# 8. horario
c = ''
c += estado('REPOSO', '000', None, inicial=True)
c += estado('CARGA', '001', 'hora actual, k = 0')
c += estado('MINUTOS', '010', 'comida k en min')
c += estado('FALTA', '011', 'min que faltan')
c += estado('COMPARA', '100', 'guarda la menor')
c += estado('FIN', '101', 'es_hora, proxima')
c += '''
  REPOSO -> CARGA [label="iniciar (cada 1 s)"];
  CARGA -> MINUTOS [label="siempre"];
  MINUTOS -> FALTA [label="siempre"];
  FALTA -> COMPARA [label="siempre"];
  COMPARA -> MINUTOS [label="no es la ultima\\n(k + 1)"];
  COMPARA -> FIN [label="era la ultima"];
  FIN -> REPOSO [label="siempre"];
'''
dibuja('fsm_horario', 'horario.v: es hora de comer y proxima comida (Moore)', c)

# ---------------------------------------------------------------------------
# 9. divisor / multiplicador y bin_a_bcd (las tres maquinas pequenas)
c = ''
c += estado('REPOSO', '00', None, inicial=True)
c += estado('OPERA', '01', 'un bit por ciclo')
c += estado('FIN', '10', 'listo = 1')
c += '''
  REPOSO -> OPERA [label="I (inicio)"];
  OPERA -> OPERA [label="~U"];
  OPERA -> FIN [label="U (ultimo bit)"];
  FIN -> REPOSO [label="siempre"];
  REPOSO -> REPOSO [label="~I"];
'''
dibuja('fsm_divisor_multiplicador', "divisor.v y multiplicador.v:   S1' = S0.U    S0' = ~S1.~S0.I + S0.~U", c)
c = ''
c += estado('CARGA', '00', 'toma el numero', inicial=True)
c += estado('DESPLAZA', '01', 'suma 3 y corre')
c += estado('ENTREGA', '10', 'bcd = resultado')
c += '''
  CARGA -> DESPLAZA [label="siempre"];
  DESPLAZA -> DESPLAZA [label="~U"];
  DESPLAZA -> ENTREGA [label="U (16 corrimientos)"];
  ENTREGA -> CARGA [label="siempre"];
'''
dibuja('fsm_bin_a_bcd', 'bin_a_bcd.v: desplazar y sumar 3', c)

# ---------------------------------------------------------------------------
# 10. interfaz_teclado (menus)
c = '  node [shape=box, style="rounded,filled", width=1.3];\n'
def caja(n, k, txt, color='#EAF2FB'):
    return f'  {n} [label=<<b>{n}</b> <font point-size="9">({k})</font><br/><font point-size="8.5">{txt}</font>>, fillcolor="{color}"];\n'
c += caja('PRINCIPAL', 0, 'hora, peso, proxima', '#FFF2CC')
c += caja('INFO', 1, 'gramos/dia, K')
c += caja('ESPECIE', 2, '1 gato 2 perro 3 conejo')
c += caja('PESO', 3, 'kg con un decimal')
c += caja('DENS', 4, 'kcal por 100 g')
c += caja('HINI', 5, '1a comida HHMM')
c += caja('INTERV', 6, 'cada cuantas horas')
c += caja('NCOM', 7, 'comidas por dia')
c += caja('RELOJ', 8, 'poner la hora HHMM')
c += caja('SERVICIO', 9, '1 tara 2 calibrar 3 demo')
c += caja('PATRON', 10, 'peso patron (g)')
c += caja('ESPERA', 11, 'respuesta del banco')
c += caja('MENSAJE', 12, 'mensaje 1,5 s')
for n,k,t in [('ESC_MASC',13,'graba mascota'),('ESC_HOR',14,'graba horario'),('PON_HORA',15,'carga la hora'),('TARA',16,'tara'),('CALIBRA',17,'calibra'),('DEMO',18,'cambia demo'),('SERVIR',19,'pide servir'),('ALARMA',20,'apaga alarma')]:
    c += caja(n, k, t, '#E2F0D9')
c += '''
  PRINCIPAL -> ESPECIE [label="A"];
  PRINCIPAL -> HINI [label="B"];
  PRINCIPAL -> RELOJ [label="C"];
  PRINCIPAL -> SERVIR [label="D"];
  PRINCIPAL -> SERVICIO [label="*"];
  PRINCIPAL -> INFO [label="# (sin alarma)"];
  PRINCIPAL -> ALARMA [label="# (con alarma)"];
  INFO -> PRINCIPAL [label="tecla"];
  ESPECIE -> PESO [label="1, 2 o 3"];
  PESO -> DENS [label="# (gato/perro)"];
  PESO -> ESC_MASC [label="# (conejo)"];
  DENS -> ESC_MASC [label="#"];
  HINI -> INTERV [label="#"];
  INTERV -> NCOM [label="#"];
  NCOM -> ESC_HOR [label="#"];
  RELOJ -> PON_HORA [label="# hora valida"];
  RELOJ -> MENSAJE [label="# hora invalida"];
  SERVICIO -> TARA [label="1"];
  SERVICIO -> PATRON [label="2"];
  SERVICIO -> DEMO [label="3"];
  PATRON -> CALIBRA [label="# (patron > 0)"];
  PATRON -> MENSAJE [label="# (patron = 0)"];
  ESPERA -> PRINCIPAL [label="sin respuesta", style=dashed];
  ESC_MASC -> ESPERA;
  ESC_HOR -> ESPERA;
  ESPERA -> MENSAJE [label="aceptado o\\nrechazado"];
  PON_HORA -> MENSAJE;
  TARA -> MENSAJE;
  CALIBRA -> MENSAJE;
  DEMO -> MENSAJE;
  MENSAJE -> PRINCIPAL [label="1,5 s o tecla"];
  SERVIR -> PRINCIPAL;
  ALARMA -> PRINCIPAL;
'''
c += '  label=<<b>interfaz_teclado.v: menus (Moore, 21 estados)</b><br/><font point-size="10">En todos los menus, * cancela y vuelve a PRINCIPAL (flechas omitidas). Verde = estados de un ciclo que dan una orden.</font>>;\n'
dot = 'digraph G {\n  rankdir=LR;\n' + ESTILO + c + '}\n'
ruta = os.path.join(AQUI, 'fsm_interfaz_teclado.dot'); open(ruta, 'w').write(dot)
subprocess.run(['dot', '-Tpng', ruta, '-o', os.path.join(SALIDA, 'fsm_interfaz_teclado.png')], check=True)
print('listo fsm_interfaz_teclado')

# ---------------------------------------------------------------------------
# 11. Diagrama de bloques del sistema
b = '''
digraph B {
  rankdir=LR; compound=true;
  graph [fontname="Helvetica", fontsize=13, pad=0.3, nodesep=0.35, ranksep=0.6, dpi=150,
         label=<<b>Diagrama de bloques del comedero</b>>, labelloc=t];
  node  [fontname="Helvetica", fontsize=10.5, shape=box, style="rounded,filled", fillcolor="#EAF2FB", color="#1F4E79"];
  edge  [fontname="Helvetica", fontsize=9, color="#404040"];
  subgraph cluster_ext_in { label="Perifericos de entrada"; style="dashed"; color="#888888"; fontsize=11;
    TEC [label="Teclado 4x4", fillcolor="#FCE4D6"]; CEL [label="Celda de carga\\n+ HX711 (3,3 V)", fillcolor="#FCE4D6"];
    RST [label="Boton RESET", fillcolor="#FCE4D6"]; OSC [label="Oscilador\\n50 MHz", fillcolor="#FCE4D6"]; }
  subgraph cluster_fpga { label="FPGA EP4CE6  (modulo superior)"; style="rounded"; color="#1F4E79"; fontsize=12;
    RA [label="reset_arranque"]; BT [label="base_tiempos\\n10 us ... 1 s"]; RI [label="reloj_interno\\nHH:MM:SS"];
    subgraph cluster_nucleo { label="nucleo.v"; style="rounded,dashed"; color="#5B9BD5"; fontsize=11;
      KB [label="teclado_4x4"]; UI [label="interfaz_teclado\\n(menus)"]; RC [label="registros_config\\n(+ valida)"];
      RAC [label="racion\\n(mult + div)"]; HOR [label="horario"]; HX [label="hx711"]; BAS [label="bascula\\n(tara, K)"];
      CTL [label="control_dispensador\\n(FSM principal)", fillcolor="#FFF2CC", color="#B45F06"];
      SG [label="servo_giro"]; PAN [label="pantalla\\n+ lcd_1602"]; ZB [label="zumbador"]; BCD [label="bin_a_bcd"]; }
  }
  subgraph cluster_ext_out { label="Perifericos de salida"; style="dashed"; color="#888888"; fontsize=11;
    LCD [label="LCD 16x2", fillcolor="#E2F0D9"]; SRV [label="Servo MG996R 360\\n(fuente 5 V, 2 A)", fillcolor="#E2F0D9"];
    BUZ [label="Buzzer y LED", fillcolor="#E2F0D9"]; }
  OSC -> BT; RST -> RA; RA -> BT [style=dotted, label="rst"]; BT -> RI [label="1 s"];
  TEC -> KB -> UI; UI -> RC [label="mascota,\\nhorario"]; RC -> RAC; RAC -> CTL [label="porcion"];
  UI -> RI [label="poner hora"]; RI -> HOR; RC -> HOR; HOR -> CTL [label="es hora"];
  UI -> CTL [label="servir (D)"]; CEL -> HX -> BAS; UI -> BAS [label="tara,\\ncalibrar"]; BAS -> CTL [label="gramos"];
  CTL -> SG [label="abrir"]; SG -> SRV [label="PWM"];
  BAS -> BCD; RAC -> BCD; BCD -> PAN; RI -> PAN; CTL -> PAN [label="estado"]; UI -> PAN [label="menu"]; PAN -> LCD;
  CTL -> ZB [label="alarma"]; UI -> ZB [label="tecla"]; ZB -> BUZ;
}
'''
ruta = os.path.join(AQUI, 'diagrama_bloques.dot'); open(ruta, 'w').write(b)
subprocess.run(['dot', '-Tpng', ruta, '-o', os.path.join(SALIDA, 'diagrama_bloques.png')], check=True)
print('listo diagrama_bloques')
