`timescale 1ns/1ps
// tb_cpu16.v -- self-checking testbench for cpu16_core.
// A behavioural 23LC1024 SPI SRAM (sequential mode, READ 03 / WRITE 02, mode 0, 20 ns output delay) holds the
// program. For each program: hold BOOT_HOLD, load tb/progs/<name>.hex, release, wait for HALTED, then compare
// every word listed in <name>.exp (produced by the Python ISS tools/cpu16.py) and the final {gio_oen, gpo}.
// Only chip ports are observed, so the same bench runs on the gate-level netlist.
// +progdir=<dir> overrides tb/progs (gate-level runs execute in another directory).
module tb_cpu16;
    reg clk = 0, rst_n = 0, boot_hold = 1, gpi0 = 1, gpi1 = 0;
    wire sck, cs_n, mosi, halted, gpo, gio_oen;
    reg  miso_r = 0;
    wire miso = cs_n ? 1'b0 : miso_r;
    wire gio_in = gio_oen ? 1'b1 : 1'b0;      // external pull-up, open-drain pin
    always #50 clk = ~clk;                      // 10 MHz

    cpu16_core dut (.clk(clk), .rst_n(rst_n), .boot_hold(boot_hold), .spi_miso(miso), .gpi0(gpi0), .gpi1(gpi1),
                    .gio_in(gio_in), .spi_sck(sck), .spi_cs_n(cs_n), .spi_mosi(mosi), .halted(halted),
                    .gpo(gpo), .gio_oen(gio_oen));

    // ------------------------------------------------------------ 23LC1024 model
    reg [7:0]  mem [0:131071];
    integer    n;
    reg [7:0]  cmd, shin, obyte;
    reg [23:0] addr;
    integer    bad_cmd = 0;
    always @(negedge cs_n) n = 0;
    always @(posedge sck) if (!cs_n) begin
        shin = {shin[6:0], mosi}; n = n + 1;
        if (n == 8) begin cmd = shin; if (cmd != 8'h03 && cmd != 8'h02) bad_cmd = bad_cmd + 1; end
        else if (n > 8 && n <= 32) addr = {addr[22:0], mosi};
        if (n > 32 && cmd == 8'h02 && ((n - 32) % 8 == 0)) begin mem[addr[16:0]] = shin; addr = addr + 1; end
    end
    always @(negedge sck) if (!cs_n && cmd == 8'h03 && n >= 32) begin
        if ((n - 32) % 8 == 0) begin obyte = mem[addr[16:0]]; addr = addr + 1; end
        miso_r <= #20 obyte[7 - ((n - 32) % 8)];
    end

    // ------------------------------------------------------------ program runner
    reg [15:0] wbuf [0:65535];
    reg [8*200-1:0] pdir, fname;
    integer i, fd, r, a, v, checks = 0, errors = 0, cyc;

    task run_prog(input [8*16-1:0] name);
        begin
            boot_hold = 1;
            repeat (4) @(posedge clk);
            for (i = 0; i < 65536; i = i + 1) wbuf[i] = 16'h0000;
            $sformat(fname, "%0s/%0s.hex", pdir, name);
            $readmemh(fname, wbuf);
            for (i = 0; i < 65536; i = i + 1) begin mem[2*i] = wbuf[i][15:8]; mem[2*i+1] = wbuf[i][7:0]; end
            @(negedge clk) boot_hold = 0;
            cyc = 0;
            while (!halted && cyc < 2000000) begin @(posedge clk); cyc = cyc + 1; end
            checks = checks + 1;
            if (!halted) begin errors = errors + 1; $display("FAIL %0s: no HALT after %0d cycles", name, cyc); end
            $sformat(fname, "%0s/%0s.exp", pdir, name);
            fd = $fopen(fname, "r");
            if (fd == 0) begin errors = errors + 1; $display("FAIL %0s: cannot open %0s", name, fname); end
            else begin
                r = $fscanf(fd, "%h %h\n", a, v);
                while (r == 2) begin
                    checks = checks + 1;
                    if (a == 32'h10000) begin
                        if ({gio_oen, gpo} !== v[1:0]) begin
                            errors = errors + 1; $display("FAIL %0s: {gio_oen,gpo} = %b, expected %b", name, {gio_oen, gpo}, v[1:0]);
                        end
                    end else if ({mem[2*a], mem[2*a+1]} !== v[15:0]) begin
                        errors = errors + 1;
                        $display("FAIL %0s: mem[%04h] = %04h, expected %04h", name, a, {mem[2*a], mem[2*a+1]}, v[15:0]);
                    end
                    r = $fscanf(fd, "%h %h\n", a, v);
                end
                $fclose(fd);
            end
            $display("prog %0s: halted after %0d cycles", name, cyc);
        end
    endtask

    initial begin
        if (!$value$plusargs("progdir=%s", pdir)) pdir = "tb/progs";
        repeat (5) @(posedge clk);
        rst_n = 1;
        run_prog("t_alu");
        run_prog("t_mem");
        run_prog("t_branch");
        run_prog("t_rand1");
        run_prog("t_rand2");
        run_prog("t_rand3");
        run_prog("t_hazard");
        // BOOT_HOLD must hold the SPI bus idle and clear HALTED
        boot_hold = 1; repeat (5) @(posedge clk);
        checks = checks + 1;
        if (cs_n !== 1'b1 || sck !== 1'b0 || halted !== 1'b0) begin
            errors = errors + 1; $display("FAIL boot_hold: cs_n=%b sck=%b halted=%b", cs_n, sck, halted);
        end
        checks = checks + 1;
        if (bad_cmd != 0) begin errors = errors + 1; $display("FAIL: %0d SPI transfers with an unknown command", bad_cmd); end
        $display("RESULT: %0d checks, %0d errors", checks, errors);
        if (errors == 0) $display("ALL TESTS PASSED"); else $display("TESTS FAILED");
        $finish;
    end
endmodule
