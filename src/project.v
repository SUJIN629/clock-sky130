/*
 * 6-digit 24-hour digital clock for Tiny Tapeout SKY130
 * SPDX-License-Identifier: Apache-2.0
 *
 * System blocks (all in this single file for the TT flow):
 *   clk_div       : 50 MHz -> 1 Hz tick (ce_1hz) and ~1 kHz scan tick (ce_scan)
 *   key_debounce  : 2-stage sync + stable-level debounce + rising-edge pulse
 *   cnt60         : BCD mod-60 counter (seconds / minutes), carry at 59
 *   cnt24         : BCD mod-24 counter (hours), carry at 23
 *   seg7_decoder  : BCD -> common-cathode 7-segment code (active high)
 *   scan_mux      : 6-digit dynamic scan, setting blink, HH.MM.SS decimal points
 *   set_fsm       : NORMAL / SET_HOUR / SET_MIN mode FSM and key increment pulses
 *   tt_um_clock_sujin629 : top level, wires the blocks to the TT pins
 *
 * Pin assignment:
 *   ui_in[0] = mode  : cycle NORMAL -> SET_HOUR -> SET_MIN -> NORMAL
 *   ui_in[1] = up    : increment hour/minute while in a setting mode
 *   ui_in[2] = clear : synchronous clear of HH:MM:SS
 *   uo_out[7:0]  = seg[7:0]  : 7-segment segments a..g + dp (active high)
 *   uio_out[5:0] = dig[5:0]  : 6 digit selects (one-hot, active high)
 *   uio_oe[5:0]  = 1         : digit selects are outputs
 *   clk, rst_n, ena provided by the Tiny Tapeout framework
 *
 * Simulation: the large divider/debounce parameters are overridden with
 * defparam in test/tb.v (cocotb) and tb/tb_clock.v (Icarus). Synthesis uses
 * the real 50 MHz values below.
 */

`default_nettype none

/* ------------------------------------------------------------------ */
/* Clock divider: produces one-cycle enable pulses for 1 Hz and scan.  */
/* ------------------------------------------------------------------ */
module clk_div #(
    parameter integer DIV_1HZ  = 50_000_000,
    parameter integer DIV_SCAN = 50_000
)(
    input  wire clk,
    input  wire rst_n,
    output reg  ce_1hz,
    output reg  ce_scan
);
    reg [31:0] cnt1;
    reg [15:0] cnts;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt1    <= 32'd0;
            ce_1hz  <= 1'b0;
        end else if (cnt1 == DIV_1HZ - 1) begin
            cnt1   <= 32'd0;
            ce_1hz <= 1'b1;
        end else begin
            cnt1   <= cnt1 + 32'd1;
            ce_1hz <= 1'b0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnts    <= 16'd0;
            ce_scan <= 1'b0;
        end else if (cnts == DIV_SCAN - 1) begin
            cnts    <= 16'd0;
            ce_scan <= 1'b1;
        end else begin
            cnts    <= cnts + 16'd1;
            ce_scan <= 1'b0;
        end
    end
endmodule

/* ------------------------------------------------------------------ */
/* Key synchronizer + debounce + rising-edge one-cycle pulse.         */
/* ------------------------------------------------------------------ */
module key_debounce #(
    parameter integer DB_CYCLES = 1_000_000
)(
    input  wire clk,
    input  wire rst_n,
    input  wire key_in,
    output reg  key_pulse
);
    reg sync0, sync1;
    reg [31:0] db_cnt;
    reg key_state, key_prev;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync0 <= 1'b0;
            sync1 <= 1'b0;
        end else begin
            sync0 <= key_in;
            sync1 <= sync0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            db_cnt    <= 32'd0;
            key_state <= 1'b0;
            key_prev  <= 1'b0;
            key_pulse <= 1'b0;
        end else begin
            key_prev  <= key_state;
            key_pulse <= 1'b0;

            if (sync1 != key_state) begin
                if (db_cnt == DB_CYCLES - 1) begin
                    key_state <= sync1;
                    db_cnt    <= 32'd0;
                end else begin
                    db_cnt <= db_cnt + 32'd1;
                end
            end else begin
                db_cnt <= 32'd0;
            end

            // rising edge of the debounced level -> one-cycle pulse
            if (key_state && !key_prev)
                key_pulse <= 1'b1;
        end
    end
endmodule

/* ------------------------------------------------------------------ */
/* BCD mod-60 counter (seconds / minutes). carry pulses at 59 while en. */
/* ------------------------------------------------------------------ */
module cnt60 #(
    parameter [3:0] TENS_MAX = 4'd5
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    input  wire       clr,
    input  wire       load,
    input  wire [3:0] load_tens,
    input  wire [3:0] load_units,
    output reg  [3:0] tens,
    output reg  [3:0] units,
    output wire       carry
);
    assign carry = (tens == TENS_MAX) && (units == 4'd9) && en;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tens  <= 4'd0;
            units <= 4'd0;
        end else if (clr) begin
            tens  <= 4'd0;
            units <= 4'd0;
        end else if (load) begin
            tens  <= load_tens;
            units <= load_units;
        end else if (en) begin
            if (units == 4'd9) begin
                units <= 4'd0;
                if (tens == TENS_MAX)
                    tens <= 4'd0;
                else
                    tens <= tens + 4'd1;
            end else begin
                units <= units + 4'd1;
            end
        end
    end
endmodule

/* ------------------------------------------------------------------ */
/* BCD mod-24 counter (hours). carry pulses at 23 while en.            */
/* ------------------------------------------------------------------ */
module cnt24 (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    input  wire       clr,
    input  wire       load,
    input  wire [3:0] load_tens,
    input  wire [3:0] load_units,
    output reg  [3:0] tens,
    output reg  [3:0] units,
    output wire       carry
);
    assign carry = (tens == 4'd2) && (units == 4'd3) && en;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tens  <= 4'd0;
            units <= 4'd0;
        end else if (clr) begin
            tens  <= 4'd0;
            units <= 4'd0;
        end else if (load) begin
            tens  <= load_tens;
            units <= load_units;
        end else if (en) begin
            if ((tens == 4'd2) && (units == 4'd3)) begin
                tens  <= 4'd0;
                units <= 4'd0;
            end else if (units == 4'd9) begin
                units <= 4'd0;
                tens  <= tens + 4'd1;
            end else begin
                units <= units + 4'd1;
            end
        end
    end
endmodule

/* ------------------------------------------------------------------ */
/* BCD -> common-cathode 7-segment code (seg[0]=a ... seg[6]=g).       */
/* ------------------------------------------------------------------ */
module seg7_decoder (
    input  wire [3:0] bcd,
    output reg  [7:0] seg
);
    always @(*) begin
        case (bcd)
            4'd0: seg = 8'b0011_1111; // 0
            4'd1: seg = 8'b0000_0110; // 1
            4'd2: seg = 8'b0101_1011; // 2
            4'd3: seg = 8'b0100_1111; // 3
            4'd4: seg = 8'b0110_0110; // 4
            4'd5: seg = 8'b0110_1101; // 5
            4'd6: seg = 8'b0111_1101; // 6
            4'd7: seg = 8'b0000_0111; // 7
            4'd8: seg = 8'b0111_1111; // 8
            4'd9: seg = 8'b0110_1111; // 9
            default: seg = 8'b0000_0000;
        endcase
    end
endmodule

/* ------------------------------------------------------------------ */
/* 6-digit dynamic scan mux with setting blink and HH.MM.SS dp.        */
/* digit index: 0=s_units,1=s_tens,2=m_units,3=m_tens,4=h_units,5=h_tens */
/* ------------------------------------------------------------------ */
module scan_mux (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        ce_scan,
    input  wire        blink_phase,
    input  wire        set_hour,
    input  wire        set_min,
    input  wire [3:0]  h_tens,
    input  wire [3:0]  h_units,
    input  wire [3:0]  m_tens,
    input  wire [3:0]  m_units,
    input  wire [3:0]  s_tens,
    input  wire [3:0]  s_units,
    output reg  [7:0]  seg,
    output reg  [5:0]  dig
);
    reg [2:0] scan_cnt;
    reg [3:0] digit;
    wire [7:0] seg_raw;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            scan_cnt <= 3'd0;
        else if (ce_scan)
            scan_cnt <= (scan_cnt == 3'd5) ? 3'd0 : scan_cnt + 3'd1;
    end

    always @(*) begin
        case (scan_cnt)
            3'd0: digit = s_units;
            3'd1: digit = s_tens;
            3'd2: digit = m_units;
            3'd3: digit = m_tens;
            3'd4: digit = h_units;
            3'd5: digit = h_tens;
            default: digit = 4'd0;
        endcase
    end

    seg7_decoder u_seg (.bcd(digit), .seg(seg_raw));

    // Blink the hour pair (index 4,5) in SET_HOUR and minute pair (2,3) in SET_MIN.
    wire blink_h = set_hour && blink_phase;
    wire blink_m = set_min  && blink_phase;
    wire blank = ((scan_cnt >= 3'd4) && blink_h) ||
                 ((scan_cnt >= 3'd2) && (scan_cnt <= 3'd3) && blink_m);

    // Decimal points on the units digits give HH.MM.SS separators.
    wire dp_on = (scan_cnt == 3'd0) || (scan_cnt == 3'd2) || (scan_cnt == 3'd4);

    always @(*) begin
        if (blank)
            seg = 8'h00;
        else
            seg = {dp_on, seg_raw[6:0]};
    end

    always @(*) begin
        dig = 6'b000001 << scan_cnt;
    end
endmodule

/* ------------------------------------------------------------------ */
/* Setting FSM: NORMAL -> SET_HOUR -> SET_MIN -> NORMAL.                */
/* In setting modes the time base is paused; up_pulse increments.      */
/* ------------------------------------------------------------------ */
module set_fsm (
    input  wire clk,
    input  wire rst_n,
    input  wire mode_pulse,
    input  wire up_pulse,
    output reg  run_en,
    output reg  adj_hour,
    output reg  adj_min,
    output reg  set_hour,
    output reg  set_min
);
    localparam [1:0] S_NORM = 2'd0;
    localparam [1:0] S_HOUR = 2'd1;
    localparam [1:0] S_MIN  = 2'd2;

    reg [1:0] state, next_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= S_NORM;
        else
            state <= next_state;
    end

    always @(*) begin
        next_state = state;
        if (mode_pulse) begin
            case (state)
                S_NORM:  next_state = S_HOUR;
                S_HOUR:  next_state = S_MIN;
                S_MIN:   next_state = S_NORM;
                default: next_state = S_NORM;
            endcase
        end
    end

    always @(*) begin
        run_en   = (state == S_NORM);
        set_hour = (state == S_HOUR);
        set_min  = (state == S_MIN);
        adj_hour = (state == S_HOUR) && up_pulse;
        adj_min  = (state == S_MIN)  && up_pulse;
    end
endmodule

/* ------------------------------------------------------------------ */
/* Top level: TT pin mapping and block interconnection.                 */
/* ------------------------------------------------------------------ */
module tt_um_clock_sujin629 (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire mode_key  = ui_in[0];
    wire up_key    = ui_in[1];
    wire clear_key = ui_in[2];

    wire mode_pulse, up_pulse, clear_pulse;

    key_debounce #(.DB_CYCLES(1_000_000)) u_key_mode (
        .clk(clk), .rst_n(rst_n), .key_in(mode_key), .key_pulse(mode_pulse)
    );
    key_debounce #(.DB_CYCLES(1_000_000)) u_key_up (
        .clk(clk), .rst_n(rst_n), .key_in(up_key), .key_pulse(up_pulse)
    );
    key_debounce #(.DB_CYCLES(1_000_000)) u_key_clr (
        .clk(clk), .rst_n(rst_n), .key_in(clear_key), .key_pulse(clear_pulse)
    );

    wire ce_1hz, ce_scan;
    clk_div #(.DIV_1HZ(50_000_000), .DIV_SCAN(50_000)) u_clk_div (
        .clk(clk), .rst_n(rst_n), .ce_1hz(ce_1hz), .ce_scan(ce_scan)
    );

    // 0.5 Hz blink phase toggled by the 1 Hz tick.
    reg blink_phase;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            blink_phase <= 1'b0;
        else if (ce_1hz)
            blink_phase <= ~blink_phase;
    end

    wire run_en, adj_hour, adj_min, set_hour, set_min;
    set_fsm u_fsm (
        .clk(clk), .rst_n(rst_n),
        .mode_pulse(mode_pulse), .up_pulse(up_pulse),
        .run_en(run_en), .adj_hour(adj_hour), .adj_min(adj_min),
        .set_hour(set_hour), .set_min(set_min)
    );

    wire [3:0] sec_tens, sec_units, min_tens, min_units, hr_tens, hr_units;
    wire sec_carry, min_carry;

    // Normal time base: seconds tick at 1 Hz; minutes/hours chain on carry.
    // Setting mode: the selected hour/minute counter is incremented by the key.
    wire sec_en  = run_en & ce_1hz;
    wire min_en  = (run_en & sec_carry) | adj_min;
    wire hour_en = (run_en & min_carry) | adj_hour;

    cnt60 #(.TENS_MAX(4'd5)) u_sec (
        .clk(clk), .rst_n(rst_n), .en(sec_en), .clr(clear_pulse), .load(1'b0),
        .load_tens(4'd0), .load_units(4'd0),
        .tens(sec_tens), .units(sec_units), .carry(sec_carry)
    );

    cnt60 #(.TENS_MAX(4'd5)) u_min (
        .clk(clk), .rst_n(rst_n), .en(min_en), .clr(clear_pulse), .load(1'b0),
        .load_tens(4'd0), .load_units(4'd0),
        .tens(min_tens), .units(min_units), .carry(min_carry)
    );

    cnt24 u_hour (
        .clk(clk), .rst_n(rst_n), .en(hour_en), .clr(clear_pulse), .load(1'b0),
        .load_tens(4'd0), .load_units(4'd0),
        .tens(hr_tens), .units(hr_units), .carry()
    );

    wire [7:0] seg;
    wire [5:0] dig;

    scan_mux u_scan (
        .clk(clk), .rst_n(rst_n), .ce_scan(ce_scan), .blink_phase(blink_phase),
        .set_hour(set_hour), .set_min(set_min),
        .h_tens(hr_tens), .h_units(hr_units),
        .m_tens(min_tens), .m_units(min_units),
        .s_tens(sec_tens), .s_units(sec_units),
        .seg(seg), .dig(dig)
    );

    assign uo_out  = seg;
    assign uio_out = {2'b00, dig};
    assign uio_oe   = 8'b0011_1111; // uio[5:0] outputs, uio[7:6] unused

    wire _unused = &{uio_in, ena, 1'b0};

endmodule

`default_nettype wire
