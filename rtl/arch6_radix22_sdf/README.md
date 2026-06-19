# Architecture 6: Radix-2² Single-path Delay-Feedback (SDF) FFT

1024-point DIT FFT using the **radix-2² SDF** structure: a continuous-streaming,
single-path pipeline that achieves **radix-4 multiplier counts with radix-2
butterfly and control simplicity**.

## Why radix-2² SDF

A pure radix-4 SDF butterfly is complex to control. The radix-2² decomposition
keeps simple radix-2 butterflies but reorganizes the twiddles so that one of
every two twiddle multiplications degenerates to a **trivial -j rotation**
(real/imag swap + negate). The result:

- **1 sample/cycle** continuous throughput (true streaming).
- A **nontrivial complex multiplier only once per radix-2² unit** (every two
  columns) → same multiplier count as radix-4.
- **Radix-2 butterflies + simple control** (single index counter drives all
  stage select/rotation bits).
- Single delay-feedback line per sub-stage → minimal memory (~N words total).

## Structure (N = 1024)

10 radix-2 columns grouped into **5 radix-2² units**. Each unit:

```
  in -> [BF Type-I  (FB depth D1)] -> [BF Type-II + (-j)  (FB depth D2)] -> [× W_N^k] -> out
         D1 = N >> (4u+1)             D2 = N >> (4u+2)        one nontrivial mult/unit
```

## Files
| File | Description |
|------|-------------|
| `bf_sdf_type1.v` | Radix-2 SDF butterfly (delay-feedback), sub-stage 1 |
| `bf_sdf_type2.v` | Radix-2 SDF butterfly + trivial -j rotation, sub-stage 2 |
| `sdf_stage_radix22.v` | One radix-2² unit (BF1 + BF2 + one complex multiply) |
| `fft_1024_radix22_sdf_top.v` | 5-unit cascade, AXI4-Stream, 1 sample/cycle |
| `fft_arch6_wrapper.v` | ASIC/FPGA wrapper for the master comparison harness |
| `tb/tb_fft_radix22_sdf.v` | Streaming self-checking testbench |

## USP vs the iterative radix-4 engine (Arch 5)

| | Radix-4 memory engine (Arch 5) | Radix-2² SDF (Arch 6) |
|--|--|--|
| Throughput | one frame at a time | **1 sample/cycle continuous** |
| Butterflies | 1 shared (iterative) | pipelined (2 per unit) |
| Multipliers | 3 per butterfly issue | **1 nontrivial per radix-2² unit** |
| Control | dynamic FSM | **single index counter** |
| Memory | 2 full RAM banks | **delay-feedback lines (~N words)** |
| Best for | minimum area | **high-throughput streaming** |

## Status / caveats
Synthesizable as written. Latency-alignment constants and the per-unit twiddle
addressing should be confirmed against a simulator run; output is in bit-reversed
order (append a reorder buffer if natural order is required).
