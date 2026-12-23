`timescale 1ns/1ps
// gls_wrap.v -- gate-level simulation adaptor (our file, not part of the kit).
// The workflow renames the routed netlist module to cpu16_core_gate; all CPU16 ports are scalar, so this
// wrapper only restores the RTL module name, letting tb/tb_cpu16.v run unchanged on the gates.
// +define+SDF_FILE: back-annotate gls.sdf (copied into the run directory by the workflow) onto the gates.
module cpu16_core (
    input clk, input rst_n, input boot_hold, input spi_miso, input gpi0, input gpi1, input gio_in,
    output spi_sck, output spi_cs_n, output spi_mosi, output halted, output gpo, output gio_oen);
    cpu16_core_gate g (.clk(clk), .rst_n(rst_n), .boot_hold(boot_hold), .spi_miso(spi_miso), .gpi0(gpi0),
        .gpi1(gpi1), .gio_in(gio_in), .spi_sck(spi_sck), .spi_cs_n(spi_cs_n), .spi_mosi(spi_mosi),
        .halted(halted), .gpo(gpo), .gio_oen(gio_oen));
`ifdef SDF_FILE
    initial $sdf_annotate("gls.sdf", g);
`endif
endmodule
