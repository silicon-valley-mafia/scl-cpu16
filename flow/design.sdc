# design.sdc -- 10 MHz system clock; gpi/gio/boot inputs are asynchronous (2-FF synchronised in RTL)
create_clock -name clk -period 100 [get_ports clk]
set_clock_uncertainty 1.0 [get_clocks clk]
set_input_delay  20 -clock clk [delete_from_list [all_inputs] [get_ports clk]]
set_output_delay 20 -clock clk [all_outputs]
set_load 0.5 [all_outputs]
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports boot_hold]
