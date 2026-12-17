# Comedero automático para mascotas en FPGA

**Proyecto final de Electrónica Digital I — Universidad Nacional de Colombia**

Comedero que decide **cuánto** y **cuándo** darle de comer a una mascota, y que **comprueba con una báscula** que la comida sí cayó al plato. Todo se maneja con un teclado 4×4 y una pantalla LCD 16×2, con el reloj interno de la FPGA.

**Autores:** Julian Ricardo Pinzón Rodríguez · Carlos David Camacho Urrea · John Harold Nope Aguilar

---

## Resumen rápido

| Aspecto | Lo que usamos |
|---|---|
| **FPGA** | Cyclone IV E `EP4CE6E22C8N` (Waveshare CoreEP4CE6 sobre la DVK601), reloj de 50 MHz |
| **Entradas** | Teclado matricial 4×4, celda de carga de 5 kg con módulo HX711, botón RESET |
| **Salidas** | Pantalla LCD 16×2 (modo 4 bits), servo MG996R de giro continuo, buzzer y 4 LED |
| **Lenguaje y estilo** | Verilog-2001, máquinas de Moore, `localparam` para los estados, reinicio asíncrono con liberación síncrona |
| **Herramientas** | Quartus Prime 25.1std Lite (Ubuntu en VirtualBox), Icarus Verilog, Verilator, GTKWave, Graphviz |
| **Tamaño del diseño** | 25 módulos, ~3300 líneas de Verilog, ~3600 elementos lógicos (57 % de la FPGA) |
| **Máquinas de estados** | 11 (control principal, servo, teclado, menús, pantalla, HX711, báscula, ración, horario, divisor/multiplicador, BCD) |
| **Verificación** | Banco de prueba del sistema completo: **21 de 21 comprobaciones correctas**, más 5 bancos cortos con capturas de GTKWave |

---

## Qué hace el comedero

- **Calcula la ración** según la especie (gato, perro o conejo), el peso de la mascota y las kilocalorías del alimento. Con eso obtiene la ración diaria y la divide entre el número de comidas.
- **Sirve solo a las horas programadas:** primera comida, cada cuántas horas se repite y cuántas comidas hay al día. La hora la lleva un reloj interno hecho con contadores de décadas.
- **Pesa lo que cae.** A la hora de comer, la máquina de estados principal pesa el plato, abre la compuerta con el servo, vigila el peso mientras cae la comida, cierra un poco antes de llegar a la meta (la comida que va en el aire también cuenta), espera a que el peso se asiente y verifica.
- **Avisa si algo falla:** si la comida no cae (tolva vacía), si falta el plato o si la báscula deja de responder, muestra el aviso en la pantalla y el buzzer suena 4 segundos.
- **Servir ahora:** con la tecla `D` sirve una porción en cualquier momento.
- **Modo demo:** el intervalo cuenta en minutos en vez de horas, para mostrarlo funcionando en la sustentación.

> **Nota sobre el alcance.** Al principio el proyecto también tenía un ESP32 (aplicación del celular) y un reloj DS3231 con memoria EEPROM. Como no tuvimos el ESP32 a tiempo, decidimos dejar ambos por fuera y quedarnos con un diseño que se maneja todo con el teclado y la pantalla.

---

## Hardware y herramientas

### Materiales

| Elemento | Detalle | Cómo lo conectamos |
|---|---|---|
| Tarjeta FPGA | Waveshare CoreEP4CE6 (`EP4CE6E22C8N`) sobre la DVK601 | USB-Blaster por JTAG |
| Teclado | Matricial 4×4 de membrana | Conector derecho, n.1 a n.8 |
| Pantalla | LCD 1602 (HD44780), modo de 4 bits | Conector izquierdo, n.1 a n.6, con los 5 V de la tarjeta |
| Báscula | Celda de carga de 5 kg + módulo HX711 | VCC a 3,3 V, DT y SCK con resistencias de 1 kΩ |
| Servo | MG996R (resultó ser de **giro continuo**) | Señal con 1 kΩ al n.19; potencia desde una fuente de laboratorio de 5 V con límite de 2 A |
| Buzzer y LED | Los de la DVK601 | Jumper Buzzer JMP puesto |
| Contraste del LCD | Divisor de 10 kΩ (a 5 V) y 1 kΩ (a GND) en el pin 3 | En lugar de un trimmer |
| Peso patrón | Un celular de 190 g | Lo usamos para calibrar |

### Software

| Herramienta | Para qué la usamos |
|---|---|
| Quartus Prime 25.1std Lite | Síntesis, asignación de pines, análisis de tiempos y programación |
| Ubuntu en VirtualBox | Donde instalamos Quartus (`~/altera_lite/25.1std/quartus/bin/`) |
| Icarus Verilog / Verilator | Simulación de los bancos de prueba |
| GTKWave | Ver las formas de onda |
| Graphviz | Dibujar los diagramas de estados y de bloques |

---

## Conexiones

> **Siempre conectamos todo con la tarjeta APAGADA.** El HX711 **nunca** va a 5 V (la FPGA trabaja a 3,3 V). El GND de la fuente del servo se une con el GND de la tarjeta.

| Periférico | Conexión | Diagrama |
|---|---|---|
| **Teclado** | Conector derecho n.1 a n.8 | `conexion_teclado.png` |
| **Pantalla LCD** | Conector izquierdo n.1 a n.6, con los 5 V de la tarjeta. Contraste: 10 kΩ a 5 V y 1 kΩ a GND en el pin 3. RW (pin 5) a GND | `conexion_lcd_paso4.png` |
| **HX711** | VCC a **3,3 V**, DT → 1 kΩ → n.9, SCK → 1 kΩ → n.10 | `conexion_bascula_paso6.png` |
| **Servo MG996R** | Señal → 1 kΩ → n.19; rojo y café a la fuente de laboratorio en 5 V con límite de 2 A; GND de la fuente unido al GND de la tarjeta | `conexion_servo_paso1.png` |

---

## Pines de la FPGA

| Señal | Pin FPGA | Conector DVK601 | Notas |
|---|---|---|---|
| `clk_50m` | PIN_23 | – | Reloj de 50 MHz de la tarjeta |
| `boton_reset_n` | PIN_125 | – | Botón RESET (0 al oprimir) |
| `lcd_rs` | PIN_59 | izquierdo n.1 | LCD pin 4 |
| `lcd_e` | PIN_60 | izquierdo n.2 | LCD pin 6 |
| `lcd_d[0..3]` | PIN_64, 65, 66, 67 | izquierdo n.3 a n.6 | LCD pines 11 a 14 (D4 a D7). RW (pin 5) a GND |
| `hx_dout` | PIN_70 | izquierdo n.9 | DT del HX711, con 1 kΩ |
| `hx_sck` | PIN_71 | izquierdo n.10 | SCK del HX711, con 1 kΩ |
| `servo` | PIN_84 | izquierdo n.19 | Señal del MG996R, con 1 kΩ |
| `tec_fila[0..3]` | PIN_58, 55, 54, 53 | derecho n.1 a n.4 | Pines 1 a 4 del teclado (con pull-up interno) |
| `tec_col[0..3]` | PIN_52, 51, 50, 49 | derecho n.5 a n.8 | Pines 5 a 8 del teclado |
| `zumbador_n` | PIN_1 | – | Buzzer de la DVK601 (**sin confirmar**) |
| `led[0..3]` | PIN_3, 7, 10, 11 | – | L1 latido, L2 compuerta abierta, L3 alarma, L4 reloj puesto |

---

## Estructura del repositorio

```text
Proyecto_Entrega_Final/
├── README.md                  <- este archivo
├── LEEME.txt                  <- resumen corto: conexiones, compilar y teclas
├── comedero_final.qpf / .qsf  <- proyecto de Quartus y asignación de pines
├── comedero_final.sdc         <- restricción de tiempo (reloj de 50 MHz)
├── comedero_final.v           <- MÓDULO SUPERIOR (pines y parámetros ajustables)
├── nucleo.v                   <- une todos los módulos del comedero
│
├── control_dispensador.v      <- máquina de estados principal (servir comida)
├── servo_giro.v               <- compuerta con servo de giro continuo
├── teclado_4x4.v              <- barrido y antirrebote del teclado
├── interfaz_teclado.v         <- menús (21 estados)
├── registros_config.v         <- banco de registros de la configuración (+ validación)
├── racion.v                   <- cálculo de gramos por día y por comida
├── multiplicador.v, divisor.v <- multiplicador y divisor secuenciales
├── horario.v                  <- ¿es hora de comer? ¿cuál es la próxima comida?
├── reloj_interno.v            <- hora HH:MM:SS con contadores de décadas
├── contador_modulo.v          <- contador módulo N (para el reloj)
├── hx711.v                    <- lectura serie de 24 bits del HX711
├── bascula.v                  <- de cuentas a gramos (tara, calibración, promedio)
├── pantalla.v, lcd_1602.v     <- qué escribimos en la LCD y cómo lo enviamos
├── bin_a_bcd.v, bin_a_bcd2.v, <- conversiones binario <-> BCD
│   ajuste_bcd.v, bcd_a_bin.v
├── valida_hora.v              <- revisa que una hora HHMM sea válida
├── zumbador.v                 <- pitidos y alarma
├── base_tiempos.v             <- pulsos de 10 us, 100 us, 1 ms, 100 ms y 1 s
├── reset_arranque.v           <- reinicio asíncrono con liberación síncrona
│
├── conexion_*.png             <- diagramas de conexión de cada periférico
├── resultado_simulacion.txt   <- salida del banco de prueba del sistema (21/21)
│
├── sim/
│   ├── tb_comedero.v          <- banco de prueba del sistema completo
│   ├── modelo_hx711.v         <- modelo del HX711 (solo simulación)
│   ├── modelo_lcd.v           <- modelo de la LCD (imprime lo que veríamos)
│   ├── modelo_teclado.v       <- modelo del teclado
│   └── ondas/                 <- bancos cortos para GTKWave
│       ├── tb_servo.v, tb_teclado.v, tb_bascula.v, tb_lcd.v, tb_control.v
│       ├── generar_ondas.sh   <- compila, corre y deja los .vcd
│       ├── capturar_ondas.py  <- escribe los .gtkw y saca las capturas
│       ├── ondas_*.vcd / .gtkw <- formas de onda y vistas de GTKWave
│       └── filtros/           <- nombres de los estados para GTKWave
│
└── docs/
    ├── diagramas/             <- diagramas de estados y de bloques (PNG)
    │   └── fuente/            <- archivos .dot y el script que los genera
    └── capturas/              <- capturas de GTKWave (PNG)
```

---

## Arquitectura del diseño

En el módulo superior `comedero_final.v` solo conectamos los pines y generamos las señales comunes: el reinicio (`reset_arranque`), los pulsos de tiempo (`base_tiempos`) y la hora (`reloj_interno`). Todo lo demás está en `nucleo.v`.

![Diagrama de bloques](docs/diagramas/diagrama_bloques.png)

*Diagrama de bloques del comedero. En amarillo, la máquina de estados principal.*

### Recorrido de la información

1. **Teclado, menús y registros:** con `teclado_4x4` leemos la tecla, con `interfaz_teclado` llevamos los menús y en `registros_config` guardamos la configuración solo si es válida.
2. **Ración:** en `racion` calculamos los gramos por día y por comida con un solo multiplicador y un solo divisor.
3. **Horario:** con `horario` recorremos las comidas del día y sabemos si es hora de comer y cuál es la próxima.
4. **Báscula:** con `hx711` leemos las 24 cuentas y en `bascula` las pasamos a gramos (tara, calibración, signo y promedio de 4).
5. **Control:** `control_dispensador` recibe el pedido (hora o tecla `D`), la porción y el peso, y con `servo_giro` movemos la compuerta.
6. **Salidas:** con `pantalla` y `lcd_1602` escribimos en la LCD, con `zumbador` hacemos los pitidos y en los LED mostramos el latido, la compuerta, la alarma y si el reloj ya está puesto.

### Módulos

| Módulo | Qué hace | Tema de clase |
|---|---|---|
| `reset_arranque` | Reinicio asíncrono con liberación síncrona | Sincronización |
| `base_tiempos` | Pulsos de 10 µs, 100 µs, 1 ms, 100 ms y 1 s | Contadores y divisores de frecuencia |
| `reloj_interno` + `contador_modulo` | Hora HH:MM:SS | Contadores de décadas en BCD |
| `teclado_4x4` | Barrido de columnas y antirrebote | Máquina de estados con ecuaciones |
| `interfaz_teclado` | Menús (21 estados) | Máquina de Moore grande |
| `registros_config` + `valida_hora` | Guarda la configuración si es válida | Registros con habilitación, comparadores |
| `racion` + `multiplicador` + `divisor` | Gramos por día y por comida | Ruta de datos + control, contador como máquina de estados |
| `horario` | Es hora de comer / próxima comida | Recorrido secuencial, comparación |
| `hx711` | Lectura serie de 24 bits | Registro de desplazamiento |
| `bascula` | Cuentas → gramos | Complemento a 2, extensión de signo, segmentación |
| `control_dispensador` | Servir la comida | Máquina principal (Moore) |
| `servo_giro` | Compuerta con servo de giro continuo | Moore con código Gray, PWM |
| `pantalla` + `lcd_1602` | Texto en la LCD | Multiplexores, ROM, protocolo de 4 bits |
| `bin_a_bcd`, `bin_a_bcd2`, `ajuste_bcd`, `bcd_a_bin` | Conversiones | Algoritmo de desplazar y sumar 3 |
| `zumbador` | Pitidos y alarma | Temporizadores |

---

## Máquinas de estados

En los diagramas, el estado inicial está en amarillo, debajo del nombre va el código binario y en café la salida de ese estado. Todas las máquinas están escritas de forma de transición, registro y salida por separado (Moore).

### Máquina principal: `control_dispensador.v`

```mermaid
stateDiagram-v2
    [*] --> REPOSO
    REPOSO --> MEDIR: pedido (hora o tecla D)
    MEDIR --> ABRIR: 4 medidas, meta = peso + porcion
    MEDIR --> FIN: falta plato / ya servido / bascula sin respuesta
    ABRIR --> LLENANDO: anota el peso al abrir
    LLENANDO --> ASENTAR: peso + 12 g >= meta, o 30 s
    LLENANDO --> FIN: 9,3 s sin subir el peso, o 1 s sin medidas
    ASENTAR --> VERIFICAR: espera 2,8 s
    VERIFICAR --> FIN: llego a la meta (tolerancia 3 g)
    VERIFICAR --> ABRIR: reintento (maximo 2)
    FIN --> REPOSO: publica el resultado
```

![Máquina de estados principal](docs/diagramas/fsm_control_dispensador.png)

*Máquina de estados principal. Los números entre paréntesis son el resultado que queda guardado al terminar.*

| Estado | Código | Compuerta | Qué hacemos | Sale a |
|---|---|---|---|---|
| `REPOSO` | 000 | cerrada | Esperamos un pedido (hora de comer o tecla `D`) | `MEDIR` |
| `MEDIR` | 001 | cerrada | Esperamos 4 medidas y calculamos la meta (peso actual + porción) | `ABRIR`, o `FIN` si falta el plato, ya está servido o la báscula no responde |
| `ABRIR` | 010 | abierta | Un ciclo: anotamos el peso al abrir (para saber si está cayendo comida) | `LLENANDO` |
| `LLENANDO` | 011 | abierta | Vigilamos el peso | `ASENTAR` si peso + 12 g ≥ meta o pasaron 30 s; `FIN` si en 9,3 s no subió el peso (tolva vacía) o si pasa 1 s sin medidas |
| `ASENTAR` | 100 | cerrada | Esperamos 2,8 s (1,3 s del giro + 1,5 s) a que la comida se asiente | `VERIFICAR` |
| `VERIFICAR` | 101 | cerrada | ¿Llegamos a la meta (con 3 g de tolerancia)? | `FIN`, o `ABRIR` para reintentar (máximo 2 veces) |
| `FIN` | 110 | cerrada | Un ciclo: publicamos el resultado | `REPOSO` |

**Resultados que publica la máquina principal**

| Resultado | Significado | Mensaje en pantalla |
|---|---|---|
| 1 | Servido | `SERVIDO 0040g` |
| 2 | El plato ya tenía la porción (solo comidas automáticas) | `PLATO YA SERVIDO` |
| 3 | No cayó comida | `TOLVA VACIA (#)` + alarma |
| 4 | Faltó comida después de los reintentos | `INCOMPLETO 0036g` |
| 5 | La báscula dejó de entregar medidas | `ERROR BASCULA(#)` + alarma |
| 6 | No hay plato | `FALTA PLATO (#)` + alarma |

Mientras sirve, la pantalla muestra `SIRVIENDO 0000g` con los gramos que van cayendo.

### Compuerta con servo de giro continuo: `servo_giro.v`

![FSM del servo](docs/diagramas/fsm_servo_giro.png)

*Usamos código Gray (00 → 01 → 11 → 10): entre estados vecinos solo cambia un bit.*

Como el servo **no sabe en qué ángulo está**, la posición la llevamos nosotros:

- **Abrir:** girar `SERVO_T_MS` ms con pulso `CENTRO + VEL` (1,9 ms) y detenerse (1,5 ms).
- **Cerrar:** girar el mismo tiempo al revés con `CENTRO − VEL` (1,1 ms).

Por eso, **antes de encender hay que dejar la compuerta cerrada a mano.**

### Teclado: `teclado_4x4.v`

![FSM del teclado](docs/diagramas/fsm_teclado_4x4.png)

*Barrido y antirrebote. C = la misma tecla en 5 barridos seguidos; L = 5 barridos sin ninguna tecla.*

Esta máquina la escribimos directamente con ecuaciones de estado. Cada milisegundo activamos una columna distinta (un barrido son 4 ms), así que aceptamos una tecla cuando lleva unos 20 ms quieta.

### Menús: `interfaz_teclado.v`

![FSM de los menús](docs/diagramas/fsm_interfaz_teclado.png)

*El código de cada estado es también el número de pantalla que muestra `pantalla.v`. En verde, los estados de un solo ciclo que dan una orden.*

### Pantalla: `lcd_1602.v`

![FSM de la LCD](docs/diagramas/fsm_lcd_1602.png)

*Envío de cada byte en dos mitades de 4 bits. Cada estado dura 100 µs.*

### HX711: `hx711.v`

![FSM del HX711](docs/diagramas/fsm_hx711.png)

*Lectura serie: 24 pulsos para el dato y uno más para dejar el HX711 en el canal A con ganancia 128.*

### Báscula: `bascula.v`

![FSM de la báscula](docs/diagramas/fsm_bascula.png)

*Un solo divisor para las tres divisiones (última medida / K, promedio / K y, al calibrar, promedio / peso patrón).*

```text
gramos = (medida - cero) / K          (con el signo invertido si la celda está al revés)
K      = (medida - cero) / peso_patron    (en la calibración)
```

### Ración, horario y las máquinas pequeñas

En `racion.v` numeramos los estados en el orden en que los recorremos, así que la máquina es un **contador con habilitación**.

| `racion.v` | `horario.v` |
|---|---|
| ![FSM ración](docs/diagramas/fsm_racion.png) | ![FSM horario](docs/diagramas/fsm_horario.png) |
| Los estados están numerados en el orden en que los recorremos. | Cada segundo recorremos las comidas del día y nos quedamos con la más cercana. |

| `divisor.v` / `multiplicador.v` | `bin_a_bcd.v` |
|---|---|
| ![FSM divisor y multiplicador](docs/diagramas/fsm_divisor_multiplicador.png) | ![FSM bin a BCD](docs/diagramas/fsm_bin_a_bcd.png) |
| Comparten la misma máquina de tres estados (un bit por ciclo). | El algoritmo de desplazar y sumar 3. |

---

## El cálculo de la ración

Usamos las fórmulas de energía de mantenimiento y las llevamos a números enteros (peso en décimas de kilo y densidad en kcal por 100 g):

| Especie | Fórmula | Con enteros |
|---|---|---|
| Gato | (30 · peso + 70) · 1,2 kcal/g | `(3*peso10 + 70) * 120 / dens` |
| Perro | (30 · peso + 70) · 1,6 kcal/g | `(3*peso10 + 70) * 160 / dens` |
| Conejo | 25 · peso | `peso10 * 25 / 10` |

Las tres tienen la forma `X * M / DV`, así que **bastó un multiplicador y un divisor** para todas. Después se divide entre el número de comidas.

**Ejemplo con los valores de arranque** — gato de 4,5 kg y alimento de 380 kcal/100 g:

```text
(3 · 45 + 70) · 120 / 380 = 64 g por día   (división entera)
```

Con 4 comidas quedan 16 g por comida, que es lo que muestra la pantalla: `GAT 0016g`.

**Ejemplo de la simulación** — perro de 12,0 kg y 360 kcal/100 g:

```text
(3 · 120 + 70) · 160 / 360 = 191 g por día
```

Con 4 comidas quedan 47 g por comida.

---

## Simulación

### Sistema completo: `sim/tb_comedero.v`

El banco de prueba maneja el comedero igual que en la tarjeta: oprime teclas, lee la pantalla simulada y pesa con un modelo del HX711 con la celda al revés y un modelo del servo de giro continuo. Para que no tarde horas, **aceleramos el tiempo** (1 s del comedero = 6 ms de simulación).

| # | Qué probamos | Qué comprobamos |
|---|---|---|
| 1 | Arranque | Hora `--:--:--`, tara automática, gato de 16 g, primera comida 06:00 |
| 2 | Calibración con 500 g | Sin calibrar marca 0 (celda al revés); calibrada marca 500 g |
| 3 | Hora 05:59 → comida de las 06:00 | Abrió sola, quedaron entre 13 y 24 g, próxima 12:00 |
| 4 | Perro de 12,0 kg, 360 kcal | 47 g por comida |
| 5 | Tecla `D` | Sirvió unos 47 g más |
| 6 | Horario 07:00, cada 12 h, 2 comidas | 95 g por comida, próxima 07:00 |
| 7 | Modo demo | Sirvió a las 07:01 y otra vez a las 07:02 |
| 7b | Comida automática con el plato lleno | `PLATO YA SERVIDO` y no abre |
| 8 | Tolva vacía | `TOLVA VACIA`, compuerta cerrada, la alarma suena y a los 5 s ya no; `#` borra el aviso |

**Resultado: 21 comprobaciones, TODAS CORRECTAS.** La salida completa está en [`resultado_simulacion.txt`](resultado_simulacion.txt) y en el [anexo](#anexo-salida-del-banco-de-prueba).

### Formas de onda en GTKWave

Para ver las señales por dentro hicimos cinco bancos cortos en `sim/ondas/`. Usamos un truco para que el eje de tiempo de GTKWave muestre el tiempo real: como los módulos solo cuentan pulsos de `base_tiempos`, pusimos el reloj en 2 µs y `CICLOS_10US = 5` (5 ciclos = 10 µs). El comportamiento es el mismo que con 50 MHz y la simulación es 100 veces más corta. En `tb_control.v` el reloj es de 1 ms y `tick_1ms` siempre vale 1.

#### Control principal: los tres casos

![Control completo](docs/capturas/gtkwave_control_completo.png)

*`tb_control.v`. Tres pedidos seguidos: (1) tecla `D` con el plato vacío → SERVIDO, 40 g exactos; (2) comida automática con el plato ya servido → PLATO YA SERVIDO sin abrir; (3) tolva vacía → a los 9,3 s sin subir el peso, TOLVA VACIA. `apertura_ms` es nuestro modelo de la compuerta, que tarda 1,3 s en abrir y en cerrar.*

![Control: detalle del primer servicio](docs/capturas/gtkwave_control_servicio.png)

*Detalle del primer servicio. Mandamos a cerrar la compuerta en 28 g (40 − 12 de anticipo); mientras el servo cierra siguen cayendo unos 10 g, y al verificar el plato tiene exactamente 40 g.*

#### Servo de giro continuo

![Servo completo](docs/capturas/gtkwave_servo_completo.png)

*`tb_servo.v`. Al pedir abrir, el servo gira 1300 ms con pulsos de 1900 µs; luego se detiene (1500 µs). Al pedir cerrar gira 1300 ms con pulsos de 1100 µs. `resta` es el contador de milisegundos que faltan.*

![Servo: detalle del PWM](docs/capturas/gtkwave_servo_detalle.png)

*Detalle del PWM de 50 Hz (periodo de 20 ms) justo cuando llega la orden de abrir: el pulso pasa de 1,5 ms a 1,9 ms.*

#### Teclado

![Teclado completo](docs/capturas/gtkwave_teclado_completo.png)

*`tb_teclado.v`. Oprimimos la tecla 5 con rebotes y luego la D. Cada tecla produce un solo pulso de `tecla_lista` (códigos 5 y 13), a pesar de los rebotes al oprimir y al soltar.*

![Teclado: detalle del barrido](docs/capturas/gtkwave_teclado_detalle.png)

*Detalle del barrido: una columna en 0 cada milisegundo (las otras en alta impedancia, `z`). La fila 1 baja solo cuando está activa la columna 1; después de 5 barridos iguales la máquina pasa por `CARGA` y `AVISA`.*

#### HX711 y báscula

![Trama del HX711](docs/capturas/gtkwave_hx711_trama.png)

*Una lectura del HX711: cuando DOUT baja, enviamos 25 pulsos de SCK (10 µs arriba y 10 µs abajo) y leemos un bit en cada uno. El dato `F99760` es −420000 en complemento a 2 (el plato vacío).*

![Báscula completa](docs/capturas/gtkwave_bascula_completo.png)

*`tb_bascula.v` con la celda al revés. Antes de calibrar, al poner el celular las cuentas bajan y la báscula cree que quitaron el plato (`sin_plato = 1`). Al calibrar con 190 g encuentra K = 430 y signo = 1; desde ahí marca 190 g, luego 0 g y luego 500 g. Por último quitamos el plato y se enciende `sin_plato`.*

#### Pantalla LCD

![LCD completo](docs/capturas/gtkwave_lcd_completo.png)

*`tb_lcd.v`. Los primeros 50 ms esperamos a que la pantalla arranque; después van las órdenes de configuración y los 32 caracteres. El modelo de la LCD imprimió `[COMEDERO FPGA ]` y `[UNAL - ED1 2026 ]`.*

![LCD: detalle](docs/capturas/gtkwave_lcd_detalle.png)

*Detalle de dos caracteres: la `C` (0x43) sale como 4 y luego 3, y la `O` (0x4F) como 4 y luego F, cada mitad con su pulso en E.*

---

## Cómo compilar, programar y simular

### Compilar y programar

```bash
cd Proyecto_Entrega_Final
~/altera_lite/25.1std/quartus/bin/quartus_sh --flow compile comedero_final
~/altera_lite/25.1std/quartus/bin/quartus_pgm -c USB-Blaster -m JTAG -o "p;output_files/comedero_final.sof"
```

> Si VirtualBox no ve el USB-Blaster: **Dispositivos → USB → Altera USB-Blaster** y luego `killall jtagd`.

### Simular el sistema completo

Con **Icarus** (tarda varios minutos):

```bash
iverilog -o tb_comedero sim/tb_comedero.v *.v sim/modelo_*.v && vvp tb_comedero
```

Con **Verilator** (alrededor de un minuto):

```bash
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-STMTDLY -Wno-INITIALDLY \
  -Wno-BLKANDNBLK -Wno-MULTIDRIVEN -Wno-UNOPTFLAT --Mdir /tmp/obj_sim \
  --top-module tb_comedero sim/tb_comedero.v $(ls *.v) sim/modelo_*.v && /tmp/obj_sim/Vtb_comedero
```

### Ver las formas de onda

```bash
cd sim/ondas
bash generar_ondas.sh          # compila, corre y deja los .vcd
gtkwave ondas_control.vcd ondas_control.gtkw
gtkwave ondas_servo.vcd   ondas_servo.gtkw
gtkwave ondas_teclado.vcd ondas_teclado.gtkw
gtkwave ondas_bascula.vcd ondas_bascula.gtkw
gtkwave ondas_lcd.vcd     ondas_lcd.gtkw
```

Los `.gtkw` ya traen las señales, los formatos y los nombres de los estados. Para volver a sacar las capturas: `python3 capturar_ondas.py --capturar` (usa Xvfb e ImageMagick).

### Volver a dibujar los diagramas

```bash
cd docs/diagramas/fuente && python3 genera_diagramas.py
```

---

## Cómo usar el comedero

### Cada vez que lo encendemos

> No hay memoria permanente: la configuración se pierde al apagar.

| Paso | Qué hacemos |
|---|---|
| 0 | Dejar la compuerta **cerrada a mano** (el servo no sabe dónde está) |
| 1 | Encender con el **plato vacío** (hace la tara sola a los 2 s) |
| 2 | **Calibrar:** poner el celular (190 g) → `* 2 0190 #` |
| 3 | **Poner la hora:** `C HHMM #` (mientras tanto muestra `--:--:--`) |

### Teclas en la pantalla principal

| Tecla | Qué hace |
|---|---|
| `A` | **Mascota:** 1 gato, 2 perro, 3 conejo → peso en kg con un decimal `#` → kcal por 100 g `#` |
| `B` | **Horario:** primera comida `HHMM` `#` → cada cuántas horas `#` → comidas por día `#` |
| `C` | **Poner la hora** |
| `D` | **Servir ahora:** *agrega* una porción a lo que haya en el plato (abre aunque el plato tenga comida). `PLATO YA SERVIDO` solo sale en las comidas automáticas cuando el plato ya tiene la porción |
| `*` | **Servicio:** 1 tara, 2 calibrar, 3 modo demo (el intervalo cuenta en minutos) |
| `#` | Segunda pantalla de información, o apagar la alarma |

Dentro de los menús: `#` acepta, `*` cancela.

### Pantalla principal

```text
|06:00:12 P=0019g|   hora y peso en el plato
|GAT 0016g >12:00|   especie, porción y próxima comida
```

---

## Parámetros ajustables

Están en `comedero_final.v`. Se pueden cambiar sin tocar el resto del diseño.

| Parámetro | Valor | Qué hace | Si lo cambiamos… |
|---|---|---|---|
| `SERVO_CENTRO` | 150 | Pulso con el servo detenido (×10 µs = 1,5 ms) | Si el servo "se arrastra" estando quieto, lo ajustamos con la prueba `servo360` |
| `SERVO_VEL` | 40 | Cuánto se aleja el pulso del centro al girar (0,4 ms) | Más alto = gira más rápido |
| `SERVO_T_MS` | 1300 | Milisegundos de giro para abrir o cerrar | Si la compuerta no abre completa, subirlo |
| `ANTICIPO_G` | 12 | Cerramos estos gramos antes de la meta | Si sirve de más, subirlo; si sirve de menos, bajarlo |
| `TOLERANCIA_G` | 3 | Error aceptado en la porción | Más alto = menos reintentos |
| `K_INICIAL` | 420 | Cuentas por gramo antes de calibrar | Solo sirve hasta la primera calibración |
| `ZUMB_PASIVO` | 0 | 1 si el buzzer es pasivo (solo hace "clic") | Genera un tono en vez de un nivel |
| `LED_ACTIVO_BAJO` | 1 | Los LED de la DVK601 encienden con 0 | – |
| `CICLOS_10US`, `BITS_RESET` | 500, 20 | Dependen del reloj de 50 MHz | **No cambiar** |

Dentro de `nucleo.v` dejamos los tiempos del control:

```verilog
T_SIN_FLUJO    = SERVO_T_MS + 8000   // 9,3 s sin que suba el peso -> tolva vacía
T_ASENTAR      = SERVO_T_MS + 1500   // 2,8 s para que el peso se asiente
MAX_REINTENTOS = 2
```

---

## Cómo lo construimos, paso a paso

No conectamos todo de una vez. Fuimos de lo más fácil a lo más difícil, probando **un periférico a la vez** con un proyecto pequeño de Quartus para cada paso. Así, cuando algo fallaba, sabíamos dónde buscar.

| Paso | Qué probamos | Qué vimos | Resultado |
|---|---|---|---|
| 0 | La tarjeta sola: Quartus, el USB-Blaster dentro de VirtualBox y los LED de la DVK601 | VirtualBox a veces "perdía" el USB-Blaster | Lo recuperamos con Dispositivos → USB y `killall jtagd` |
| 1 / 1b | El servo en el n.19 | Con la MB102 alimentada con 5 V no se movía; con la fuente de laboratorio a 5 V (límite 2 A) y tierra común, sí | Funcionó |
| 3 | Teclado 4×4 en el conector derecho, mostrando la tecla en los LED | Las 16 teclas coincidieron. Una columna fallaba por un cable flojo en el n.7. El pitido nunca sonó | Teclado bien, buzzer no |
| 4 | Pantalla LCD 16×2 en modo de 4 bits | Sin contraste no veíamos nada. Con 10 kΩ a 5 V y 1 kΩ a GND en el pin 3 la vemos bien | Funcionó |
| 5 | Lectura cruda del HX711 en la pantalla | El primer módulo estaba dañado (se quedaba en `7FFFFF` / `800000`). Lo cambiamos por uno nuevo y lo pasamos a 3,3 V | Funcionó con el módulo nuevo |
| 6 | Báscula en gramos: tara y calibración con el celular de 190 g | Marcaba 0 g aunque hubiera peso: la celda quedó montada al revés. Lo resolvimos en el código: al calibrar detectamos el signo | Funcionó |
| 8 | Reloj DS3231 | Lo probamos aparte, pero después decidimos no usarlo | No lo usamos |
| servo | Pruebas `servo_mg996r` y `servo360` | El MG996R no se queda en un ángulo: con 1,5 ms se detiene y con otros anchos gira sin parar | Medimos T = 1300 ms, V = 40, C = 150 |
| Integración | Todo junto (primero sin servo y después con él) | La hora sale `--:--:--` hasta ponerla (no hay DS3231). La alarma sonaba sin parar y la compuerta abría y cerraba muchas veces | Lo ajustamos ([ver problemas](#problemas-encontrados-y-soluciones)) |
| Simulación | El sistema completo, sin ESP32 ni DS3231, en el banco de prueba | 21 de 21 comprobaciones correctas | Funcionó |

El paso 7 (ESP32) no lo hicimos porque no teníamos el módulo, y más adelante decidimos quitarlo del proyecto junto con el DS3231.

### Cómo cambió el diseño

Al principio el comedero tenía, además de lo que hay hoy, un reloj DS3231 con una EEPROM para guardar la configuración, un servo manejado por ángulo y un ESP32 para usarlo desde el celular. Como no tuvimos el ESP32 a tiempo, quitamos el ESP32 y el DS3231 con su EEPROM y pasamos a un reloj interno. Después, al ver que nuestro MG996R era de giro continuo, cambiamos el manejo del servo por `servo_giro.v`. Lo que queda en el repositorio es ese diseño, **probado en la tarjeta**.

---

## Problemas encontrados y soluciones

| # | Problema | Causa | Solución |
|---|---|---|---|
| 1 | La báscula no respondía (peso siempre en 000) | El HX711 estaba alimentado a 5 V y la FPGA trabaja a 3,3 V | VCC del HX711 a 3,3 V y 1 kΩ en serie en DT y SCK |
| 2 | Lecturas fijas en `7FFFFF` / `800000` | El primer módulo HX711 estaba dañado | Lo cambiamos por uno nuevo; el nuevo leyó `F9935F` con el plato vacío |
| 3 | Con peso, la pantalla marcaba 0 g | La celda quedó montada al revés: al poner peso las cuentas bajan | En `bascula.v`, al calibrar guardamos `signo = 1` e invertimos la resta. Calibramos con `* 2 0190 #` |
| 4 | La LCD no mostraba nada | Faltaba el contraste en el pin 3 (V0) | Divisor de 10 kΩ a 5 V y 1 kΩ a GND |
| 5 | Las teclas de una columna no respondían | Cable flojo en el n.7 del conector | Lo ajustamos; no era el código |
| 6 | El servo no se movía | La MB102 necesita de 7 a 12 V en la entrada y la alimentábamos con 5 V | Fuente de laboratorio a 5 V con límite de 2 A y GND común con la tarjeta |
| 7 | El servo "giraba 180°" y se quedaba girando | El MG996R que teníamos es de giro continuo: el ancho del pulso fija la velocidad, no el ángulo | Hicimos `servo_giro.v`: abrir = girar T ms a `CENTRO+VEL` y detenerse; cerrar = girar T ms a `CENTRO-VEL`. Con la prueba `servo360` medimos T = 1300 ms, VEL = 40 y CENTRO = 150 |
| 8 | Con 500 g en el plato la compuerta abría y cerraba "como loca" | El control reintentaba 5 veces y pesaba antes de que el servo terminara de cerrar | `MAX_REINTENTOS = 2`, `T_ASENTAR = 1300 + 1500 ms` y `T_SIN_FLUJO = 1300 + 8000 ms` (el plazo cuenta también el giro) |
| 9 | La alarma de tolva vacía no paraba | Sonaba mientras durara el aviso | Suena solo 4 s; el aviso en pantalla queda hasta oprimir `#` |
| 10 | La porción automática se pasaba | Subimos el tiempo mínimo abierto y caía de más | Volvimos a `T_MIN_ABIERTO = 300 ms` y cerramos 12 g antes (`ANTICIPO_G = 12`) |
| 11 | En modo demo con intervalo de 1 minuto solo servía una vez | Disparábamos con el flanco de subida de `es_hora`, que en minutos seguidos no vuelve a bajar | Revisamos una vez por minuto, en el segundo 01 |
| 12 | El buzzer nunca sonó | No confirmamos el pin del buzzer de la DVK601 (usamos `PIN_1`) | Queda pendiente ([ver pendientes](#lo-que-quedó-pendiente)) |
| 13 | Al encender, la hora sale `--:--:--` | Sin DS3231 la FPGA no sabe la hora | Es lo esperado: la ponemos con `C HHMM #` |

---

## Conclusiones

- **Probar un periférico a la vez fue lo que más nos ayudó.** Cada falla (el HX711 dañado, el cable flojo del teclado, el contraste de la LCD, la alimentación del servo) la encontramos en su propio paso y no tuvimos que buscarla en el sistema completo.
- **Unos problemas eran de conexión y otros se arreglaron en el código.** El HX711 necesitaba 3,3 V y un módulo nuevo, pero la celda al revés la arreglamos en `bascula.v` detectando el signo al calibrar, sin desmontarla.
- **Cambiar la idea del servo.** Al ver que el MG996R era de giro continuo, en vez de mandarle un ángulo hicimos una máquina de estados que lleva la posición contando el tiempo de giro, con los valores que medimos en la tarjeta.
- **Máquinas con transición, registro y salida por separado** nos facilitó dibujarlas, explicarlas y cambiar un tiempo sin dañar lo demás.
- **Reutilizar hardware:** como las tres fórmulas de la ración tienen la misma forma, nos bastó un multiplicador y un divisor. En la báscula también usamos un solo divisor para las tres divisiones.
- **La simulación nos mostró errores** que en la tarjeta habrían sido difíciles de ver, como el modo demo que servía una sola vez. Con esos arreglos, el banco de prueba del sistema terminó con 21 de 21 comprobaciones correctas.
- **Quitar el ESP32 y el DS3231** nos dejó un diseño más sencillo, que probamos completo en la tarjeta y que podemos explicar parte por parte.

---

## Lo que quedó pendiente

- [ ] **Buzzer:** nunca sonó en la tarjeta. Falta confirmar su pin en la DVK601 (en el `.qsf` está `PIN_1`).
- [ ] **Memoria permanente:** hoy perdemos la configuración al apagar. Al principio teníamos una EEPROM para guardarla y se podría volver a conectar (`registros_config` ya tiene la entrada `cargar`).
- [ ] **Reloj DS3231:** con él no tendríamos que poner la hora en cada encendido.
- [ ] **Aplicación del celular** con el ESP32 que teníamos pensada al principio.
- [ ] **Interruptor de fin de carrera** en la compuerta, para no tener que cerrarla a mano antes de encender.

---

## Anexo: salida del banco de prueba

Contenido de `resultado_simulacion.txt`, generado por `sim/tb_comedero.v`. Las líneas entre barras son lo que mostraría la pantalla LCD en ese momento.

```text
=== COMEDERO (teclado + pantalla + bascula + servo) ===
1. Arranque
|--:--:-- P=0000g| |GAT 0016g >06:00|
ok sin hora puesta muestra --:--:--
ok tara automatica: P=0000g
ok valores iniciales: gato, 16 g por comida, primera 06:00
2. Calibrar con un peso patron de 500 g (celda al reves)
ok sin calibrar, la celda al reves marca 0
|--:--:-- P=0500g| |GAT 0016g >06:00|
ok calibrada: marca 500 g
ok sin peso: 0 g
3. Poner la hora 05:59 y esperar la comida automatica de las 06:00
|05:59:02 P=0000g| |GAT 0016g >06:00|
ok reloj en 05:59
|06:00:12 P=0019g| |GAT 0016g >12:00|
ok a las 06:00 abrio la compuerta sola
ok quedaron entre 13 y 24 g (porcion 16 g)
ok proxima comida 12:00
peso real en el plato: 19.8 g
4. Mascota con el teclado: perro de 12,0 kg, 360 kcal
|06:00:16 P=0019g| |PER 0047g >12:00|
ok perro guardado: 47 g por comida (4 comidas)
5. Servir ahora con D
|06:00:32 P=0067g| |PER 0047g >12:00|
ok D sirvio unos 47 g mas
el plato subio 47.4 g
6. Horario con el teclado: 07:00, cada 12 h, 2 comidas
|06:00:36 P=0067g| |PER 0095g >07:00|
ok 95 g por comida, proxima 07:00
7. Modo demo: comidas cada minuto
|07:00:03 P=0000g| |PER 0063g >07:01|
ok horario 07:01 guardado y modo demo encendido
|07:01:18 P=0065g| |PER 0063g >07:02|
ok en modo demo sirvio a las 07:01
|07:02:18 P=0065g| |PER 0063g >07:03|
ok y otra vez a las 07:02 (cada 1 minuto)
7b. Comida automatica con el plato lleno: no debe abrir
ok a las 07:03 avisa PLATO YA SERVIDO y no abre
8. Tolva vacia: debe cerrar y avisar
|07:03:30 P=0000g| |TOLVA VACIA (#) |
ok TOLVA VACIA y compuerta cerrada
ok la alarma suena
ok a los 5 s la alarma ya no suena pero el aviso sigue
|07:03:38 P=0000g| |PER 0063g >07:01|
ok # borra el aviso
RESULTADO: 21 comprobaciones, TODAS CORRECTAS
```

---

<sub>Universidad Nacional de Colombia — Electrónica Digital I · Diciembre de 2026</sub>
