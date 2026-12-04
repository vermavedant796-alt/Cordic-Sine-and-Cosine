# Cordic-Sine-and-Cosine
To build a circuit that accepts an angle from -90 to +90 degrees and returns its sine and cosine. Reuse one shift-and-add stage for one small rotation per clock.


1. sincos.v — Top-level wrapper that integrates all five submodules into a full-circle sine/cosine engine. It clamps n_iter to a maximum of 12 to match the ROM depth and latches sign_sin and sign_cos on load so mid-run input changes cannot corrupt output polarity.


2. full_circle.v — Purely combinational pre-processor that folds signed 17-bit inputs (-46080 to +46080, covering -180^\circ to +180^\circ) into Quadrant 1 (0 to 23040). It outputs reduced_angle alongside sign_sin and sign_cos flags while defaulting all outputs to zero to avoid inferred latches.
 
  
3. controlpath.v — Sequential FSM and iteration counter that manages load, step, and idx using a busy state while automatically ignoring start pulses mid-run. It latches n_iter, steps idx from 0 to n - 1 (including clean n_iter == 0 handling), and asserts a single-clock done pulse.

   
 4. lookup_table.v — Purely combinational 12-entry ROM (idx 0–11) that supplies pre-computed 17-bit signed step_angle micro-rotation constants (11520 down to 7). Any index outside 0–11 defaults to 0.


5. datapath.v — Sequential shift-and-add CORDIC core that initializes x <= 9949 (1/K), y <= 0, and z <= angle_in on load to cancel CORDIC gain without multipliers. On each step, it performs arithmetic right shifts (>>> idx) and updates x, y, and z simultaneously based on z >= 0.

   
6. sign_adjustment.v — Purely combinational post-processor that restores full-circle quadrant polarity by negating y when sign_sin is asserted and x when sign_cos is asserted. It drives signed 16-bit sin_out and cos_out directly with zero added latency.

   
7. testbench.sv — Self-checking verification suite (TC01–TC25) combining a continuous background monitor, analytical error bounds, and a bit-exact reference model. It validates edge cases, protocol timing, and an exhaustive sweep of all 92,161 legal angle codes.
