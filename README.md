# VHDL Brainfuck CPU

An 8-bit CPU written in VHDL that executes [Brainfuck](https://en.wikipedia.org/wiki/Brainfuck) programs. The CPU is described as a single finite state machine and uses one synchronous RAM for both instructions and data.

This started as a university assignment (FIT VUT, INP course, 2024) and was completed as a personal project.

## Highlights

- Complete CPU implemented in VHDL: FSM, registers, multiplexers and memory interface
- One synchronous RAM shared by instructions and data
- Nested loops without a stack, using a simple bracket counter
- Extended instructions (`$`, `!`) and `@` delimiter for program/data layout
- Verified with a GHDL + cocotb testbench (11 tests, including a decimal printf program)
- Simulator and FPGA scripts for QuestaSim and PYNQ/Vivado included

## Features

- 8-bit data cells and a 13-bit address space (8K cells)
- One synchronous RAM shared by program and data
- Separate program counter (`PC`) and data pointer (`PTR`)
- 8-bit temporary register (`TMP`)
- Nested loops using a bracket counter (`CNT`)
- Input and output ports for keyboard and LCD
- `READY` and `DONE` status signals
- Fully synchronous design, no latches

## Instruction set

The CPU supports standard Brainfuck plus a few small extensions:

| Char | Meaning |
|------|---------|
| `>`  | Move the data pointer right |
| `<`  | Move the data pointer left |
| `+`  | Increment the current cell |
| `-`  | Decrement the current cell |
| `.`  | Write the current cell to the output |
| `,`  | Read input into the current cell |
| `[`  | Jump forward past the matching `]` if the current cell is 0 |
| `]`  | Jump back to the matching `[` if the current cell is not 0 |
| `$`  | Copy the current cell into `TMP` |
| `!`  | Write `TMP` back into the current cell |
| `@`  | Instruction/data delimiter and halt marker |

On start, the CPU scans memory for the first `@`. Everything after it is treated as data. Execution always begins at address 0 and stops when the CPU reaches `@` in the instruction stream. This makes it easy to put a program and its initial data in the same RAM image.

## How it works

The design is split into a few small processes:

- `PC` - program counter, points to the current instruction
- `PTR` - data pointer, points to the current Brainfuck cell
- `CNT` - counter used to match nested `[` and `]`
- `TMP` - temporary 8-bit register for `$` and `!`
- `MX1` - selects `PC` or `PTR` as the RAM address
- `MX2` - selects the value written to RAM (input, `TMP`, cell + 1, cell - 1)
- `state_reg` - holds the current FSM state
- `next_state_logic` - computes the next state and all control signals

All state transitions happen on the clock edge. The RAM is synchronous, so instructions that read and then write a cell use a few extra states to wait for the data. This is why the FSM has several short states such as `PLUS1`...`PLUS4` and `MINUS1`...`MINUS4`.

### Control flow

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> START : EN=1
    START --> SREAD
    SREAD --> START : not at sign
    SREAD --> INIT : at sign
    SREAD --> HALT : zero byte
    INIT --> GET
    HALT --> HALT
    GET --> READ
    READ --> PLUS1 : plus
    READ --> MINUS1 : minus
    READ --> GT : right
    READ --> LS : left
    READ --> DOT1 : print
    READ --> COMMA1 : input
    READ --> LBRAC1 : open bracket
    READ --> RBRAC1 : close bracket
    READ --> BUCK1 : dollar
    READ --> EXCLAM1 : exclamation
    READ --> STOP : at sign
    READ --> GET : other char
    GT --> GET
    LS --> GET
    PLUS1 --> PLUS2
    PLUS2 --> PLUS3
    PLUS3 --> PLUS4
    PLUS4 --> GET
    MINUS1 --> MINUS2
    MINUS2 --> MINUS3
    MINUS3 --> MINUS4
    MINUS4 --> GET
    DOT1 --> DOT2
    DOT2 --> GET
    COMMA1 --> COMMA2
    COMMA2 --> COMMA3
    COMMA3 --> GET
    LBRAC1 --> LBRAC2
    LBRAC2 --> GET : cell not zero
    LBRAC2 --> LBRAC3 : cell is zero
    LBRAC3 --> GET : CNT zero
    LBRAC3 --> LBRAC4 : CNT nonzero
    LBRAC4 --> LBRAC3
    RBRAC1 --> RBRAC2
    RBRAC2 --> GET : cell is zero
    RBRAC2 --> RBRAC3 : cell not zero
    RBRAC3 --> GET : CNT zero
    RBRAC3 --> RBRAC4 : CNT nonzero
    RBRAC4 --> RBRAC3
    BUCK1 --> BUCK2
    BUCK2 --> GET
    EXCLAM1 --> EXCLAM2
    EXCLAM2 --> GET
    STOP --> [*]
```

## Repository structure

```
.
├── src/
│   ├── cpu.vhd      # CPU implementation
│   └── login.b      # sample Brainfuck program (prints "xtasmad00")
├── test/
│   ├── cpu.py       # cocotb testbench and tests
│   ├── Makefile     # GHDL / Questa / Vivado targets
│   └── scripts/     # test library, simulator and FPGA scripts
└── requirements.txt
```

## Requirements

- Python 3.10+
- GHDL 1.0+ (or QuestaSim)
- `cocotb`, `pytest` and `makefun` from `requirements.txt`
- GNU Make. On Windows the `Makefile` is easiest to run from WSL or Git Bash.

## Setup and running the tests

```bash
python -m venv env

# Windows
env\Scripts\activate
# Linux / macOS
source env/bin/activate

pip install -r requirements.txt

cd test
make
```

`make` compiles `src/cpu.vhd` with GHDL and runs the cocotb tests. The testbench emulates the RAM, the LCD and the keyboard, and checks the result of each program.

If GHDL is not in `PATH`, pass its location explicitly:

```bash
make GHDL_BINARY=/path/to/ghdl
```

Other useful targets (run from `test/`):

- `make synthesized` - simulate the synthesized VHDL produced by GHDL
- `make questa` - open the simulation in QuestaSim
- `make bitstream` - build a bitstream for the PYNQ board with Vivado

The last two require the simulator / Vivado toolchain and are optional.

## Tests

The testbench covers the main parts of the CPU:

- reset and initialization
- `+` / `-` cell updates
- `>` / `<` pointer movement
- `.` output and `,` input
- `[` / `]` loops
- `$` / `!` temporary register
- `login.b`, a sample program that prints `xtasmad00`
- a printf-style test that converts a number to decimal and prints it

## Acknowledgements

The testbench, test library, Makefile and board scripts are part of the FIT VUT INP course materials (c) Zdenek Vasicek, 2024. The CPU design in `src/cpu.vhd` and the sample program `src/login.b` are my own work.
