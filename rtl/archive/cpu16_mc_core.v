// cpu16_mc_core -- ARCHIVED v0.2 multi-cycle core (replaced by the 5-stage pipeline in rtl/cpu16_core.v). Not synthesised.
// ISA: docs/SPEC.md v0.2. All ports are scalar (one pad each), single clock domain, synchronous reset.
// Each instruction: fetch = one 48-bit SPI READ (cmd 03, 24-bit byte address, 16 data bits), SCK = clk/2.
`timescale 1ns/1ps
module cpu16_mc_core (
    input  clk,
    input  rst_n,       // pad reset, active low
    input  boot_hold,   // 1 = CPU held in reset, SPI idle (host may load the SRAM)
    input  spi_miso,
    input  gpi0,
    input  gpi1,
    input  gio_in,      // bidirectional open-drain pin, input side
    output spi_sck,
    output spi_cs_n,
    output spi_mosi,
    output halted,
    output gpo,
    output gio_oen      // 0 = pull the gio pin low, 1 = release
);
    // ---------------------------------------------------------------- reset + input synchronisers
    reg [1:0] rst_sy, s_gpi0, s_gpi1, s_gio;
    always @(posedge clk) begin
        rst_sy <= {rst_sy[0], rst_n & ~boot_hold};
        s_gpi0 <= {s_gpi0[0], gpi0};
        s_gpi1 <= {s_gpi1[0], gpi1};
        s_gio  <= {s_gio[0], gio_in};
    end
    wire rst = ~rst_sy[1];

    // ---------------------------------------------------------------- SPI master (mode 0, SCK = clk/2)
    reg [47:0] sr;
    reg [5:0]  bitc;
    reg        busy, ph, fin, done, sck_r, cs_r, mosi_r;
    reg        start;                 // combinational request from the controller
    reg [7:0]  s_cmd;
    reg [15:0] s_addr, s_wdata;
    always @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            busy <= 1'b0; ph <= 1'b0; fin <= 1'b0; sck_r <= 1'b0; cs_r <= 1'b1; mosi_r <= 1'b0;
        end else if (start) begin
            sr <= {s_cmd, 7'b0, s_addr, 1'b0, s_wdata};
            mosi_r <= s_cmd[7]; cs_r <= 1'b0; busy <= 1'b1; ph <= 1'b0; fin <= 1'b0; bitc <= 6'd47;
        end else if (fin) begin
            cs_r <= 1'b1; busy <= 1'b0; fin <= 1'b0; done <= 1'b1;
        end else if (busy) begin
            if (!ph) begin
                sck_r <= 1'b1; ph <= 1'b1; sr <= {sr[46:0], spi_miso};
            end else begin
                sck_r <= 1'b0; ph <= 1'b0;
                if (bitc == 6'd0) fin <= 1'b1;
                else begin bitc <= bitc - 6'd1; mosi_r <= sr[47]; end
            end
        end
    end
    assign spi_sck = sck_r;
    assign spi_cs_n = cs_r;
    assign spi_mosi = mosi_r;

    // ---------------------------------------------------------------- registers + decode
    localparam S_FETCH = 3'd0, S_FWAIT = 3'd1, S_EXEC = 3'd2, S_MEM = 3'd3, S_SHIFT = 3'd4, S_HALT = 3'd5;
    reg [2:0]  st;
    reg [15:0] pc, ir;
    reg [3:0]  scnt;
    reg        halt_r, gpo_r, gio_r;
    reg [15:0] rf [1:7];

    wire [3:0]  op = ir[15:12];
    wire [2:0]  rd = ir[11:9];
    wire [2:0]  rs = ir[8:6];
    wire [2:0]  rt = ir[5:3];
    wire [2:0]  fn = ir[2:0];
    wire [15:0] imm6  = {{10{ir[5]}}, ir[5:0]};
    wire [15:0] imm12 = {{4{ir[11]}}, ir[11:0]};
    wire [2:0]  ra = (st == S_SHIFT) ? rd : rs;
    wire [2:0]  rb = (op == 4'h0 || op == 4'hC) ? rt : rd;
    wire [15:0] A  = (ra == 3'd0) ? 16'd0 : rf[ra];
    wire [15:0] B  = (rb == 3'd0) ? 16'd0 : rf[rb];
    wire [15:0] pcn   = pc + 16'd1;
    wire [15:0] eaddr = A + imm6;

    reg [15:0] alu;
    always @* case (fn)
        3'd0: alu = A + B;
        3'd1: alu = A - B;
        3'd2: alu = A & B;
        3'd3: alu = A | B;
        3'd4: alu = A ^ B;
        3'd5: alu = {15'd0, $signed(A) < $signed(B)};
        3'd6: alu = {15'd0, A < B};
        default: alu = A;
    endcase
    wire [15:0] sh1 = (fn[1:0] == 2'd0) ? {A[14:0], 1'b0} :
                      (fn[1:0] == 2'd1) ? {1'b0, A[15:1]} : {A[15], A[15:1]};

    // register-file write port (one write per cycle) + SPI requests
    reg        we;
    reg [2:0]  wa;
    reg [15:0] wd;
    always @* begin
        we = 1'b0; wa = rd; wd = alu;
        start = 1'b0; s_cmd = 8'h03; s_addr = pc; s_wdata = 16'd0;
        case (st)
        S_FETCH: if (!busy) start = 1'b1;
        S_EXEC: case (op)
            4'h0: we = 1'b1;
            4'hC: begin we = 1'b1; wd = A; end
            4'h1: begin we = 1'b1; wd = eaddr; end
            4'h2: begin start = 1'b1; s_addr = eaddr; end
            4'h3: begin start = 1'b1; s_cmd = 8'h02; s_addr = eaddr; s_wdata = B; end
            4'h6: begin we = 1'b1; wd = {ir[8:0], 7'd0}; end
            4'hD: begin we = 1'b1; wd = B | {7'd0, ir[8:0]}; end
            4'h8: begin we = 1'b1; wa = 3'd7; wd = pcn; end
            4'hA: begin we = 1'b1; wd = {13'd0, s_gio[1], s_gpi1[1], s_gpi0[1]}; end
            default: ;
            endcase
        S_MEM:   if (done && op == 4'h2) begin we = 1'b1; wd = sr[15:0]; end
        S_SHIFT: begin we = 1'b1; wd = sh1; end
        default: ;
        endcase
    end
    always @(posedge clk) if (we && wa != 3'd0) rf[wa] <= wd;

    // ---------------------------------------------------------------- control FSM
    always @(posedge clk) begin
        if (rst) begin
            st <= S_FETCH; pc <= 16'd0; halt_r <= 1'b0; gpo_r <= 1'b0; gio_r <= 1'b1; ir <= 16'hE000; scnt <= 4'd0;
        end else case (st)
        S_FETCH: if (!busy) st <= S_FWAIT;
        S_FWAIT: if (done) begin ir <= sr[15:0]; st <= S_EXEC; end
        S_EXEC: begin
            pc <= pcn; st <= S_FETCH;
            case (op)
            4'hC: begin scnt <= B[3:0]; if (B[3:0] != 4'd0) st <= S_SHIFT; end
            4'h2, 4'h3: st <= S_MEM;
            4'h4: if (A == B) pc <= pcn + imm6;
            4'h5: if (A != B) pc <= pcn + imm6;
            4'h7, 4'h8: pc <= pcn + imm12;
            4'h9: pc <= A;
            4'hB: begin gpo_r <= A[0]; gio_r <= A[1]; end
            4'hF: begin st <= S_HALT; halt_r <= 1'b1; end
            default: ;
            endcase
        end
        S_MEM:   if (done) st <= S_FETCH;
        S_SHIFT: begin scnt <= scnt - 4'd1; if (scnt == 4'd1) st <= S_FETCH; end
        default: ;   // S_HALT: stay until reset / boot_hold
        endcase
    end
    assign halted = halt_r;
    assign gpo = gpo_r;
    assign gio_oen = gio_r;
endmodule
