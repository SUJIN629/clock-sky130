`default_nettype none
`timescale 1ns / 1ps

/* Testbench wrapper for the cocotb-driven 6-digit clock design. */
module tb ();

    initial begin
        $dumpfile("tb.fst");
        $dumpvars(0, tb);
        #1;
    end

    reg       clk;
    reg       rst_n;
    reg       ena;
    reg [7:0] ui_in;
    reg [7:0] uio_in;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

`ifdef GL_TEST
    wire VPWR = 1'b1;
    wire VGND = 1'b0;
`endif

    tt_um_clock_sujin629 user_project (
`ifdef GL_TEST
        .VPWR(VPWR),
        .VGND(VGND),
`endif
        .ui_in  (ui_in),
        .uo_out (uo_out),
        .uio_in (uio_in),
        .uio_out(uio_out),
        .uio_oe (uio_oe),
        .ena    (ena),
        .clk    (clk),
        .rst_n  (rst_n)
    );

`ifndef GL_TEST
    // Fast simulation parameters for RTL cocotb. Synthesis keeps the real
    // 50 MHz divider / debounce values (see src/project.v).
    defparam user_project.u_clk_div.DIV_1HZ    = 4;
    defparam user_project.u_clk_div.DIV_SCAN   = 2;
    defparam user_project.u_key_mode.DB_CYCLES = 2;
    defparam user_project.u_key_up.DB_CYCLES   = 2;
    defparam user_project.u_key_clr.DB_CYCLES   = 2;
`endif

endmodule
