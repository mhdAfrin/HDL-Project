# FPGA-Based Gesture Classification (Nexys A7-100T + ADXL362)

Pipeline: **ADXL362 --SPI--> FPGA --UART--> PC (dataset) --> scikit-learn --> decision tree --> Verilog --> FPGA classifies on its own --> 7-segment / LEDs**

## What is in the project
| Path | Purpose |
|---|---|
| `vivado/src/spi_byte_master.v` | SPI mode-0 byte engine (1 MHz SCLK, MISO synchroniser) |
| `vivado/src/adxl362_controller.v` | Soft reset, ID check (AD/1D/F2), FILTER_CTL, POWER_CTL, 50 Hz burst read of X/Y/Z |
| `vivado/src/uart_tx.v`, `uart_sensor_stream.v` | 115200 8N1; one line `+0123,-0456,+1000` per sample |
| `vivado/src/axis_features.v`, `window_features.v` | 32-sample window (0.64 s) -> 15 integer features (mean/min/max/act/trend per axis) |
| `vivado/src/gesture_tree.v` | **Placeholder** (IDLE/SHAKE only). Overwritten by `export_tree.py` with your trained tree |
| `vivado/src/gesture_classifier.v`, `gesture_display.v`, `top_module.v` | Integration, 7-seg and LED output |
| `vivado/sim/` | Self-checking testbenches + `run_sim.sh` |
| `python/` | `collect_data.py`, `features.py` (must match RTL), `train_model.py`, `export_tree.py`, `make_synthetic_dataset.py` |

## Outputs
Seven-segment (rightmost digit): `I` IDLE, `L` LEFT, `r` RIGHT, `U` UP, `d` DOWN, `S` SHAKE, `C` CIRCLE, `E` sensor/ID error.
LEDs: LED0 ID ok, LED1 streaming, LED2 sample heartbeat, LED3 prediction heartbeat, LED9..LED15 one-hot gesture (IDLE..CIRCLE).

## Workflow
1. **Vivado**: `source vivado/create_project.tcl` (or add `src/*.v`, the XDC and `sim/` manually). Run the simulations, then synthesis -> implementation -> bitstream -> program.
2. **Check the sensor first**: LED0 and LED1 on. Open a serial terminal (115200): board flat should read z about +1000.
3. **Collect data** (keep one board orientation!):
   `pip install -r python/requirements.txt`
   `python python/collect_data.py --port COM5 --label LEFT --recording-id left_001`
   Repeat >= 10 recordings per class (also IDLE). Every `--recording-id` must be unique. Repeat the gesture ~3 times inside each 3 s recording.
4. **Train / compare models**: `python python/train_model.py --input dataset/gestures.csv --output models`
   Compares Decision Tree, Random Forest, kNN, SVM and Logistic Regression with CV that holds out whole recordings, prints the confusion matrix, and keeps the **decision tree** for the FPGA (only integer comparisons, tiny).
5. **Export to Verilog + golden vectors**:
   `python python/export_tree.py --model models/gesture_tree.joblib --output vivado/src/gesture_tree.v --dataset dataset/gestures.csv --sim-dir vivado/sim`
6. **Verify RTL == Python**: `cd vivado/sim && ./run_sim.sh` -> `PASS tb_gesture_classifier`. Rebuild the bitstream and demo.

No Python data yet? `python python/make_synthetic_dataset.py` creates **synthetic** data purely to test the pipeline. Never report results from it.

## Design notes
- ADXL362: +/-2 g, ODR 100 Hz, HALF_BW (`FILTER_CTL=0x13`, parameter `FILTER_CTL_VAL`), 12-bit data = `{H[3:0], L}`, 1 g about 1000 counts. For harder shakes try `8'h53` (+/-4 g) and re-collect data.
- Window size is `LOG2N` (5 -> 32 samples). If you change it, change `LOG2N` in `python/features.py` **and** in `top_module.v`, then retrain.
- Features use integer maths only so Python and RTL agree bit-for-bit. `trend` (first half minus second half) is what separates LEFT from RIGHT and UP from DOWN.
- Predictions are made on tumbling windows (one per 0.64 s). Start the gesture, hold for a moment, and the display updates at the next window boundary.
