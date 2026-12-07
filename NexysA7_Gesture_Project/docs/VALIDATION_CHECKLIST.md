# Validation checklist - tick before claiming a working classifier

Already verified in simulation (Icarus Verilog + Yosys synthesis, no board/Vivado):
- [x] SPI byte master mode 0 (tb_spi_byte_master)
- [x] ADXL362 init + ID check + 12-bit sign handling + 6-byte burst read against a behavioural sensor model (tb_sensor_uart)
- [x] UART line format "+0123,-0456,+1000\r\n" decoded correctly (tb_sensor_uart)
- [x] RTL window features + exported tree == Python/scikit-learn on golden windows (tb_gesture_classifier)
- [x] Design synthesizes without latches/errors (Yosys, xc7 target)

Still REQUIRED on real hardware / Vivado:
- [ ] Vivado synthesis + implementation + bitstream with no critical warnings; timing met at 100 MHz
- [ ] LED test: LED0 (ID ok) and LED1 (streaming) light up; LED2 blinks at ~25 Hz toggle (50 Hz samples)
- [ ] Seven-segment shows I when still, E if the sensor is disconnected/ID wrong
- [ ] Serial terminal (115200 8N1) shows ~50 lines/s; board flat -> z ~ +1000, x,y ~ 0 (+/-2 g, 1 mg/LSB); tilting changes values with the right sign
- [ ] Fix and note a physical orientation convention (e.g. USB connector toward you); keep it for ALL recordings and the demo
- [ ] Collect >= 10 independent recordings per class (IDLE, LEFT, RIGHT, UP, DOWN, SHAKE, CIRCLE), different days/people if possible
- [ ] Report grouped-CV accuracy, per-class precision/recall and confusion matrix from train_model.py
- [ ] Re-run export_tree.py with --dataset/--sim-dir and confirm tb_gesture_classifier prints PASS
- [ ] Live demo: perform each gesture 20 times, record the real-time confusion matrix
