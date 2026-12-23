# design.sdc -- 10 MHz system clock; gpi/gio/boot inputs are asynchronous (2-FF synchronised in RTL)
create_clock -name clk -period 100 [get_ports clk]
set_clock_uncertainty 1.0 [get_clocks clk]
set_input_delay  20 -clock clk [delete_from_list [all_inputs] [get_ports clk]]
set_output_delay 20 -clock clk [all_outputs]
# Core outputs drive pad-cell input pins, not the board (the pad drives the board; its delay sits in the 20 ns output delay).
# Worst pad pin per cp8d_pads_max.lib (SCL_0.8-um-PDK): OTPD02/IN1 0.1351 pF; BPT101 IO+CORE 0.0746+0.0565 pF.
# 0.15 pF = worst pin + core-to-pad strap wire margin. (to1-to5 used 0.5 pF: 6 flops/buffers over max cap, 8 ns slew.)
set_load 0.15 [all_outputs]
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports boot_hold]
