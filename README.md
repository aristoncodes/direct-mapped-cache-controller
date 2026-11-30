# Direct-Mapped Cache Controller

A synthesizable Verilog-2001 **Direct-Mapped Cache Controller** implementing a **4 KB**, **Write-Back with Write-Allocate** cache subsystem interfaced to a configurable multi-cycle main memory model.

---

## Architecture Summary

- **Organization:** Direct-mapped, 256 cache lines × 16 bytes/line = **4096 bytes (4 KB)**
- **Addressing:** 32-bit byte-addressed bus split into `Tag [31:12]` (20 bits), `Index [11:4]` (8 bits), `Word Offset [3:2]` (2 bits), and `Byte Offset [1:0]` (2 bits)
- **Write Policy:** **Write-Back with Write-Allocate** (dirty tracking per line; write misses fetch the full 128-bit block before updating the targeted 32-bit word)
- **Control FSM:** 4-state Moore/Mealy controller (`IDLE`, `COMPARE_TAG`, `WRITE_BACK`, `ALLOCATE`)
- **Main Memory Model:** 16 KB (`4096 × 32-bit` words) block-addressable memory with a fixed **5-cycle** (`LATENCY = 5`) 128-bit block transfer handshake

See [docs/spec.md](docs/spec.md) for the locked parameter table, ASCII address breakdown, Verilog module interfaces, and FSM transition table.

---

## Team Roster & Module Ownership

| Team Member | GitHub | Assigned Deliverables |
| :--- | :--- | :--- |
| **Satyam Singh** | `satyam19-prog` | Repository skeleton, `README.md`, `docs/spec.md`, `src/cache_array.v`, `src/main_memory.v` |
| **Manya Verma** | — | `src/cache_controller.v`, `src/cache_top.v` |
| **Aditya Yadav** | — | `tb/tb_cache_directed.v`, `tb/tb_cache_perf.v` |
| **Jigyasu Kalyan** | — | `docs/IEEE_Report.tex` |

---

## Repository Directory Layout

```text
direct-mapped-cache-controller/
├── README.md                  # Project overview, team ownership, and build instructions
├── docs/
│   ├── spec.md                # Locked architecture, port contracts, and FSM transition spec
│   └── IEEE_Report.tex        # Final IEEE project report (Jigyasu Kalyan)
├── src/
│   ├── cache_array.v          # 256-line direct-mapped tag/valid/dirty/data storage (Satyam Singh)
│   ├── main_memory.v          # Multi-cycle 128-bit block main memory model (Satyam Singh)
│   ├── cache_controller.v     # 4-state cache FSM controller (Manya Verma)
│   └── cache_top.v            # Top-level cache + memory integration (Manya Verma)
├── tb/
│   ├── tb_cache_directed.v    # Directed functional verification suite (Aditya Yadav)
│   └── tb_cache_perf.v        # Workload performance & AMAT benchmark suite (Aditya Yadav)
├── sim/                       # Simulation binaries (.vvp) and waveform dumps (.vcd)
└── results/                   # Simulation logs, hit/miss reports, and AMAT tables
```

---

## Build & Simulation Commands (Icarus Verilog / GTKWave)

### 1. Syntax & Elaboration Check (Storage & Memory Modules)
```bash
iverilog -g2001 -Wall -t null src/cache_array.v src/main_memory.v
```

### 2. Compile & Run Directed Functional Testbench
```bash
iverilog -g2001 -Wall -o sim/tb_directed.vvp \
  src/cache_array.v src/main_memory.v src/cache_controller.v src/cache_top.v tb/tb_cache_directed.v
vvp sim/tb_directed.vvp
```

### 3. Compile & Run Performance Benchmark Testbench
```bash
iverilog -g2001 -Wall -o sim/tb_perf.vvp \
  src/cache_array.v src/main_memory.v src/cache_controller.v src/cache_top.v tb/tb_cache_perf.v
vvp sim/tb_perf.vvp
```

### 4. Inspect Waveforms in GTKWave
```bash
gtkwave sim/cache_waves.vcd
```
