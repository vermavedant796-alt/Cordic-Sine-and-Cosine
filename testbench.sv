`timescale 1ns/1ps

// ============================================================================
// Adversarial-Reviewed Exhaustive Self-Checking Testbench for: sincos
// Compatible with Vivado 2026.1 XSim (xelab-safe: no $error/$fatal/%0s)
//
// Set RUN_ALL_92161_CODES = 1 for exhaustive sweep of all 92,161 legal codes
// (-46080 .. +46080) at n_iter = 12 (~15 ms sim time; press F3 / Run All).
// Set RUN_ALL_92161_CODES = 0 for fast directed + random regression (~350 us).
// ============================================================================
module testbench;

    parameter integer RUN_ALL_92161_CODES = 1;

    localparam real    PI             = 3.14159265358979323846;
    localparam real    LIMIT_N12      = 0.002;
    localparam real    PYTHAG_LIMIT   = 0.004;
    localparam integer TIMEOUT_CYCLES = 40;
    localparam integer CLK_HALF_NS    = 5; // 100 MHz clock (10 ns period)

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg                clk      = 1'b0;
    reg                rst_n    = 1'b0;
    reg                start    = 1'b0;
    reg         [3:0]  n_iter   = 4'd0;
    reg  signed [16:0] angle_in = 17'sd0;
    wire signed [15:0] cos_out;
    wire signed [15:0] sin_out;
    wire               done;

    // ------------------------------------------------------------------------
    // Top-Level DUT Instantiation
    // ------------------------------------------------------------------------
    sincos dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .n_iter   (n_iter),
        .angle_in (angle_in),
        .cos_out  (cos_out),
        .sin_out  (sin_out),
        .done     (done)
    );

    // ------------------------------------------------------------------------
    // Clock Generator (100 MHz)
    // ------------------------------------------------------------------------
    always #CLK_HALF_NS clk = ~clk;

    // ------------------------------------------------------------------------
    // Global Accounting & Background Monitor Control
    // ------------------------------------------------------------------------
    integer total_checks   = 0;
    integer pass_count     = 0;
    integer fail_count     = 0;
    integer tc_fail_start  = 0;
    integer mon_fail_count = 0;
    reg     monitor_enable = 1'b0;

    // Per-transaction capture registers
    integer            cycles;
    reg                got_done;
    reg                pulse_ok;
    reg                x_seen;
    reg  signed [15:0] got_cos;
    reg  signed [15:0] got_sin;

    // Sweep worst-case telemetry
    real    worst_err;
    real    worst_deg;
    integer worst_code;
    reg     worst_is_sin;
    integer measured_clocks;

    // ------------------------------------------------------------------------
    // Pass / Fail Accounting Helpers (Integer Error Codes - XSim-Safe)
    // ------------------------------------------------------------------------
    task record_pass;
        begin
            total_checks = total_checks + 1;
            pass_count   = pass_count + 1;
        end
    endtask

    task record_fail;
        input integer       err_code;
        input signed [16:0] ang;
        input        [3:0]  iters;
        begin
            total_checks = total_checks + 1;
            fail_count   = fail_count + 1;
            $display("ERROR [CODE %0d] time=%0t angle_in=%0d n_iter=%0d",
                     err_code, $time, ang, iters);
        end
    endtask

    // ------------------------------------------------------------------------
    // Continuous Background Monitor (Active on EVERY negedge clk After Reset)
    // ------------------------------------------------------------------------
    always @(negedge clk) begin
        if (monitor_enable) begin
            if (done !== 1'b0 && done !== 1'b1) begin
                mon_fail_count = mon_fail_count + 1;
                record_fail(901, angle_in, n_iter);
            end
            if (^cos_out === 1'bx || ^sin_out === 1'bx) begin
                mon_fail_count = mon_fail_count + 1;
                record_fail(902, angle_in, n_iter);
            end
            if (done === 1'b1) begin
                if (cos_out > 16'sd16384 || cos_out < -16'sd16384 ||
                    sin_out > 16'sd16384 || sin_out < -16'sd16384) begin
                    mon_fail_count = mon_fail_count + 1;
                    record_fail(903, angle_in, n_iter);
                end
            end
        end
    end

    // ------------------------------------------------------------------------
    // Independent Math Helper 1: Dynamically Compute ATAN Entry via $atan
    // ------------------------------------------------------------------------
    function signed [16:0] independent_atan_entry;
        input integer idx_i;
        real pow2_neg, deg_scaled;
        integer j;
        begin
            if (idx_i < 0 || idx_i > 11) begin
                independent_atan_entry = 17'sd0;
            end else begin
                pow2_neg = 1.0;
                for (j = 0; j < idx_i; j = j + 1)
                    pow2_neg = pow2_neg * 0.5;
                deg_scaled = ($atan(pow2_neg) * 180.0 / PI) * 256.0;
                independent_atan_entry = $rtoi(deg_scaled + 0.5);
            end
        end
    endfunction

    // ------------------------------------------------------------------------
    // Independent Math Helper 2: Analytical Error Bound for n_eff = 1..12
    // ------------------------------------------------------------------------
    function real analytical_error_bound;
        input integer n_eff;
        real gain_prod, pow2_neg, res_angle_rad, gain_err;
        integer j;
        begin
            if (n_eff >= 12) begin
                analytical_error_bound = LIMIT_N12;
            end else if (n_eff <= 0) begin
                analytical_error_bound = 2.0;
            end else begin
                gain_prod = 9949.0 / 16384.0;
                pow2_neg  = 1.0;
                for (j = 0; j < n_eff; j = j + 1) begin
                    gain_prod = gain_prod * $sqrt(1.0 + pow2_neg * pow2_neg);
                    if (j < n_eff - 1)
                        pow2_neg = pow2_neg * 0.5;
                end
                res_angle_rad = $atan(pow2_neg);
                gain_err = gain_prod - 1.0;
                if (gain_err < 0.0) gain_err = -gain_err;
                analytical_error_bound = gain_err + (gain_prod * res_angle_rad) + 0.003;
            end
        end
    endfunction

    // ------------------------------------------------------------------------
    // Layer 3 Reference: Bit-Exact Algorithmic Model Using Independent $atan
    // ------------------------------------------------------------------------
    function [31:0] ref_bit_exact;
        input signed [16:0] ang_in;
        input        [3:0]  iters;
        reg          [3:0]  n_eff;
        reg   signed [16:0] red_ang;
        reg                 s_sin, s_cos;
        reg   signed [15:0] rx, ry, rx_sh, ry_sh;
        reg   signed [16:0] rz, ratan;
        reg   signed [15:0] rcos, rsin;
        integer             i;
        begin
            n_eff = (iters > 4'd12) ? 4'd12 : iters;

            red_ang = 17'sd0;
            s_sin   = 1'b0;
            s_cos   = 1'b0;
            if (ang_in >= 17'sd0 && ang_in <= 17'sd23040) begin
                red_ang = ang_in;
                s_sin   = 1'b0;
                s_cos   = 1'b0;
            end else if (ang_in > 17'sd23040 && ang_in <= 17'sd46080) begin
                red_ang = 17'sd46080 - ang_in;
                s_sin   = 1'b0;
                s_cos   = 1'b1;
            end else if (ang_in >= -17'sd46080 && ang_in <= -17'sd23040) begin
                red_ang = ang_in + 17'sd46080;
                s_sin   = 1'b1;
                s_cos   = 1'b1;
            end else if (ang_in > -17'sd23040 && ang_in < 17'sd0) begin
                red_ang = -ang_in;
                s_sin   = 1'b1;
                s_cos   = 1'b0;
            end

            rx = 16'sd9949;
            ry = 16'sd0;
            rz = red_ang;
            for (i = 0; i < n_eff; i = i + 1) begin
                ratan = independent_atan_entry(i);
                rx_sh = rx >>> i;
                ry_sh = ry >>> i;
                if (rz >= 17'sd0) begin
                    rx = rx - ry_sh;
                    ry = ry + rx_sh;
                    rz = rz - ratan;
                end else begin
                    rx = rx + ry_sh;
                    ry = ry - rx_sh;
                    rz = rz + ratan;
                end
            end

            rsin = s_sin ? -ry : ry;
            rcos = s_cos ? -rx : rx;
            ref_bit_exact = {rcos, rsin};
        end
    endfunction

    // ------------------------------------------------------------------------
    // Drive One Single Conversion Synchronized Strictly to negedge clk
    // ------------------------------------------------------------------------
    task run_single_conversion;
        input signed [16:0] ang;
        input        [3:0]  iters;
        begin
            @(negedge clk);
            angle_in = ang;
            n_iter   = iters;
            start    = 1'b1;

            cycles   = 0;
            got_done = 1'b0;
            x_seen   = 1'b0;

            while (!got_done && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
                start  = 1'b0;
                if (done !== 1'b0 && done !== 1'b1)
                    x_seen = 1'b1;
                if (done === 1'b1) begin
                    got_done = 1'b1;
                    got_cos  = cos_out;
                    got_sin  = sin_out;
                end
            end

            @(negedge clk);
            if (done !== 1'b0 && done !== 1'b1)
                x_seen = 1'b1;
            pulse_ok = (done === 1'b0);
        end
    endtask

    // ------------------------------------------------------------------------
    // Full Multi-Layer Checker for Captured Transaction Result
    // ------------------------------------------------------------------------
    task check_captured_result;
        input signed [16:0] ang;
        input        [3:0]  iters;
        input integer       check_pulse;
        input integer       update_telemetry;
        reg          [3:0]  n_eff;
        reg          [31:0] ref_pair;
        reg   signed [15:0] exp_cos, exp_sin;
        integer             exp_cycles;
        integer             local_err;
        real                deg_real, rad_real, ref_c, ref_s;
        real                dut_c, dut_s, err_c, err_s, bound_val, mag_sq_err;
        begin
            local_err  = 0;
            n_eff      = (iters > 4'd12) ? 4'd12 : iters;
            exp_cycles = n_eff + 1;
            ref_pair   = ref_bit_exact(ang, iters);
            exp_cos    = ref_pair[31:16];
            exp_sin    = ref_pair[15:0];

            if (!got_done) begin
                local_err = 1;
                record_fail(101, ang, iters); // TIMEOUT
            end else begin
                if (x_seen) begin
                    local_err = 1;
                    record_fail(102, ang, iters); // DONE_XZ
                end

                if (cycles !== exp_cycles) begin
                    local_err = 1;
                    $display("  Detail: latency got=%0d exp=%0d", cycles, exp_cycles);
                    record_fail(103, ang, iters); // LATENCY
                end

                if (check_pulse && !pulse_ok) begin
                    local_err = 1;
                    record_fail(104, ang, iters); // DONE_PULSE_WIDTH
                end

                if (got_cos !== exp_cos || got_sin !== exp_sin) begin
                    local_err = 1;
                    $display("  Detail: got=(%0d, %0d) exp=(%0d, %0d)",
                             got_cos, got_sin, exp_cos, exp_sin);
                    record_fail(105, ang, iters); // BIT_EXACT
                end

                if (ang >= -17'sd46080 && ang <= 17'sd46080) begin
                    deg_real = $itor(ang) / 256.0;
                    rad_real = deg_real * PI / 180.0;
                    ref_c    = $cos(rad_real);
                    ref_s    = $sin(rad_real);
                    dut_c    = $itor(got_cos) / 16384.0;
                    dut_s    = $itor(got_sin) / 16384.0;

                    err_c = dut_c - ref_c;
                    err_s = dut_s - ref_s;
                    if (err_c < 0.0) err_c = -err_c;
                    if (err_s < 0.0) err_s = -err_s;

                    if (update_telemetry) begin
                        if (err_c > worst_err) begin
                            worst_err    = err_c;
                            worst_deg    = deg_real;
                            worst_code   = ang;
                            worst_is_sin = 1'b0;
                        end
                        if (err_s > worst_err) begin
                            worst_err    = err_s;
                            worst_deg    = deg_real;
                            worst_code   = ang;
                            worst_is_sin = 1'b1;
                        end
                        measured_clocks = cycles;
                    end

                    if (n_eff == 0) begin
                        if (got_sin !== 16'sd0 ||
                            (got_cos !== 16'sd9949 && got_cos !== -16'sd9949)) begin
                            local_err = 1;
                            record_fail(106, ang, iters); // N0_VECTOR_CHECK
                        end else if (ref_c > 0.001 && got_cos < 0) begin
                            local_err = 1;
                            record_fail(107, ang, iters); // N0_COS_SIGN_POS
                        end else if (ref_c < -0.001 && got_cos > 0) begin
                            local_err = 1;
                            record_fail(108, ang, iters); // N0_COS_SIGN_NEG
                        end
                    end else begin
                        bound_val = analytical_error_bound(n_eff);
                        if (err_c > bound_val || err_s > bound_val) begin
                            local_err = 1;
                            $display("  Detail: deg=%0.4f err_c=%f err_s=%f bound=%f",
                                     deg_real, err_c, err_s, bound_val);
                            record_fail(109, ang, iters); // MATH_ACCURACY
                        end
                    end

                    if (n_eff == 12) begin
                        mag_sq_err = (dut_c * dut_c + dut_s * dut_s) - 1.0;
                        if (mag_sq_err < 0.0) mag_sq_err = -mag_sq_err;
                        if (mag_sq_err > PYTHAG_LIMIT) begin
                            local_err = 1;
                            $display("  Detail: cos^2+sin^2=%f err=%f",
                                     dut_c * dut_c + dut_s * dut_s, mag_sq_err);
                            record_fail(110, ang, iters); // PYTHAGOREAN_ID
                        end
                    end
                end
            end

            if (local_err == 0)
                record_pass();
        end
    endtask

    // ------------------------------------------------------------------------
    // Combined Run + Multi-Layer Verify Task
    // ------------------------------------------------------------------------
    task verify_point;
        input signed [16:0] ang;
        input        [3:0]  iters;
        input integer       update_telemetry;
        begin
            run_single_conversion(ang, iters);
            check_captured_result(ang, iters, 1, update_telemetry);
        end
    endtask

    // ------------------------------------------------------------------------
    // Independent Hand-Derived Golden Spot-Check
    // ------------------------------------------------------------------------
    task verify_hand_golden;
        input signed [16:0] ang;
        input        [3:0]  iters;
        input signed [15:0] hand_cos;
        input signed [15:0] hand_sin;
        input integer       hand_clks;
        begin
            run_single_conversion(ang, iters);
            if (!got_done || x_seen || !pulse_ok || cycles !== hand_clks ||
                got_cos !== hand_cos || got_sin !== hand_sin) begin
                $display("  Hand-Golden Detail: ang=%0d n=%0d got=(%0d,%0d) clks=%0d pulse=%b | exp=(%0d,%0d) clks=%0d",
                         ang, iters, got_cos, got_sin, cycles, pulse_ok, hand_cos, hand_sin, hand_clks);
                record_fail(210, ang, iters);
            end else begin
                record_pass();
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Reset Worst-Error Telemetry
    // ------------------------------------------------------------------------
    task reset_telemetry;
        begin
            worst_err       = 0.0;
            worst_deg       = 0.0;
            worst_code      = 0;
            worst_is_sin    = 1'b0;
            measured_clocks = 0;
        end
    endtask

    // ------------------------------------------------------------------------
    // Check Zero Spurious done Pulses & Constant Outputs Over N Idle Clocks
    // ------------------------------------------------------------------------
    task check_long_idle;
        input integer       idle_clks;
        input signed [15:0] exp_c;
        input signed [15:0] exp_s;
        integer idx_idle;
        integer err_seen;
        begin
            err_seen = 0;
            for (idx_idle = 0; idx_idle < idle_clks; idx_idle = idx_idle + 1) begin
                @(negedge clk);
                if (done !== 1'b0 || cos_out !== exp_c || sin_out !== exp_s) begin
                    err_seen = 1;
                    record_fail(301, angle_in, n_iter);
                end
            end
            if (!err_seen)
                record_pass();
        end
    endtask

    // ------------------------------------------------------------------------
    // Main Verification Suite (TC01 .. TC25)
    // ------------------------------------------------------------------------
    integer           d, k, code, scaled_ang, seed, rand_raw, rand_gap, rand_selector;
    integer           abort_wait, spurious_err, r_idx, r_exp_clks;
    reg        [3:0]  rand_n, r_cur_n, r_nxt_n, r_neff;
    reg signed [16:0] sym_ang, r_cur_ang, r_nxt_ang;
    reg signed [15:0] c_q1, s_q1, c_q4, s_q4, c_q2, s_q2, c_q3, s_q3;
    reg signed [15:0] held_c, held_s, rep_c, rep_s;
    reg signed [16:0] b2b_ang  [0:6];
    reg        [3:0]  b2b_nit  [0:6];
    reg signed [16:0] cont_ang [0:2];
    reg signed [16:0] quad_ang [0:3];
    reg signed [15:0] n0_exp_c [0:3];
    reg signed [15:0] n1_exp_c [0:3];
    reg signed [15:0] n1_exp_s [0:3];
    reg               t_err;

    initial begin
        $display("======================================================================");
        $display("  ADVERSARIAL-REVIEWED VERIFICATION SUITE: sincos (FULL CIRCLE)       ");
        $display("======================================================================");

        quad_ang[0] =  17'sd7680;  // +30 deg  (Q1: s_cos=0, s_sin=0)
        quad_ang[1] =  17'sd30720; // +120 deg (Q2: s_cos=1, s_sin=0)
        quad_ang[2] = -17'sd30720; // -120 deg (Q3: s_cos=1, s_sin=1)
        quad_ang[3] = -17'sd7680;  // -30 deg  (Q4: s_cos=0, s_sin=1)

        // ====================================================================
        // TC01: Power-On Reset State & Reset Priority Over start
        // ====================================================================
        tc_fail_start = fail_count;
        rst_n    = 1'b0;
        start    = 1'b1;
        angle_in = 17'sd11520;
        n_iter   = 4'd12;
        @(negedge clk);
        monitor_enable = 1'b1;
        repeat (2) @(negedge clk);
        if (done !== 1'b0 || cos_out !== 16'sd0 || sin_out !== 16'sd0)
            record_fail(11, angle_in, n_iter);
        else
            record_pass();
        start = 1'b0;
        @(negedge clk);
        if (done !== 1'b0 || cos_out !== 16'sd0 || sin_out !== 16'sd0)
            record_fail(12, angle_in, n_iter);
        else
            record_pass();
        $display("[%s] TC01: Power-on reset state & reset priority over start",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC02: Simultaneous Reset Deassertion & First-Cycle Launch
        // ====================================================================
        tc_fail_start = fail_count;
        @(negedge clk);
        rst_n    = 1'b1;
        start    = 1'b1;
        angle_in = 17'sd7680;
        n_iter   = 4'd12;
        cycles   = 0;
        got_done = 1'b0;
        x_seen   = 1'b0;
        while (!got_done && cycles < TIMEOUT_CYCLES) begin
            @(negedge clk);
            cycles = cycles + 1;
            start  = 1'b0;
            if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
            if (done === 1'b1) begin
                got_done = 1'b1;
                got_cos  = cos_out;
                got_sin  = sin_out;
            end
        end
        @(negedge clk);
        if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
        pulse_ok = (done === 1'b0);
        check_captured_result(17'sd7680, 4'd12, 1, 0);
        $display("[%s] TC02: Simultaneous reset deassertion & first-cycle launch",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC03: Basic Functionality - 17 Cardinal & Quadrant Angles
        // ====================================================================
        tc_fail_start = fail_count;
        verify_point( 17'sd0,     4'd12, 0);
        verify_point( 17'sd7680,  4'd12, 0);
        verify_point( 17'sd11520, 4'd12, 0);
        verify_point( 17'sd15360, 4'd12, 0);
        verify_point( 17'sd23040, 4'd12, 0);
        verify_point( 17'sd30720, 4'd12, 0);
        verify_point( 17'sd34560, 4'd12, 0);
        verify_point( 17'sd38400, 4'd12, 0);
        verify_point( 17'sd46080, 4'd12, 0);
        verify_point(-17'sd7680,  4'd12, 0);
        verify_point(-17'sd11520, 4'd12, 0);
        verify_point(-17'sd15360, 4'd12, 0);
        verify_point(-17'sd23040, 4'd12, 0);
        verify_point(-17'sd30720, 4'd12, 0);
        verify_point(-17'sd34560, 4'd12, 0);
        verify_point(-17'sd38400, 4'd12, 0);
        verify_point(-17'sd46080, 4'd12, 0);
        $display("[%s] TC03: Basic functionality (17 cardinal & quadrant angles)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC04: Zero, All-Zero, All-One, and Alternating Bit Patterns
        // ====================================================================
        tc_fail_start = fail_count;
        verify_point(17'sh00000, 4'b0000, 0);
        verify_point(17'sh00000, 4'b1100, 0);
        verify_point(17'sh1FFFF, 4'b1111, 0);
        verify_point(17'sh0AAAA, 4'b0101, 0);
        verify_point(17'sh15555, 4'b1010, 0);
        $display("[%s] TC04: Zero, all-zero, all-one, and alternating bit patterns",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC05: Full-Circle Whole-Degree Sweeps (-180..+180) at n=12 and n=8
        // ====================================================================
        tc_fail_start = fail_count;
        reset_telemetry();
        for (d = -180; d <= 180; d = d + 1) begin
            scaled_ang = d * 256;
            verify_point($signed(scaled_ang[16:0]), 4'd12, 1);
        end
        $display("  [SWEEP n=12] 361 whole degs: worst_err=%f at %0.4f deg (code %0d, %s), clocks=%0d",
                 worst_err, worst_deg, worst_code, worst_is_sin ? "sin" : "cos", measured_clocks);

        reset_telemetry();
        for (d = -180; d <= 180; d = d + 1) begin
            scaled_ang = d * 256;
            verify_point($signed(scaled_ang[16:0]), 4'd8, 1);
        end
        $display("  [SWEEP n=8 ] 361 whole degs: worst_err=%f at %0.4f deg (code %0d, %s), clocks=%0d",
                 worst_err, worst_deg, worst_code, worst_is_sin ? "sin" : "cos", measured_clocks);
        $display("[%s] TC05: Full-circle whole-degree sweeps (n_iter = 12 and 8)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC06: Boundary Stress - +/-0.5 deg, +/-1 LSB, and Exact at All 5 Edges
        // ====================================================================
        tc_fail_start = fail_count;
        reset_telemetry();
        verify_point(-17'sd46080, 4'd12, 1);
        verify_point(-17'sd46079, 4'd12, 1);
        verify_point(-17'sd45952, 4'd12, 1);
        verify_point(-17'sd23168, 4'd12, 1);
        verify_point(-17'sd23041, 4'd12, 1);
        verify_point(-17'sd23040, 4'd12, 1);
        verify_point(-17'sd23039, 4'd12, 1);
        verify_point(-17'sd22912, 4'd12, 1);
        verify_point(-17'sd128,   4'd12, 1);
        verify_point(-17'sd1,     4'd12, 1);
        verify_point( 17'sd0,     4'd12, 1);
        verify_point( 17'sd1,     4'd12, 1);
        verify_point( 17'sd128,   4'd12, 1);
        verify_point( 17'sd22912, 4'd12, 1);
        verify_point( 17'sd23039, 4'd12, 1);
        verify_point( 17'sd23040, 4'd12, 1);
        verify_point( 17'sd23041, 4'd12, 1);
        verify_point( 17'sd23168, 4'd12, 1);
        verify_point( 17'sd45952, 4'd12, 1);
        verify_point( 17'sd46079, 4'd12, 1);
        verify_point( 17'sd46080, 4'd12, 1);
        $display("  [BOUNDARIES n=12] 21 points: worst_err=%f at %0.4f deg (code %0d, %s)",
                 worst_err, worst_deg, worst_code, worst_is_sin ? "sin" : "cos");

        verify_point(-17'sd46080, 4'd8, 0);
        verify_point(-17'sd23041, 4'd8, 0);
        verify_point(-17'sd23040, 4'd8, 0);
        verify_point(-17'sd23039, 4'd8, 0);
        verify_point(-17'sd1,     4'd8, 0);
        verify_point( 17'sd0,     4'd8, 0);
        verify_point( 17'sd1,     4'd8, 0);
        verify_point( 17'sd23039, 4'd8, 0);
        verify_point( 17'sd23040, 4'd8, 0);
        verify_point( 17'sd23041, 4'd8, 0);
        verify_point( 17'sd46080, 4'd8, 0);
        $display("[%s] TC06: Quadrant boundary & sub-degree (+/-1 LSB, +/-0.5 deg) tests",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC07: 4-Quadrant Symmetry WITH Full Transaction & Non-Trivial Checks
        // ====================================================================
        tc_fail_start = fail_count;
        for (k = 1; k <= 15; k = k + 1) begin
            scaled_ang = k * 1453;
            sym_ang    = $signed(scaled_ang[16:0]);

            verify_point(sym_ang, 4'd12, 0);
            c_q1 = got_cos; s_q1 = got_sin;

            verify_point(-sym_ang, 4'd12, 0);
            c_q4 = got_cos; s_q4 = got_sin;

            verify_point(17'sd46080 - sym_ang, 4'd12, 0);
            c_q2 = got_cos; s_q2 = got_sin;

            verify_point(sym_ang - 17'sd46080, 4'd12, 0);
            c_q3 = got_cos; s_q3 = got_sin;

            if (c_q1 <= 16'sd0 || s_q1 <= 16'sd0 ||
                c_q4 !== c_q1  || s_q4 !== -s_q1 ||
                c_q2 !== -c_q1 || s_q2 !== s_q1  ||
                c_q3 !== -c_q1 || s_q3 !== -s_q1) begin
                $display("  Symmetry mismatch at code=%0d: Q1=(%0d,%0d) Q2=(%0d,%0d) Q3=(%0d,%0d) Q4=(%0d,%0d)",
                         sym_ang, c_q1, s_q1, c_q2, s_q2, c_q3, s_q3, c_q4, s_q4);
                record_fail(71, sym_ang, 4'd12);
            end else begin
                record_pass();
            end
        end
        $display("[%s] TC07: 4-quadrant symmetry + full transaction checks (15 angle quartets)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC08: Complete n_iter Sweep (0..15) Across 9 Key Angles
        // ====================================================================
        tc_fail_start = fail_count;
        for (k = 0; k <= 15; k = k + 1) begin
            verify_point(-17'sd46080, k[3:0], 0);
            verify_point(-17'sd34560, k[3:0], 0);
            verify_point(-17'sd23040, k[3:0], 0);
            verify_point(-17'sd7680,  k[3:0], 0);
            verify_point( 17'sd0,     k[3:0], 0);
            verify_point( 17'sd7680,  k[3:0], 0);
            verify_point( 17'sd23040, k[3:0], 0);
            verify_point( 17'sd34560, k[3:0], 0);
            verify_point( 17'sd46080, k[3:0], 0);
        end
        $display("[%s] TC08: All n_iter = 0..15 across 9 angles (144 runs, ROM[0..11] & clamp)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC09: Out-of-Range 17-bit Signed Inputs (n_iter = 12, 0, and 1)
        // ====================================================================
        tc_fail_start = fail_count;
        verify_point( 17'sd46081, 4'd12, 0);
        verify_point( 17'sd50000, 4'd12, 0);
        verify_point( 17'sh0FFFF, 4'd12, 0);
        verify_point(-17'sd46081, 4'd12, 0);
        verify_point(-17'sd50000, 4'd12, 0);
        verify_point( 17'sh10000, 4'd12, 0);
        verify_point( 17'sh0FFFF, 4'd0,  0);
        verify_point( 17'sh10000, 4'd0,  0);
        verify_point( 17'sd46081, 4'd1,  0);
        verify_point(-17'sd46081, 4'd1,  0);
        verify_point( 17'sh0FFFF, 4'd1,  0);
        verify_point( 17'sh10000, 4'd1,  0);
        $display("[%s] TC09: Out-of-range 17-bit inputs at n=12, n=0, and n=1 (both signs exposed)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC10: Data Retention & Latched-Sign Hold Stability During IDLE
        // ====================================================================
        tc_fail_start = fail_count;
        for (k = 0; k < 4; k = k + 1) begin
            verify_point(quad_ang[k], 4'd12, 0);
            held_c = cos_out;
            held_s = sin_out;
            for (d = 0; d < 10; d = d + 1) begin
                @(negedge clk);
                angle_in = quad_ang[(k + d + 1) % 4];
                n_iter   = d[3:0];
                if (cos_out !== held_c || sin_out !== held_s || done !== 1'b0)
                    record_fail(1001, quad_ang[k], 4'd12);
                else
                    record_pass();
            end
        end
        $display("[%s] TC10: Data retention & latched-sign stability during IDLE (all 4 quadrants)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC11: Mid-Run Perturbation WITH Active x_seen Checking
        // ====================================================================
        tc_fail_start = fail_count;
        @(negedge clk);
        angle_in = -17'sd38400;
        n_iter   = 4'd12;
        start    = 1'b1;

        cycles   = 0;
        got_done = 1'b0;
        x_seen   = 1'b0;
        while (!got_done && cycles < TIMEOUT_CYCLES) begin
            @(negedge clk);
            cycles = cycles + 1;
            if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
            if (done === 1'b1) begin
                got_done = 1'b1;
                got_cos  = cos_out;
                got_sin  = sin_out;
                start    = 1'b0;
            end else if (cycles == 1 || cycles == 3 || cycles == 6 || cycles == 11 || cycles == 12) begin
                angle_in = 17'sd15360;
                n_iter   = 4'd4;
                start    = 1'b1;
            end else begin
                start    = 1'b0;
            end
        end
        @(negedge clk);
        if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
        pulse_ok = (done === 1'b0);
        check_captured_result(-17'sd38400, 4'd12, 1, 0);
        $display("[%s] TC11: Mid-run start/quadrant/n_iter perturbations ignored (incl. cycle 12)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC12: Zero-Gap Back-to-Back Mixed-n_iter Chain
        // ====================================================================
        tc_fail_start = fail_count;
        b2b_ang[0] =  17'sd7680;  b2b_nit[0] = 4'd12;
        b2b_ang[1] =  17'sd30720; b2b_nit[1] = 4'd0;
        b2b_ang[2] = -17'sd34560; b2b_nit[2] = 4'd1;
        b2b_ang[3] = -17'sd11520; b2b_nit[3] = 4'd8;
        b2b_ang[4] =  17'sd46080; b2b_nit[4] = 4'd15;
        b2b_ang[5] = -17'sd46080; b2b_nit[5] = 4'd0;
        b2b_ang[6] =  17'sd15360; b2b_nit[6] = 4'd12;

        @(negedge clk);
        angle_in = b2b_ang[0];
        n_iter   = b2b_nit[0];
        start    = 1'b1;

        for (k = 0; k < 7; k = k + 1) begin
            cycles   = 0;
            got_done = 1'b0;
            x_seen   = 1'b0;
            while (!got_done && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
                start  = 1'b0;
                if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
                if (done === 1'b1) begin
                    got_done = 1'b1;
                    got_cos  = cos_out;
                    got_sin  = sin_out;
                end
            end
            if (k < 6) begin
                angle_in = b2b_ang[k + 1];
                n_iter   = b2b_nit[k + 1];
                start    = 1'b1;
            end
            check_captured_result(b2b_ang[k], b2b_nit[k], 0, 0);
        end
        @(negedge clk);
        if (done !== 1'b0)
            record_fail(1201, b2b_ang[6], b2b_nit[6]);
        else
            record_pass();
        $display("[%s] TC12: Zero-gap back-to-back mixed-n_iter (12->0->1->8->15->0->12) chain",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC13: Continuous start Held High Across 3 Conversions
        // ====================================================================
        tc_fail_start = fail_count;
        cont_ang[0] =  17'sd11520;
        cont_ang[1] =  17'sd34560;
        cont_ang[2] = -17'sd15360;

        @(negedge clk);
        angle_in = cont_ang[0];
        n_iter   = 4'd12;
        start    = 1'b1;

        for (k = 0; k < 3; k = k + 1) begin
            cycles   = 0;
            got_done = 1'b0;
            x_seen   = 1'b0;
            while (!got_done && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
                if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
                if (cycles == 1) begin
                    if (k < 2)
                        angle_in = cont_ang[k + 1];
                    else
                        start = 1'b0;
                end
                if (done === 1'b1) begin
                    got_done = 1'b1;
                    got_cos  = cos_out;
                    got_sin  = sin_out;
                end
            end
            check_captured_result(cont_ang[k], 4'd12, 0, 0);
        end
        @(negedge clk);
        if (done !== 1'b0)
            record_fail(1301, cont_ang[2], 4'd12);
        else
            record_pass();
        $display("[%s] TC13: Continuous start=1 held high across 3 consecutive conversions",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC14: Repeated Identical Operations (Idle-Gapped & Zero-Gap)
        // ====================================================================
        tc_fail_start = fail_count;
        verify_point(-17'sd34560, 4'd12, 0);
        rep_c = got_cos;
        rep_s = got_sin;
        for (k = 0; k < 4; k = k + 1) begin
            repeat (3) @(negedge clk);
            verify_point(-17'sd34560, 4'd12, 0);
            if (got_cos !== rep_c || got_sin !== rep_s)
                record_fail(1401, -17'sd34560, 4'd12);
            else
                record_pass();
        end
        @(negedge clk);
        angle_in = -17'sd34560; n_iter = 4'd12; start = 1'b1;
        for (k = 0; k < 5; k = k + 1) begin
            cycles = 0; got_done = 1'b0; x_seen = 1'b0;
            while (!got_done && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
                start  = 1'b0;
                if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
                if (done === 1'b1) begin
                    got_done = 1'b1;
                    got_cos  = cos_out;
                    got_sin  = sin_out;
                end
            end
            if (k < 4) start = 1'b1;
            check_captured_result(-17'sd34560, 4'd12, 0, 0);
            if (got_cos !== rep_c || got_sin !== rep_s)
                record_fail(1402, -17'sd34560, 4'd12);
            else
                record_pass();
        end
        @(negedge clk);
        if (done !== 1'b0)
            record_fail(1403, -17'sd34560, 4'd12);
        else
            record_pass();
        $display("[%s] TC14: Repeated identical operations (5 idle-gapped + 5 zero-gap)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC15: Mid-Run 1-Cycle Reset Aborts + done==1 Reset + n=0 Suppression
        // ====================================================================
        tc_fail_start = fail_count;
        for (d = 0; d < 3; d = d + 1) begin
            case (d)
                0: abort_wait = 1;
                1: abort_wait = 5;
                2: abort_wait = 12;
                default: abort_wait = 5;
            endcase

            @(negedge clk);
            angle_in = -17'sd30720;
            n_iter   = 4'd12;
            start    = 1'b1;
            @(negedge clk);
            start    = 1'b0;
            if (abort_wait > 1)
                repeat (abort_wait - 1) @(negedge clk);

            rst_n = 1'b0;
            start = 1'b1;
            @(negedge clk);
            if (done !== 1'b0 || cos_out !== 16'sd0 || sin_out !== 16'sd0)
                record_fail(1501, -17'sd30720, 4'd12);
            else
                record_pass();

            rst_n = 1'b1;
            start = 1'b0;

            spurious_err = 0;
            for (k = 0; k < 20; k = k + 1) begin
                @(negedge clk);
                if (done !== 1'b0 || cos_out !== 16'sd0 || sin_out !== 16'sd0) begin
                    spurious_err = 1;
                    record_fail(1502, -17'sd30720, 4'd12);
                end
            end
            if (!spurious_err)
                record_pass();

            verify_point(quad_ang[d], 4'd12, 0);
        end

        @(negedge clk);
        angle_in = -17'sd30720; n_iter = 4'd12; start = 1'b1;
        cycles = 0; got_done = 1'b0;
        while (!got_done && cycles < TIMEOUT_CYCLES) begin
            @(negedge clk);
            cycles = cycles + 1;
            start  = 1'b0;
            if (done === 1'b1) got_done = 1'b1;
        end
        if (!got_done) begin
            record_fail(1503, -17'sd30720, 4'd12);
        end else begin
            rst_n  = 1'b0;
            start  = 1'b1;
            n_iter = 4'd0;
            @(negedge clk);
            if (done !== 1'b0 || cos_out !== 16'sd0 || sin_out !== 16'sd0)
                record_fail(1504, -17'sd30720, 4'd0);
            else
                record_pass();
            rst_n = 1'b1;
            start = 1'b0;
            check_long_idle(10, 16'sd0, 16'sd0);
        end
        verify_point(quad_ang[3], 4'd12, 0);
        $display("[%s] TC15: 1-clock mid-run reset aborts, done==1 reset, & n=0 suppression",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC16: Recovery Immediately After Invalid / Out-of-Range Sequences
        // ====================================================================
        tc_fail_start = fail_count;
        verify_point(17'sh10000, 4'd15, 0);
        verify_point(17'sh0FFFF, 4'd0,  0);
        verify_point(17'sd7680,  4'd12, 0);
        verify_point(17'sd34560, 4'd12, 0);
        verify_point(-17'sd34560,4'd12, 0);
        verify_point(-17'sd7680, 4'd12, 0);
        $display("[%s] TC16: Clean recovery after out-of-range & clamped sequences",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC19: X-Input Immunity During Reset & Sync-Only Reset Glitch Test
        // ====================================================================
        tc_fail_start = fail_count;
        verify_point(-17'sd34560, 4'd12, 0);
        @(negedge clk);
        rst_n    = 1'b0;
        start    = 1'bx;
        n_iter   = 4'bxxxx;
        angle_in = 17'bxxxxxxxxxxxxxxxxx;
        @(negedge clk);
        if (done !== 1'b0 || cos_out !== 16'sd0 || sin_out !== 16'sd0)
            record_fail(1901, 17'sd0, 4'd0);
        else
            record_pass();
        start    = 1'b0;
        n_iter   = 4'd0;
        angle_in = 17'sd0;
        rst_n    = 1'b1;
        check_long_idle(5, 16'sd0, 16'sd0);

        @(negedge clk);
        angle_in = -17'sd30720; n_iter = 4'd12; start = 1'b1;
        cycles = 0; got_done = 1'b0; x_seen = 1'b0;
        while (!got_done && cycles < TIMEOUT_CYCLES) begin
            @(negedge clk);
            cycles = cycles + 1;
            start  = 1'b0;
            if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
            if (done === 1'b1) begin
                got_done = 1'b1;
                got_cos  = cos_out;
                got_sin  = sin_out;
            end else if (cycles == 4) begin
                #1 rst_n = 1'b0;
                #2 rst_n = 1'b1;
            end
        end
        @(negedge clk);
        pulse_ok = (done === 1'b0);
        check_captured_result(-17'sd30720, 4'd12, 1, 0);

        held_c = cos_out;
        held_s = sin_out;
        #1 rst_n = 1'b0;
        #2 rst_n = 1'b1;
        @(negedge clk);
        if (cos_out !== held_c || sin_out !== held_s || done !== 1'b0)
            record_fail(1902, -17'sd30720, 4'd12);
        else
            record_pass();
        $display("[%s] TC19: X-input reset immunity & synchronous-only reset glitch rejection",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC20: No Combinational done Feedthrough & Between-Edge start Glitch
        // ====================================================================
        tc_fail_start = fail_count;
        @(negedge clk);
        angle_in = 17'sd7680; n_iter = 4'd0; start = 1'b1;
        #2;
        if (done !== 1'b0)
            record_fail(2001, 17'sd7680, 4'd0);
        else
            record_pass();
        @(negedge clk);
        start = 1'b0;
        if (done !== 1'b1 || cos_out !== 16'sd9949 || sin_out !== 16'sd0)
            record_fail(2002, 17'sd7680, 4'd0);
        else
            record_pass();
        @(negedge clk);
        if (done !== 1'b0)
            record_fail(2003, 17'sd7680, 4'd0);
        else
            record_pass();

        verify_point(-17'sd30720, 4'd12, 0);
        held_c = cos_out;
        held_s = sin_out;
        @(negedge clk);
        angle_in = 17'sd7680; n_iter = 4'd12;
        #1 start = 1'b1;
        #2 start = 1'b0;
        check_long_idle(20, held_c, held_s);
        $display("[%s] TC20: No combinational done feedthrough & between-edge start glitch rejected",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC21: Independent Hand-Derived Golden Vectors & n=1 Sign Checks
        // ====================================================================
        tc_fail_start = fail_count;
        verify_hand_golden( 17'sd7680,  4'd12,  16'sd14189,  16'sd8193,  13);
        verify_hand_golden( 17'sd0,     4'd12,  16'sd16383,  16'sd0,     13);
        verify_hand_golden( 17'sd23040, 4'd12,  16'sd0,      16'sd16383, 13);
        verify_hand_golden(-17'sd23040, 4'd12,  16'sd0,     -16'sd16383, 13);
        verify_hand_golden( 17'sd46080, 4'd12, -16'sd16383,  16'sd0,     13);
        verify_hand_golden(-17'sd46080, 4'd12, -16'sd16383,  16'sd0,     13);
        verify_hand_golden( 17'sd11520, 4'd12,  16'sd11585,  16'sd11586, 13);
        verify_hand_golden(-17'sd11520, 4'd12,  16'sd11585, -16'sd11586, 13);
        verify_hand_golden( 17'sd34560, 4'd12, -16'sd11585,  16'sd11586, 13);
        verify_hand_golden(-17'sd34560, 4'd12, -16'sd11585, -16'sd11586, 13);

        verify_hand_golden( 17'sd0,     4'd1,   16'sd9949,   16'sd9949,   2);
        verify_hand_golden( 17'sd23040, 4'd1,   16'sd9949,   16'sd9949,   2);
        verify_hand_golden( 17'sd23041, 4'd1,  -16'sd9949,   16'sd9949,   2);
        verify_hand_golden( 17'sd46080, 4'd1,  -16'sd9949,   16'sd9949,   2);
        verify_hand_golden(-17'sd46080, 4'd1,  -16'sd9949,  -16'sd9949,   2);
        verify_hand_golden(-17'sd23040, 4'd1,  -16'sd9949,  -16'sd9949,   2);
        verify_hand_golden(-17'sd23039, 4'd1,   16'sd9949,  -16'sd9949,   2);
        verify_hand_golden(-17'sd1,     4'd1,   16'sd9949,  -16'sd9949,   2);
        verify_hand_golden( 17'sd46081, 4'd1,   16'sd9949,   16'sd9949,   2);
        verify_hand_golden(-17'sd46081, 4'd1,   16'sd9949,   16'sd9949,   2);
        verify_hand_golden( 17'sh0FFFF, 4'd1,   16'sd9949,   16'sd9949,   2);
        verify_hand_golden( 17'sh10000, 4'd1,   16'sd9949,   16'sd9949,   2);
        $display("[%s] TC21: Independent hand-derived golden vectors & n=1 full sign observability",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC22: Consecutive Zero-Gap n=0->0->0->0 and n=1->1->1->1 Chains
        // ====================================================================
        tc_fail_start = fail_count;
        n0_exp_c[0] =  16'sd9949;
        n0_exp_c[1] = -16'sd9949;
        n0_exp_c[2] = -16'sd9949;
        n0_exp_c[3] =  16'sd9949;

        for (k = 0; k < 4; k = k + 1) begin
            if (k == 0) @(negedge clk);
            angle_in = quad_ang[k];
            n_iter   = 4'd0;
            start    = 1'b1;
            @(negedge clk);
            if (done !== 1'b1 || cos_out !== n0_exp_c[k] || sin_out !== 16'sd0)
                record_fail(2201, quad_ang[k], 4'd0);
            else
                record_pass();
        end
        start = 1'b0;
        @(negedge clk);
        if (done !== 1'b0 || cos_out !== n0_exp_c[3] || sin_out !== 16'sd0)
            record_fail(2202, quad_ang[3], 4'd0);
        else
            record_pass();

        n1_exp_c[0] =  16'sd9949; n1_exp_s[0] =  16'sd9949;
        n1_exp_c[1] = -16'sd9949; n1_exp_s[1] =  16'sd9949;
        n1_exp_c[2] = -16'sd9949; n1_exp_s[2] = -16'sd9949;
        n1_exp_c[3] =  16'sd9949; n1_exp_s[3] = -16'sd9949;

        @(negedge clk);
        angle_in = quad_ang[0]; n_iter = 4'd1; start = 1'b1;
        for (k = 0; k < 4; k = k + 1) begin
            @(negedge clk);
            start = 1'b0;
            if (done !== 1'b0)
                record_fail(2203, quad_ang[k], 4'd1);
            @(negedge clk);
            if (done !== 1'b1 || cos_out !== n1_exp_c[k] || sin_out !== n1_exp_s[k])
                record_fail(2204, quad_ang[k], 4'd1);
            else
                record_pass();
            if (k < 3) begin
                angle_in = quad_ang[k + 1];
                n_iter   = 4'd1;
                start    = 1'b1;
            end
        end
        @(negedge clk);
        if (done !== 1'b0)
            record_fail(2205, quad_ang[3], 4'd1);
        else
            record_pass();
        $display("[%s] TC22: Consecutive zero-gap n=0->0->0->0 and n=1->1->1->1 chains",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC23: Every-Cycle (1..12) start=1 Perturbation & Single-Sign Flips
        // ====================================================================
        tc_fail_start = fail_count;
        for (d = 0; d < 4; d = d + 1) begin
            @(negedge clk);
            angle_in = quad_ang[d];
            n_iter   = 4'd12;
            start    = 1'b1;

            cycles = 0; got_done = 1'b0; x_seen = 1'b0;
            while (!got_done && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
                if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
                if (done === 1'b1) begin
                    got_done = 1'b1;
                    got_cos  = cos_out;
                    got_sin  = sin_out;
                    start    = 1'b0;
                end else begin
                    start    = 1'b1;
                    angle_in = quad_ang[(d + 1 + (cycles % 3)) % 4];
                    n_iter   = (cycles[0]) ? 4'd0 : 4'd1;
                end
            end
            @(negedge clk);
            pulse_ok = (done === 1'b0);
            check_captured_result(quad_ang[d], 4'd12, 1, 0);
        end
        $display("[%s] TC23: All-12-cycle BUSY start=1 + isolated single-sign flips ignored",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC24: 25-Angle x 16-n_iter Matrix (400 runs) + 50-Clock Long Idle
        // ====================================================================
        tc_fail_start = fail_count;
        for (d = -180; d <= 180; d = d + 15) begin
            scaled_ang = d * 256;
            for (k = 0; k <= 15; k = k + 1) begin
                verify_point($signed(scaled_ang[16:0]), k[3:0], 0);
            end
        end
        verify_point( 17'sd30720, 4'd0,  0); check_long_idle(50, cos_out, sin_out);
        verify_point(-17'sd30720, 4'd1,  0); check_long_idle(50, cos_out, sin_out);
        verify_point(-17'sd11520, 4'd12, 0); check_long_idle(50, cos_out, sin_out);
        verify_point( 17'sd11520, 4'd15, 0); check_long_idle(50, cos_out, sin_out);
        $display("[%s] TC24: 25-angle x 16-n_iter matrix (400 runs) & 50-clock long-idle checks",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC25: Tight Setup/Hold-Margin Behavioral Timing Check (+/-1 ns)
        // ====================================================================
        tc_fail_start = fail_count;
        t_err = 1'b0;
        @(negedge clk);
        #4;
        angle_in = -17'sd34560;
        n_iter   = 4'd12;
        start    = 1'b1;

        @(posedge clk);
        #1;
        start    = 1'b0;
        angle_in = 17'sd7680;
        n_iter   = 4'd2;
        if (done !== 1'b0) begin
            t_err = 1'b1;
            record_fail(2501, -17'sd34560, 4'd12);
        end

        for (k = 1; k <= 11; k = k + 1) begin
            @(posedge clk);
            #1;
            if (done !== 1'b0) begin
                t_err = 1'b1;
                record_fail(2502, -17'sd34560, 4'd12);
            end
        end

        @(posedge clk);
        #1;
        if (done !== 1'b1 || cos_out !== -16'sd11585 || sin_out !== -16'sd11586) begin
            t_err = 1'b1;
            record_fail(2503, -17'sd34560, 4'd12);
        end

        @(posedge clk);
        #1;
        if (done !== 1'b0 || cos_out !== -16'sd11585 || sin_out !== -16'sd11586) begin
            t_err = 1'b1;
            record_fail(2504, -17'sd34560, 4'd12);
        end
        if (!t_err)
            record_pass();
        @(negedge clk);
        $display("[%s] TC25: Tight setup/hold-margin behavioral timing (+/-1 ns around posedge)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC17: 1,500 Random Transactions With TRUE Zero-Gap Chains,
        // Out-of-Range Angles, All n_iter=0..15, and Mid-Run Input Noise
        // ====================================================================
        tc_fail_start = fail_count;
        seed = 32'h2026_1202;

        rand_raw  = $random(seed);
        r_cur_ang = $signed(rand_raw % 46081);
        rand_raw  = $random(seed);
        r_cur_n   = rand_raw[3:0];

        @(negedge clk);
        angle_in = r_cur_ang;
        n_iter   = r_cur_n;
        start    = 1'b1;

        for (r_idx = 0; r_idx < 1500; r_idx = r_idx + 1) begin
            rand_raw  = $random(seed);
            rand_selector = rand_raw & 32'hF;
            if (rand_selector == 0) begin
                rand_raw = $random(seed);
                if (rand_raw[0])
                    scaled_ang = 46081 + ((rand_raw[14:1]) % 19455);
                else
                    scaled_ang = -46081 - ((rand_raw[14:1]) % 19456);
                r_nxt_ang = $signed(scaled_ang[16:0]);
            end else begin
                rand_raw   = $random(seed);
                scaled_ang = rand_raw % 46081;
                r_nxt_ang  = $signed(scaled_ang[16:0]);
            end
            rand_raw = $random(seed);
            r_nxt_n  = rand_raw[3:0];
            rand_gap = (r_idx == 1499) ? 1 : rand_raw[5:4];

            r_neff     = (r_cur_n > 4'd12) ? 4'd12 : r_cur_n;
            r_exp_clks = r_neff + 1;
            cycles     = 0;
            got_done   = 1'b0;
            x_seen     = 1'b0;

            while (!got_done && cycles < TIMEOUT_CYCLES) begin
                @(negedge clk);
                cycles = cycles + 1;
                if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
                if (done === 1'b1) begin
                    got_done = 1'b1;
                    got_cos  = cos_out;
                    got_sin  = sin_out;
                end else begin
                    rand_raw = $random(seed);
                    if (rand_raw[0]) begin
                        start    = rand_raw[1];
                        angle_in = $signed(rand_raw[18:2]);
                        n_iter   = rand_raw[22:19];
                    end else begin
                        start = 1'b0;
                    end
                end
            end

            if (rand_gap == 0) begin
                angle_in = r_nxt_ang;
                n_iter   = r_nxt_n;
                start    = 1'b1;
                check_captured_result(r_cur_ang, r_cur_n, 0, 0);
            end else begin
                start = 1'b0;
                @(negedge clk);
                if (done !== 1'b0 && done !== 1'b1) x_seen = 1'b1;
                pulse_ok = (done === 1'b0);
                check_captured_result(r_cur_ang, r_cur_n, 1, 0);
                if (rand_gap > 1)
                    repeat (rand_gap - 1) @(negedge clk);
                if (r_idx < 1499) begin
                    angle_in = r_nxt_ang;
                    n_iter   = r_nxt_n;
                    start    = 1'b1;
                end
            end

            r_cur_ang = r_nxt_ang;
            r_cur_n   = r_nxt_n;
        end
        $display("[%s] TC17: 1,500 constrained-random runs (zero-gap + out-of-range + BUSY noise)",
                 (fail_count == tc_fail_start) ? "PASS" : "FAIL");

        // ====================================================================
        // TC18: Exhaustive Sweep of ALL 92,161 Legal 1/256-Deg Codes at n=12
        // ====================================================================
        if (RUN_ALL_92161_CODES) begin
            tc_fail_start = fail_count;
            reset_telemetry();
            for (code = -46080; code <= 46080; code = code + 1) begin
                verify_point($signed(code[16:0]), 4'd12, 1);
            end
            $display("  [EXHAUSTIVE 92,161 CODES n=12] worst_err=%f at %0.4f deg (code %0d, %s), clocks=%0d",
                     worst_err, worst_deg, worst_code, worst_is_sin ? "sin" : "cos", measured_clocks);
            $display("[%s] TC18: Exhaustive sweep of all 92,161 legal codes (-46080..+46080)",
                     (fail_count == tc_fail_start) ? "PASS" : "FAIL");
        end else begin
            $display("[SKIP] TC18: Disabled via RUN_ALL_92161_CODES=0");
        end

        // ====================================================================
        // Final Verification Summary
        // ====================================================================
        $display("======================================================================");
        $display("  FINAL VERIFICATION SUMMARY                                          ");
        $display("  TOTAL CHECKS       : %0d", total_checks);
        $display("  PASSED             : %0d", pass_count);
        $display("  FAILED             : %0d", fail_count);
        $display("  BG MONITOR ERRORS  : %0d", mon_fail_count);
        if (fail_count == 0 && mon_fail_count == 0)
            $display("  FINAL STATUS       : PASS (All simulation checks succeeded)");
        else
            $display("  FINAL STATUS       : FAIL (%0d total failures)", fail_count);
        $display("======================================================================");
        $finish;
    end

    // ------------------------------------------------------------------------
    // Global Watchdog Timer (300 ms)
    // ------------------------------------------------------------------------
    initial begin
        #300000000;
        $display("FATAL [WATCHDOG TIMEOUT]: Simulation hung at time %0t!", $time);
        $finish;
    end

endmodule