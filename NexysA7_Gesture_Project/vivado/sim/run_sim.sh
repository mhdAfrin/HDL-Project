#!/bin/sh
# Icarus Verilog regression (optional - Vivado xsim works too). Run from vivado/sim.
set -e
S=../src
iverilog -g2005 -o /tmp/t_spi.vvp tb_spi_byte_master.v $S/spi_byte_master.v && vvp /tmp/t_spi.vvp | grep -E "PASS|FAIL"
iverilog -g2012 -o /tmp/t_sys.vvp tb_sensor_uart.v $S/spi_byte_master.v $S/adxl362_controller.v $S/uart_tx.v $S/uart_sensor_stream.v && vvp /tmp/t_sys.vvp | grep -E "line|PASS|FAIL"
# needs rtl_samples.mem / rtl_expected.mem from python/export_tree.py (--dataset ... --sim-dir .)
if [ -f rtl_expected.mem ]; then
  iverilog -g2012 -o /tmp/t_gc.vvp tb_gesture_classifier.v $S/gesture_classifier.v $S/window_features.v $S/axis_features.v $S/gesture_tree.v && vvp /tmp/t_gc.vvp | grep -E "PASS|FAIL|MISMATCH"
fi
