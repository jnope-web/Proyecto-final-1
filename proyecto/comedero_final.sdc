# Restricciones de tiempo: el reloj de la tarjeta es de 50 MHz (periodo de 20 ns)
create_clock -name clk_50m -period 20.000 [get_ports {clk_50m}]
derive_clock_uncertainty
# Las demas entradas y las salidas son lentas comparadas con el reloj: no las analizamos
set_false_path -from [remove_from_collection [all_inputs] [get_ports {clk_50m}]]
set_false_path -to [all_outputs]
