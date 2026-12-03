# Does Streaming a Model Off an SSD Slow It Down or Wear It Out?

Two claims, one 7.7 GB laptop, six measured runs.

**Answer: neither — a cold SSD costs 9% at worst, and the drive writes about 200 KB per token, not megabytes.**

This repository contains the raw CSVs, the disk counters, and the exact commands. Nothing here is estimated except where it says `arithmetic`.

---

## Hardware

| | |
|---|---|
| CPU | 12th Gen Intel Core i3-1215U — 6 cores (2P + 4E), 8 threads |
| SIMD | AVX2 only (no AVX-512; llama.cpp loads `ggml-cpu-alderlake`) |
| RAM | 7.73 GB |
| Drive | Solidigm P41 Plus 512 GB NVMe, rated **200 TBW** |
| OS | Windows 11 |
| Build | llama.cpp `1.1.0-dev (build 12927, commit 765002119)` |
| Model | Qwen2.5-3B-Instruct Q4_K_M — 1,929,903,264 bytes (1.93 GB) |
| SHA-256 | `9c9f56a391a3abbd5b89d0245bf6106081bcc3173119d4229235dd9d23253f94` |

Threads: `-t 6`, because 6 is the physical core count and throughput stops scaling past it.

---

## Results

### Warm (file already in the page cache)

| Load mode | pp512 tok/s | tg128 tok/s |
|---|---:|---:|
| auto | 38.77 | 8.61 |
| `-lm none` (RAM) | 49.02 | 9.36 |
| `-lm mmap` (drive) | 49.69 | 9.47 |

Memory vs disk: **+1.2%** — noise. This proves nothing, because both runs served the same cached pages.

### Cold (cache evicted)

| Method | pp512 | tg128 | vs warm (tg) |
|---|---:|---:|---:|
| 8 GB of zeros written and read back | 43.74 | 9.15 | −3.4% |
| 5 GB anonymous memory, every page touched | 44.73 | 8.62 | **−9.0%** |

**Cold costs at most 9%** with the strongest eviction possible without a reboot.

> Note: `data/cold.csv` (21.34 / 4.75) is **not valid**. The 7.7 GB filler was left in the page cache during the benchmark, so the machine was paging the whole time. See [Invalid run](#invalid-run).

### Sustained generation

| | |
|---|---:|
| Duration | 172 s |
| Generation rate | 7.7 tok/s |
| Read | 2,185.8 MB |
| Written | 464.1 MB |
| Read per token (after the model load) | ~200 KB |
| Write rate | ~10.3 GB/h |
| Endurance at 24/7 | ~2.2 years to 200 TBW |
| Endurance at 1 h/day | ~53 years |

The 464 MB of writes are **pagefile**, not the model: the model was read once, and the run had no restarts.

### Under load

A 512-token benchmark run while the machine was busy:

| | |
|---|---:|
| pp128 / tg512 | 31.34 / 6.15 tok/s |
| Read | 7,175.2 MB |
| Written | 1,208.2 MB |
| Per token | ~10 MB |

This is the case the "SSD streaming is terrible" threads describe — and it is real, **but it is memory pressure, not the drive.** When RAM is exhausted the model is evicted and re-read continuously.

---

## The arithmetic that outlives the hardware

`tokens/s = bandwidth ÷ model size` — for any model that does not fit in memory.

70B at 4-bit ≈ **39.4 GB** (70 × 4.5 bits ÷ 8).

| Medium | Bandwidth | tok/s | One token every |
|---|---:|---:|---:|
| RTX 3090 (24 GB VRAM — does not fit) | 936 GB/s | 23.8 | — |
| P41 Plus, spec | 4.1 GB/s | 0.10 | 10 s |
| SATA SSD | 0.55 GB/s | 0.014 | 70 s |

---

## Invalid run

`data/cold.csv` — pp512 **21.34**, tg128 **4.75**.

Method: 7.7 GB filler was read into the page cache and **left there** while the benchmark ran. Counters show 9,044 MB read for a 1.93 GB model (4.7× re-read) and 4,098 MB written in ~90 s.

That measures a machine with no free memory, not a cold drive. It is included for transparency, not as evidence.

---

## Reproduce it

```bash
# warm
llama-bench -m qwen3b.gguf                        -p 512 -n 128 -t 6 -r 3
llama-bench -m qwen3b.gguf -lm none               -p 512 -n 128 -t 6 -r 3
llama-bench -m qwen3b.gguf -lm mmap               -p 512 -n 128 -t 6 -r 3

# cold — evict with anonymous memory, then benchmark immediately
python scripts/evict.py 5      # touches 5 GB of anonymous pages
llama-bench -m qwen3b-cold.gguf -lm mmap -p 512 -n 128 -t 6 -r 3

# sustained generation with disk counters
powershell -f scripts/disk-counters.ps1 start
llama-cli -m qwen3b.gguf -st -p "$(cat prompt.txt)" -n 3000 -t 6
powershell -f scripts/disk-counters.ps1 stop
```

Disk counters on Windows: `Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk` (cumulative bytes).

---

## Limitations

- One machine, one model, one drive. Nothing here generalises to a 70B model on a desktop.
- Both cold runs are single repetitions; a reboot is the only true cold boot and was not performed.
- Prompt processing varies between runs (43.74 → 55.43); generation is stable. **Quote generation.**
- The drive's real sequential read was not measured — only the spec (4.1 GB/s) is quoted.
- The filler-eviction method creates memory pressure by design. That is the point of the under-load section, but it makes the method a poor proxy for a freshly rebooted machine.

---

## Files

```
data/baseline.csv       warm, auto
data/from-ram.csv       warm, -lm none
data/from-ssd.csv       warm, -lm mmap
data/cold-mmap.csv      cold, zeros filler        (valid)
data/cold2-mmap.csv     cold, anon memory         (valid)
data/cold.csv           cold, filler left in cache (INVALID)
data/cold2.csv          cold, filler deleted      (valid)
data/wear.csv           512-token run under load
data/disk_*.txt         sustained run counters
data/cold*_*.txt        cold run counters
data/w_*.txt            512-token run counters
data/run.log            sustained generation log
data/model.sha256       model hash
data/prompt.txt         the prompt used
```

## License

MIT — see `LICENSE`. Data is free to reuse with attribution.
