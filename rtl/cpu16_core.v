// cpu16_core.v -- 16-bit CPU, classic 5-stage pipeline IF / ID / EX / MEM / WB (docs/SPEC.md v1.0).
// Program + data live in an external SPI SRAM (23LC1024, mode 0); IF and MEM share one SPI master.
//   - forwarding EX/MEM -> EX and MEM/WB -> EX, write-through bypass WB -> ID (register file read in ID)
//   - load-use hazard: 1 bubble inserted into EX (IF/ID and PC hold)
//   - branches / jumps resolve in EX; a taken branch flushes IF/ID (2 instructions squashed)
//   - memory: the whole pipeline freezes while an SPI access is outstanding (MEM has priority over IF)
//   - HALT: when it leaves ID, fetching stops and younger instructions are squashed; `halted` rises when it reaches WB
// All ports scalar, single clock domain, synchronous reset. The archived multi-cycle core is rtl/archive/cpu16_mc_core.v.
`timescale 1ns/1ps
module cpu16_core (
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

    // ---------------------------------------------------------------- pipeline registers
    reg [15:0] pc;                       // address of the instruction being fetched
    reg [15:0] f_ir;  reg f_have;        // fetched instruction waiting to enter ID
    reg        stopping, halt_r, gpo_r, gio_r;
    reg        d_v;   reg [15:0] d_ir, d_pc1;                       // IF/ID
    reg        e_v;   reg [15:0] e_ir, e_pc1, e_a, e_b;             // ID/EX
    reg        m_v, m_we, m_lw, m_sw, m_halt, m_done;               // EX/MEM
    reg [2:0]  m_wa;  reg [15:0] m_res, m_sd, m_ld;
    reg        w_v, w_we, w_halt;                                   // MEM/WB
    reg [2:0]  w_wa;  reg [15:0] w_d;
    reg [15:0] rf [1:7];

    // ---------------------------------------------------------------- SPI master (mode 0, SCK = clk/2)
    // The request address/data come straight from pipeline registers that are frozen during the transfer.
    reg [15:0] rx;
    reg [5:0]  bitc;
    reg        busy, ph, fin, done, sck_r, cs_r, mosi_r, cur_mem;
    wire       need_mem = m_v && (m_lw || m_sw) && !m_done;
    wire       need_if  = !f_have && !stopping;
    wire       start    = !busy && !fin && !done && !halt_r && (need_mem || need_if);
    wire [7:0]  q_cmd   = (cur_mem && m_sw) ? 8'h02 : 8'h03;
    wire [15:0] q_addr  = cur_mem ? m_res : pc;
    wire [47:0] frame   = {q_cmd, 7'b0, q_addr, 1'b0, (cur_mem ? m_sd : 16'd0)};
    always @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            busy <= 1'b0; ph <= 1'b0; fin <= 1'b0; sck_r <= 1'b0; cs_r <= 1'b1; mosi_r <= 1'b0; cur_mem <= 1'b0;
        end else if (start) begin
            cur_mem <= need_mem; mosi_r <= 1'b0;          // bit 47 of both commands (02 / 03) is 0
            cs_r <= 1'b0; busy <= 1'b1; ph <= 1'b0; bitc <= 6'd47;
        end else if (fin) begin
            cs_r <= 1'b1; busy <= 1'b0; fin <= 1'b0; done <= 1'b1;
        end else if (busy) begin
            if (!ph) begin
                sck_r <= 1'b1; ph <= 1'b1; rx <= {rx[14:0], spi_miso};
            end else begin
                sck_r <= 1'b0; ph <= 1'b0;
                if (bitc == 6'd0) fin <= 1'b1;
                else begin bitc <= bitc - 6'd1; mosi_r <= frame[bitc - 6'd1]; end
            end
        end
    end
    assign spi_sck = sck_r;
    assign spi_cs_n = cs_r;
    assign spi_mosi = mosi_r;

    // ---------------------------------------------------------------- ID: decode + register read (WB bypass)
    wire [3:0] d_op = d_ir[15:12];
    wire [2:0] d_ra = d_ir[8:6];
    wire [2:0] d_rb = (d_op == 4'h0 || d_op == 4'hC) ? d_ir[5:3] : d_ir[11:9];
    wire [15:0] d_a = (d_ra == 3'd0) ? 16'd0 : (w_v && w_we && w_wa == d_ra) ? w_d : rf[d_ra];
    wire [15:0] d_b = (d_rb == 3'd0) ? 16'd0 : (w_v && w_we && w_wa == d_rb) ? w_d : rf[d_rb];

    // ---------------------------------------------------------------- EX: forwarding, ALU, branch
    wire [3:0] e_op = e_ir[15:12];
    wire [2:0] e_rd = e_ir[11:9];
    wire [2:0] e_ra = e_ir[8:6];
    wire [2:0] e_rb = (e_op == 4'h0 || e_op == 4'hC) ? e_ir[5:3] : e_ir[11:9];
    wire [2:0] fn   = e_ir[2:0];
    wire [15:0] imm6  = {{10{e_ir[5]}}, e_ir[5:0]};
    wire [15:0] imm9  = {7'd0, e_ir[8:0]};
    wire [15:0] imm12 = {{4{e_ir[11]}}, e_ir[11:0]};
    // a load in MEM is never forwarded from: the load-use stall guarantees it has reached WB first
    wire fwm_a = m_v && m_we && !m_lw && m_wa == e_ra;
    wire fwm_b = m_v && m_we && !m_lw && m_wa == e_rb;
    wire fww_a = w_v && w_we && w_wa == e_ra;
    wire fww_b = w_v && w_we && w_wa == e_rb;
    wire [15:0] A = fwm_a ? m_res : fww_a ? w_d : e_a;
    wire [15:0] B = fwm_b ? m_res : fww_b ? w_d : e_b;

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
    wire [3:0]  amt = B[3:0];
    // SRA in its own assignment: inside a ?: with unsigned operands, $signed(A) >>> n is evaluated
    // as unsigned and becomes a logical shift (Verilog expression-signedness rule, caught by syn2).
    wire signed [15:0] As = A;
    wire [15:0] sra_v = As >>> amt;
    wire [15:0] shv = (fn[1:0] == 2'd0) ? (A << amt) :
                      (fn[1:0] == 2'd1) ? (A >> amt) : sra_v;

    reg [15:0] e_res;
    reg        e_we;
    always @* begin
        e_we = 1'b1;
        case (e_op)
        4'h0:       e_res = alu;
        4'h1, 4'h2, 4'h3: begin e_res = A + imm6; e_we = (e_op == 4'h1 || e_op == 4'h2); end
        4'h6:       e_res = {e_ir[8:0], 7'd0};
        4'h8:       e_res = e_pc1;
        4'hA:       e_res = {13'd0, s_gio[1], s_gpi1[1], s_gpi0[1]};
        4'hC:       e_res = shv;
        4'hD:       e_res = B | imm9;
        default: begin e_res = 16'd0; e_we = 1'b0; end
        endcase
    end
    wire [2:0]  e_wa   = (e_op == 4'h8) ? 3'd7 : e_rd;
    wire        e_wr   = e_v && e_we && (e_wa != 3'd0);
    wire        taken  = e_v && ((e_op == 4'h4 && A == B) || (e_op == 4'h5 && A != B) ||
                                  e_op == 4'h7 || e_op == 4'h8 || e_op == 4'h9);
    wire [15:0] target = (e_op == 4'h9) ? A : e_pc1 + ((e_op == 4'h7 || e_op == 4'h8) ? imm12 : imm6);

    // ---------------------------------------------------------------- hazard control
    wire lu_stall = d_v && e_v && e_op == 4'h2 && e_rd != 3'd0 && (e_rd == d_ra || e_rd == d_rb);
    wire adv      = !rst && !halt_r && !busy && !need_mem && (f_have || stopping);
    wire d_halt   = d_v && d_op == 4'hF;

    // ---------------------------------------------------------------- WB: register file write
    always @(posedge clk) if (w_v && w_we) rf[w_wa] <= w_d;

    // ---------------------------------------------------------------- pipeline update
    always @(posedge clk) begin
        if (rst) begin
            pc <= 16'd0; f_have <= 1'b0; f_ir <= 16'hE000; stopping <= 1'b0; halt_r <= 1'b0;
            gpo_r <= 1'b0; gio_r <= 1'b1;
            d_v <= 1'b0; e_v <= 1'b0; m_v <= 1'b0; m_done <= 1'b0; w_v <= 1'b0;
        end else begin
            // SPI completion: deliver to the requester
            if (done) begin
                if (cur_mem) begin m_done <= 1'b1; m_ld <= rx; end
                else begin f_have <= 1'b1; f_ir <= rx; end
            end
            if (w_v && w_halt) halt_r <= 1'b1;
            if (adv) begin
                // MEM -> WB
                w_v <= m_v; w_we <= m_we; w_wa <= m_wa; w_halt <= m_halt; w_d <= m_lw ? m_ld : m_res;
                // EX -> MEM
                m_v <= e_v; m_we <= e_wr; m_wa <= e_wa; m_lw <= e_op == 4'h2; m_sw <= e_op == 4'h3;
                m_halt <= e_op == 4'hF; m_res <= e_res; m_sd <= B; m_done <= 1'b0;
                if (e_v && e_op == 4'hB) begin gpo_r <= A[0]; gio_r <= A[1]; end
                // ID -> EX, IF -> ID
                if (lu_stall) begin
                    e_v <= 1'b0;                                       // bubble; IF/ID and PC hold
                end else if (taken) begin
                    e_v <= 1'b0; d_v <= 1'b0; f_have <= 1'b0; pc <= target;   // squash IF/ID + fetched word
                end else begin
                    e_v <= d_v; e_ir <= d_ir; e_pc1 <= d_pc1; e_a <= d_a; e_b <= d_b;
                    if (d_halt || stopping) begin
                        d_v <= 1'b0; f_have <= 1'b0; stopping <= 1'b1;        // nothing younger than HALT runs
                    end else begin
                        d_v <= 1'b1; d_ir <= f_ir; d_pc1 <= pc + 16'd1; pc <= pc + 16'd1; f_have <= 1'b0;
                    end
                end
            end
        end
    end
    assign halted  = halt_r;
    assign gpo     = gpo_r;
    assign gio_oen = gio_r;
endmodule
