# Formal verification (SymbiYosys)

`fv/formal/` holds standalone SymbiYosys (`.sby`) proofs using the `read_slang` frontend and `smtbmc yices` engine. Each proof runs both unbounded **k-induction (`prove`)** and **reachability (`cover`)**.

## Reproduce

Activate `oss-cad-suite` (containing `sby`, `yosys`, and `yices-smt2`), then run from the repository root:

```sh
source /path/to/oss-cad-suite/environment
bash tools/run_formal.sh
```

## Proof suite

| SBY config | Wrapper | Properties | Status |
| --- | --- | --- | --- |
| `fv/formal/pulse_stretcher.sby` | `fv/formal/pulse_stretcher_formal.sv` | Reset clears output; pulse stretches for `g_LENGTH` cycles; retrigger & idle | PASS (`prove` + `cover`) |
| `fv/formal/edge_detect.sby` | `fv/formal/edge_detect_formal.sv` | Rising edge pulses; falling edge & stable input stay low | PASS (`prove` + `cover`) |
| `fv/formal/arbiter.sby` | `fv/formal/arbiter_formal.sv` | One-hot priority mask; `$onehot0` mutual exclusion; grant hold & handover | PASS (`prove` + `cover`) |
| `fv/formal/fifo.sby` | `fv/formal/fifo_formal.sv` | Pointer/occupancy bounds; empty/full flags; +1/-1/0 `usedw_o` transitions | PASS (`prove` + `cover`) |

GitHub Actions runs the same script on every push and pull request in [`.github/workflows/formal.yml`](../../.github/workflows/formal.yml).
