# emacs-vhd-template

VHDL and FPGA file templates for Emacs. It uses only what ships with Emacs
(`auto-insert`, `completing-read`, `vhdl-mode`), with no packages to install.

- Open a new `foo.vhd` and pick a template from a list of 56, the things an
  FPGA engineer keeps re-writing: entity, testbench, FSM, CDC synchronizers
  (including a handshake bus synchronizer and an async FIFO), UART, SPI,
  AXI-Lite, AXI-Stream and Avalon blocks, a UVVM-style testbench package
  (clock generator, pulses, `check_value`, `await_value`, alert counting,
  scoreboard) and bus functional models (BFMs) on top of it, top level,
  GHDL and Vivado scripts, constraints.
- Write the documents around a block as Org files: one command creates the
  interface control document (ICD), requirements, design description,
  verification plan and traceability matrix of a block, linked to each
  other. The port table is read from the entity and the matrix is generated
  from the requirements. Test report, decision record, design review and
  release note come from the same chooser.
- Insert snippets at point: clocked process, `case`, `generate`, entity
  instance, and more. They are indented to fit the surrounding code.
- New `.xdc` (Vivado) and `.sdc` files are filled with a constraints template.
- Templates are plain `.vhd` files, not Elisp. Edit them with any editor,
  add your own, or override the bundled ones from your own directory.

Tested with Emacs 29 and 31, GHDL 4 and 6 (`make check`). It needs Emacs 27.1 or newer.

## Install

```sh
git clone https://github.com/pcsf/emacs-vhd-template ~/src/emacs-vhd-template
```

Add this to `~/.emacs.d/init.el`:

```elisp
(add-to-list 'load-path "~/src/emacs-vhd-template")
(require 'vhdl-tpl)

(setq auto-insert-query nil)              ; don't ask "Perform vhdl-tpl-auto-insert?"
(setq vhdl-tpl-author "Your Name")        ; default: user-full-name
;; (setq vhdl-tpl-user-directory "~/.emacs.d/vhdl-tpl/")   ; your own templates

(vhdl-tpl-setup)
```

`vhdl-tpl-setup` does three things:

1. Registers the template chooser in `auto-insert-alist` for `*.vhd` and
   `*.vhdl`, and templates for `*.xdc` and `*.sdc`. Turn the constraint
   templates off with `(setq vhdl-tpl-constraint-templates nil)` before the
   call.
2. Turns on `auto-insert-mode`. It only acts on **new, empty** files.
3. Enables `vhdl-tpl-mode` (the key bindings below) in `vhdl-mode` and
   `vhdl-ts-mode` buffers.

## Everyday use

| You do                          | What happens                                             |
|---------------------------------|----------------------------------------------------------|
| `C-x C-f src/uart_tx.vhd`       | Asks for a template, then for its variables              |
| `C-x C-f src/uart_tx_tb.vhd`    | Same, and proposes `testbench` (from the `_tb` suffix)   |
| `C-c t n`                       | New file: pick template, then file name                  |
| `C-c t b`                       | New two-process block, test first: package, skeleton, testbench, `project.mk` |
| `C-c t d`                       | The documents of a block, in `doc/`: ICD, requirements, design, plan, matrix |
| `C-c t t`                       | Insert a whole-file template at point                    |
| `C-c t s`                       | Insert a snippet at point, indented for the context      |
| `M-x auto-insert`               | Insert a template into the current empty buffer          |

The template list shows a one-line description next to each name and is
grouped into Design, Verification, Project files and Documents (Emacs 28 or
newer shows the groups). A new `.vhd` file is offered the VHDL templates
only, and `C-c t t` / `C-c t s` offer what fits the file type of the buffer;
`C-u` before them, or `C-c t n`, lists everything.

A template that needs another one says so: `top_level` instantiates
`reset_sync` and `counter`, a BFM uses `tb_util_pkg`. When the new file is
created and one of those is missing next to it, you are asked once whether
to create them too. Existing files are never touched.
`vhdl-mode` already owns `C-c C-t` for its own templates, so this package uses
`C-c t`. Change it with `(setq vhdl-tpl-key-prefix "C-c v")`, or `nil` for no
binding.

The variable prompts use the file name for their defaults. For
`src/uart_tx.vhd`, the entity is named `uart_tx`, so `RET` accepts it. For
`uart_tx_tb.vhd`, the testbench is `uart_tx_tb` and the device under test
defaults to `uart_tx`. After insertion, point is left where you would start
typing.

Suggested file names:

| Suffix / prefix     | Proposed template |
|---------------------|-------------------|
| `_tb`, `tb_`        | `testbench`       |
| `_pkg`              | `package`         |
| `_top`              | `top_level`       |
| anything else       | `entity_arch` (`vhdl-tpl-default-template`) |

## Two-process blocks, test first

`C-c t b` (`M-x vhdl-tpl-new-block`) asks for the project root and a block
name, then writes everything a new block needs:

```
project.mk            mk build framework settings (only if there is none)
Makefile              include mk/Makefile (only if there is none)
src/<name>_pkg.vhd    port records, one in and one out
src/<name>.vhd        two-process skeleton with an empty comb process
tb/tb_util_pkg.vhd    the testbench package (only if there is none)
tb/tb_<name>.vhd      testbench with TC-01 and TC-02, ends with TEST PASSED
src/.compile_order    the package before the block (new lines only)
tb/.compile_order     tb_util_pkg first, the testbench last
```

An existing `project.mk` gets `TESTS += tb_<name>` instead. Nothing is ever
overwritten. The build runs on the
[mk framework](https://github.com/Pcsf/makefile_project_template) (commit
`f87eeee` or later), added once per project:

```sh
git submodule add https://github.com/Pcsf/makefile_project_template.git mk
```

Then the loop:

| Step     | Do                                                     | Expect |
|----------|--------------------------------------------------------|--------|
| RED      | `make test TEST_CHECK=0`                               | `error: [TC-02] CHECK FAILED: busy` in `build/test/tb_<name>.log`; the summary says SKIPPED |
| GREEN    | add the `comb` lines one test case needs, `make test`  | `[TEST] PASSED` |
| Next     | `C-c t s tc` in the testbench                          | a new numbered test case that fails until you write its check |
| Refactor | change `comb` and `reg_type`, testbench untouched, `make test` | still `[TEST] PASSED` |

As written, the skeleton fails TC-02 ("start raises busy on the next clock").
One line in `comb` makes it pass, with the default interface name (the block
name, so the ports are `<name>i` and `<name>o`):

```vhdl
if <name>i.start = '1' then v.busy := '1'; end if;
```

What saves time later:

- **TC-01 passes on the empty skeleton,** because the reset values already
  satisfy it. Any test that passes before its logic exists has not shown it
  can fail. Break the design on purpose once (a wrong `REG_RESET` value, a
  dropped condition), watch exactly that test fail, then undo it.
- **Look at waveforms in GHW.** `make simulate` writes
  `build/<project>.ghw`. GHDL leaves record signals out of a VCD, so a
  two-process design looks empty there.
- **The skeleton says where each signal goes:** a memory -> its own RAM
  entity (`ram_sdp`), another clock -> a synchronizer first (`sync_2ff`),
  needed after the next edge or an output -> a `reg_type` field, anything else
  -> a variable in `comb`, with a default.
- **The testbench stops itself** with `std.env.stop`, so `make simulate`
  ends on its own; `make test` also has the `TEST_TIME` limit.

## What is included

All VHDL is VHDL-2008, uses `ieee.numeric_std`, and has synchronous
active-high reset unless noted. Every template is analysed, elaborated and
simulated with GHDL by `make check` (see [Tests](#tests)).

### File templates (`templates/`)

**Design basics**

| Template          | Contents |
|-------------------|----------|
| `entity_arch`     | Entity and RTL architecture: generic width, clocked process, sync reset |
| `two_process_pkg`, `two_process` | Gaisler two-process style: port records and component package, then `comb` and `regs` processes with a `reg_type` record, `REG_RESET` as reset and initial value, outputs driven from register fields |
| `two_process_skeleton` | The same structure with an empty `comb` process: the RED stub for test-first design (used by `C-c t b`) |
| `two_process_tb` | Test-first testbench for a two-process block on `tb_util_pkg`: port records, `tc_start` per test case, inputs driven after the rising edge and outputs checked on the falling edge, `TEST PASSED` for `make test` |
| `package`         | Package and body: constants, types, `clog2` |
| `fsm`             | State machine in the two-process style: state and registered Moore outputs in one record, recovery from illegal states |
| `counter`         | Modulo-N counter with enable and wrap strobe |
| `edge_detect`     | Rising, falling or any-edge pulse, chosen by a generic |
| `debounce`        | Button debouncer: input synchronizer plus stability counter, time set in ms |
| `pwm`             | PWM generator |
| `lfsr`            | LFSR / PRBS generator, maximal length |
| `top_level`       | FPGA top: board clock and reset button, `reset_sync`, blinking LED (needs `reset_sync` and `counter`) |

**Clock domain crossing**

| Template          | Contents |
|-------------------|----------|
| `sync_2ff`        | N-flop single-bit synchronizer, `ASYNC_REG` (Xilinx) and `SYNCHRONIZER_IDENTIFICATION` (Intel) |
| `reset_sync`      | Reset that asserts asynchronously and releases synchronously |
| `pulse_sync`      | Single-pulse transfer between two clocks (toggle method) |
| `level_sync`      | Single-bit level follower between two clocks at any clock ratio, active high or low: the output stays active as long as the input does, a pulse shorter than a destination clock period is stretched instead of lost, `src_drop` flags pulses that merged (needs `sync_2ff`). The constraints it needs are in its header and in `xdc_constraints` |
| `bus_sync_handshake` | Multi-bit word between two clocks: 2-phase req/ack handshake, the word is frozen until the acknowledge is seen; for configuration words and commands. The constraints it needs are in its header and in `xdc_constraints` |
| `fifo_async`      | Asynchronous FIFO: Gray-coded pointers, registered full/empty, two clocks and resets |

**Memory and datapath**

| Template          | Contents |
|-------------------|----------|
| `fifo_sync`       | Single-clock FIFO with full/empty flags and block RAM inference |
| `ram_sdp`         | Simple dual-port RAM, `ram_style` attribute |
| `rom_lut`         | ROM / lookup table filled by a function (sine table), block RAM inference |
| `shift_reg`       | Delay line without reset, maps to SRL / shift-register RAM |
| `mac_dsp`         | Multiply-accumulate with input, multiplier and accumulator registers, DSP block inference |

**Interfaces and protocols**

| Template          | Contents |
|-------------------|----------|
| `uart_tx`, `uart_rx` | UART 8N1, baud rate from `G_CLK_HZ` / `G_BAUD`; TX has valid/ready, RX samples mid-bit and flags framing errors |
| `spi_master`      | SPI master, mode 0, 8 bits MSB first, start/busy/done |
| `spi_slave`       | SPI slave: any mode, MSB or LSB first, any word width, optional tri-state MISO. Runs on the system clock (no SCLK-clocked logic, so no extra clock domain); needs `clk` at least 8 times SCLK |
| `i2c_master`      | I2C master: one command per byte (optional START, write or read a byte, optional STOP), so any transaction incl. repeated START; clock stretching; open-drain pins as `*_i` / `*_oe`. Single master, 7-bit addresses |
| `i2c_slave`       | I2C slave: 7-bit address, `addr_match` / `rx_data` / `tx_req` / `start_evt` / `stop_evt` byte interface, runs on the system clock (needs `clk` at least 8 times SCL), does not stretch |
| `axis_skid`       | AXI4-Stream register slice (skid buffer): registered data and ready, full throughput |
| `axi_lite_regs`   | AXI4-Lite slave with a register map (CONTROL, STATUS, SCRATCH, VERSION), byte strobes, SLVERR on read-only writes |
| `avalon_mm_regs`  | Avalon-MM slave with the same register map, byteenable, one wait state per access, `readdatavalid` |

**Testbench packages** (see [below](#testbench-utilities))

| Template            | Contents |
|---------------------|----------|
| `tb_util_pkg`       | UVVM-style utilities: `clock_generator` with duty cycle and enable, `gen_pulse`, `check_value` on every common type, `check_stable`, `await_value` / `await_change` / `await_stable` with timeouts, `tc_start`, `log` with verbosity, counted alerts with expected counts and stop limits, `random`, `report_final`; used by all BFMs |
| `sb_pkg`            | Generic scoreboard (VHDL-2008 generic package): queue of expected values per instance, `check_received` against the oldest, `check_empty` |

**Bus functional models** (VHDL packages, see [below](#bus-functional-models))

| Template            | Contents |
|---------------------|----------|
| `bfm_axis_pkg`      | AXI4-Stream master and slave: packets, `tlast`, source gaps, sink back-pressure |
| `bfm_avalon_st_pkg` | Avalon-ST source and sink: packets, `startofpacket` / `endofpacket`, gaps, back-pressure |
| `bfm_axilite_pkg`   | AXI4-Lite master: write, read, check; byte strobes, response check, delayed `bready` / `rready` |
| `bfm_avalon_mm_pkg` | Avalon-MM master: write, read, check; `waitrequest`, `readdatavalid`, byteenable |
| `bfm_uart_pkg`      | UART transmit, receive, expect: 5-8 data bits, parity, 1-2 stop bits, parity and framing error injection |
| `bfm_spi_pkg`       | SPI master and slave: modes 0-3, MSB or LSB first, 1-32 bits per word |
| `bfm_i2c_pkg`       | I2C master and slave: transmit, receive, check; repeated START, address NACK, slave clock stretching |

**Verification and project files**

| Template          | Contents |
|-------------------|----------|
| `testbench`       | Self-checking testbench on `tb_util_pkg`: `clock_generator`, reset by `gen_pulse`, numbered test cases, watchdog, `report_final` |
| `testbench_bfm`   | Testbench built on the BFMs for an AXI-Stream DUT: numbered test cases, source BFM in the sequencer, sink BFM in a checker process, final report |
| `project_mk`      | `project.mk` for the [mk build framework](https://github.com/Pcsf/makefile_project_template): `src/` + `tb/`, `make test` verdict on `TEST PASSED`, time limit, GHW waveforms |
| `vivado_build`    | Vivado non-project batch script: synth, place, route, reports, stops before the bitstream if setup timing fails |
| `xdc_constraints` | Vivado: clock, pins, false path on reset, CDC and I/O delay examples (Arty A7 pins as example) |
| `sdc_constraints` | SDC (Quartus and others): clock, reset, I/O delays |

`testbench` is written for the `entity_arch` template and `testbench_bfm` for
`axis_skid`. Rendered with default answers, each passes with its design out of
the box. They are starting points, so edit the port map for your own device
under test.

The sequencers (`fsm`, `uart_tx`, `uart_rx`, `spi_master`, `spi_slave`,
`i2c_master`, `i2c_slave`, `axi_lite_regs`, `avalon_mm_regs`, `axis_skid`)
are written in the two-process style of `two_process`: every flip-flop is a
field of one `reg_type` record, all logic is in `comb`, and `regs` only
clocks `rin` into `r`. Their ports stay flat, since they are leaf blocks
wired by signal name. Reset covers the control fields only; data registers
keep their value. An asynchronous pin (`rx`, `miso`, the SPI slave and I2C
lines) enters through a `sync_2ff` instance before it reaches the record,
so those five templates need `sync_2ff` in the project: creating one of
them offers to create it. The simpler blocks (counter, PWM, LFSR) and the
ones a tool must recognise (RAM, ROM, shift register, DSP, synchronizers)
keep the one-process form.

`project_mk` and `vivado_build` are project files, not VHDL. Use
`C-c t n`, then type the file name (`project.mk`, `build.tcl`).

**Documents** (Org mode, see [below](#system-engineering-documents))

| Template          | Contents |
|-------------------|----------|
| `doc_icd`         | Interface control document: port table read from the entity, clocks and resets, CDC list, register map with a side-effect entry per register, one table row per bit, bus timing, normal and illegal sequences, error causes, recovery after a software reboot, change control |
| `doc_srs`         | Requirements: one headline per shall-statement with its rationale; method, test, design element, ICD clause and result are properties of the headline |
| `doc_hdd`         | Design description: block diagram, file list, clocks and resets, CDC table, register record, FSM table, datapath, register interface, decisions, resource budget |
| `doc_vplan`       | Verification plan: levels, environment, one headline per test case with its requirement and result, contract monitors, mutation checks, coverage, exit criteria |
| `doc_rtm`         | Traceability matrix, generated from the requirement headlines of `doc_srs`; reverse trace of things without a requirement |
| `doc_test_report` | Test report: verdict, configuration under test, results generated from the test cases of `doc_vplan`, static results (timing, CDC, utilisation), hardware test, anomalies, deviations, sign-off |
| `doc_adr`         | Architecture decision record: requirement at stake, options with "do nothing" first, decision, consequences for ICD, design and tests |
| `doc_review`      | Design review record: checklist for requirements and ICD, reset and clocks, CDC, code, verification, implementation; findings with owner; verdict |
| `doc_release`     | Release note: version, commit, tool, changes, ICD changes and whether they break software, verification status, known issues, upgrade steps |

### Snippets (`snippets/`)

`libs`, `process_clk`, `process_comb`, `case`, `enum_state`, `record`,
`slv_array`, `generate_for`, `generate_if`, `inst_entity`, `function`,
`clog2`, `assert_check`, `attr_debug` (Vivado `mark_debug`), `tristate`,
`check_value` and `tc` (a numbered test case on `tb_util_pkg` that fails
until you write its check). For the documents: `doc_req` (a requirement
headline with its properties) and `doc_tc` (a test case headline).

## System engineering documents

The `doc_*` templates are Org files for the paperwork that keeps a block
honest: the contract with the software team, the requirements it is tested
against, and the records that show it was. They live in the repository next
to the VHDL, so they are diffed, reviewed and versioned with it.

New to interface contracts? Read
[doc/firmware-systems-engineering.md](doc/firmware-systems-engineering.md)
first: the method in five steps, the vocabulary (ICD clause, side effect,
tripwire monitor, bad weather) and tips for applying it.

`C-c t d` (`M-x vhdl-tpl-new-docs`) asks for the project root and the block
name, then for each remaining question once, and writes the set:

```
doc/<name>_icd.org      interface control document
doc/<name>_srs.org      requirements
doc/<name>_hdd.org      design description
doc/<name>_vplan.org    verification plan
doc/<name>_rtm.org      traceability matrix
doc/.vhdl-tpl           the answers, kept per block
```

Existing documents are never overwritten; run it again to add the missing
ones. `vhdl-tpl-doc-set` names the documents of the set. The other four
(`doc_adr`, `doc_review`, `doc_release`, `doc_test_report`) record an event,
so create them one at a time with `C-c t n` and a file name such as
`doc/uart_release.org` or `doc/uart_adr_002.org`: the block name comes from
the file name, and the answers kept in `doc/.vhdl-tpl` are proposed again,
so the documents of a block agree on its requirement prefix and version.
`C-c t` also works inside these Org files. Other new `.org` files are left
alone, since not every Org file is an FPGA document.

What the templates give you:

- **A skeleton, not an example.** Headings and empty tables, with the
  guidance for each section as Org comment lines (`# ...`), which are not
  exported. Nothing has to be cleaned out before writing. Filled-in sets
  are in [`examples/`](examples/): one for an imaginary block with a
  register map, and two for real templates (`debounce`, `i2c_master`) with
  the testbench, tripwire monitors and mutants that enforce every clause.
- **The port table follows the VHDL.** In the ICD it is a dynamic block read
  from `src/<name>.vhd`: name, direction, width and the comment of each
  port. A port of a record type declared in `src/<name>_pkg.vhd` is listed
  field by field, which is what a two-process block needs. After the entity
  changed, press `C-c C-c` on the `#+BEGIN: vhdl-ports` line. Correct a
  description in the VHDL comment, not in the table.
- **The matrix is generated.** A requirement is a headline in the SRS, and
  its verification method, test, design element, ICD clause, monitor and
  result are properties of that headline. The traceability matrix is a
  column view of those headlines, and the results table of the test report
  is a column view of the test case headlines in the plan: `C-c C-c` on the
  `#+BEGIN: columnview` line updates it. `C-c C-x C-c` in the SRS or the
  plan shows the same columns in place for editing.
- **Links, not section numbers.** The documents refer to each other with
  Org links to the `CUSTOM_ID` of a heading
  (`[[file:uart_icd.org::#recovery][...]]`), so adding a section breaks
  nothing. Every heading of a skeleton has an ID; give each register
  section and each requirement its own.
- **One table row per bit.** A register section has a short row per bit
  field and, under the table, a list entry for each field with a contract
  (auto-clear, write-1-to-clear, ignored while another bit is set), where
  the text can be as long as it needs.

The Org header (`#+AUTHOR`, `#+DATE`, `#+OPTIONS` with `^:nil` so that
`uart_tx` is not a subscript) is `partials/header.org`; override it from
your own directory to add a company or classification line.

Dynamic blocks need Org as shipped with Emacs; the column views were run
with Org 9.8 (Emacs 31) and are not tested on older versions.

## Testbench utilities

`tb_util_pkg` is one VHDL-2008 file that gives a testbench what UVVM's
`uvvm_util` gives it, without a library to build: create it once per project
with `C-c t n` (`C-c t b` does it for you), analyse it first, and every
testbench and BFM uses it. The names are UVVM's, so moving to UVVM later is
mostly a matter of `use` clauses; the one difference is that UVVM's
`check_value` takes the alert level before the message.

```vhdl
use work.tb_util_pkg.all;
...
constant C_SCOPE : string := "uart_tx_tb";
signal clk : std_logic := '0';
signal rst : std_logic := '0';
...
p_clk : process begin clock_generator(clk, 10 ns, 50); end process;

p_main : process
begin
  gen_pulse(rst, '1', clk, 4, "reset", C_SCOPE);        -- high for 4 clocks
  tc_start("TC-01", "a byte goes out LSB first", C_SCOPE);
  ...
  check_value(txd, '0', "start bit", C_SCOPE);
  await_value(busy, '0', 80 us, 100 us, "frame done", C_SCOPE);
  check_stable(txd, 8 us, "stop bit", C_SCOPE);

  tc_start("TC-02", "a write while busy is refused", C_SCOPE);
  increment_expected_alerts(ERROR, 1);                   -- the BFM will report one
  ...
  report_final(C_SCOPE);                                 -- TEST PASSED, or a failure
  std.env.stop;
end process;
```

What it does:

- **Clocks and pulses.** `clock_generator(clk, period, duty_cycle_pct)` runs
  forever in a process of its own; a second form takes an `ena` signal that
  stops the clock low. `gen_pulse` drives a `std_logic` or a vector for a
  time or a number of rising edges and restores the previous value.
  `wait_num_rising_edges`, `wait_num_falling_edges`.
- **Checks.** `check_value(actual, expected, msg)` for `std_logic`,
  `std_logic_vector`, `unsigned`, `signed`, `integer`, `boolean`, `time`
  and `string`, plus `check_value(condition, msg)`; `check_value_in_range`;
  `check_stable(signal, time, msg)`.
- **Waiting with a verdict.** `await_value(signal, expected, min, max, msg)`,
  `await_change`, `await_stable(signal, stable_for, timeout, msg)`: each
  waits, then reports a timeout, a too-early arrival, or a log line.
- **Alerts are counted, not fatal.** A failed check prints an `error:` line
  and the run goes on, so one run shows every failure. `report_final` prints
  the totals per level and `TEST PASSED` when each level has exactly the
  number of alerts announced with `increment_expected_alerts`; otherwise it
  prints `TEST FAILED` and stops with `severity failure`, so `ghdl -r` exits
  non-zero. `set_alert_stop_limit(ERROR, 1)` stops at the first error
  instead. A `FAILURE` alert always stops.
- **Test cases.** `tc_start("TC-03", "what it checks")` prints a header and
  tags every alert with `[TC-03]`; the final report lists the test cases
  that raised one.
- **Output.** Every line is `<time> <scope>: <message>` on the simulator's
  output, with no file and line noise. `set_log_verbosity(C_LOG_BFM)` also
  prints every passing check and BFM transaction; `log(C_LOG_HDR, ...)`
  for your own lines.
- **Random.** `set_random_seed`, `random(min, max)`, `random(length)`.

`sb_pkg` is a generic scoreboard for when the checker is not the process
that knows the expected values: one instance per stream, `add_expected` in
the sequencer, `check_received` where the data comes out, `check_empty`
before the final report. It is a VHDL-2008 generic package, which GHDL and
Questa take; it is a separate file so a simulator without that support
can leave it out.

```vhdl
package sb_byte_pkg is new work.sb_pkg
  generic map (t_element => std_logic_vector(7 downto 0));
use sb_byte_pkg.all;
...
shared variable sb : t_scoreboard;
```

With the mk build framework nothing else is needed: the package is a file in
`tb/`, listed first in `tb/.compile_order`, and `make test` reads `TEST PASSED`
from the transcript. There is no compile script and no library name.

## Bus functional models

The `bfm_*_pkg` templates are VHDL packages that drive and check a bus from a
testbench, so a test reads as a list of transactions instead of wiggling
signals. They need no UVVM: they log, check and count through `tb_util_pkg`
in the same style (config records, scope strings), so moving a testbench to
UVVM's `bitvis_vip_*` later is mostly a rename. Use `C-c t n` to create
`tb_util_pkg.vhd` and the BFMs you need, in your `tb/` directory, and
compile `tb_util_pkg` first.

```vhdl
use work.tb_util_pkg.all;
use work.bfm_axilite_pkg.all;
...
signal axi_m2s : t_axilite_m2s := C_AXILITE_M2S_INIT;   -- BFM drives
signal axi_s2m : t_axilite_s2m;                         -- DUT drives
...
tc_start("TC-01", "CONTROL reads back what was written", C_SCOPE);
axilite_write(x"00000000", x"DEADBEEF", "CONTROL", clk, axi_m2s, axi_s2m);
axilite_check(x"00000000", x"DEADBEEF", "CONTROL", clk, axi_m2s, axi_s2m);
axilite_write(x"00000004", x"00000001", "STATUS is read-only", clk, axi_m2s, axi_s2m,
              exp_resp => C_AXI_RESP_SLVERR);
...
report_final(C_SCOPE);            -- "TEST PASSED", or a failure that stops GHDL
```

How they work, common to all of them:

- **Two records per interface**, `t_xxx_m2s` (driven by the master or source)
  and `t_xxx_s2m` (driven by the slave or sink), so a BFM never drives a
  signal the DUT drives. Connect DUT ports to the record fields in the port
  map. Widths are constants at the top of each package: change them there.
- **Procedures take the clock as a signal**, drive right after a rising edge
  and sample at the rising edge, and block until the transaction is done. A
  DUT between a source and a sink needs them in two processes (see
  `testbench_bfm`).
- **A config record per BFM** holds the knobs: timeouts, source gaps, sink
  back-pressure, delayed `bready` / `rready`, UART frame format, SPI mode.
- **Errors are counted, not fatal.** A timeout or mismatch raises an alert
  and the test continues; `report_final` prints `TEST PASSED` or stops the
  simulation with `severity failure`.
- **What is not modelled:** AXI-Stream `tkeep` / `tstrb` / `tid` / `tdest` /
  `tuser`, Avalon-ST `empty` / `channel` / `error`, pipelined or burst
  Avalon-MM and AXI4-Lite outstanding transactions. Add fields to the records
  and procedures as you need them; the packages are short on purpose. The I2C
  BFM has no 10-bit addressing and no arbitration.

## Customising

| Variable                       | Default      | Meaning |
|--------------------------------|--------------|---------|
| `vhdl-tpl-author`              | `user-full-name` | Value of `{{author}}` in file headers |
| `vhdl-tpl-date-format`         | `"%Y-%m-%d"` | Format of `{{date}}` |
| `vhdl-tpl-default-template`    | `"entity_arch"` | Proposed for a plain `.vhd` file |
| `vhdl-tpl-user-directory`      | `nil`        | Your own templates, see below |
| `vhdl-tpl-constraint-templates`| `t`          | Fill new `.xdc` and `.sdc` files |
| `vhdl-tpl-doc-set`             | ICD, SRS, HDD, plan, matrix | Documents written by `C-c t d` |
| `vhdl-tpl-key-prefix`          | `"C-c t"`    | Key prefix of `vhdl-tpl-mode` |

### Your own templates

Point `vhdl-tpl-user-directory` at a directory with the same layout as this
repository (`templates/`, `snippets/`, `partials/`, all optional):

```
~/.emacs.d/vhdl-tpl/
├── partials/header.vhd      # replaces the bundled file header (licence, company, ...)
├── partials/header.org      # same for the Org keywords of the document templates
├── templates/entity_arch.vhd    # overrides the bundled template of that name
└── templates/axi_lite_slave.vhd # a new template, shows up in the list
```

A template is the file you want, with a few markers:

| Marker              | Meaning |
|---------------------|---------|
| `{{name}}`          | Ask for `name` once and reuse it everywhere |
| `{{name\|default}}` | Same with a default. The default may use `$file`, `$stem`, `$author`, ... and earlier answers such as `$entity` |
| `{{_}}`             | Where point ends up |
| `{{>header.vhd}}`   | Include `partials/header.vhd` |
| `{{!text}}`         | A whole line that is a description for the chooser; it is not inserted |
| `{{?name: text}}`   | A whole line giving the question asked for `name`, instead of the bare name; not inserted |
| `{{+other}}`        | A whole line naming the templates this one needs next to it (space separated); not inserted |

Built-in variables (never asked): `filename` (`foo_tb.vhd`), `file`
(`foo_tb`), `stem` (`foo`, without `_tb`, `_pkg`, `_top` or a `tb_` prefix; for an Org file,
without the document suffix, so `uart_icd.org` gives `uart`),
`date`, `year`, `author`, `email`.

Answers are inserted as typed and are never expanded a second time.
Single braces such as `{ PACKAGE_PIN ... }` in XDC files are literal.

## FPGA notes

- **VHDL-2008.** The templates use `process (all)` and conditional signal
  assignments. In Vivado, set the file type of the sources to *VHDL 2008*. In Quartus, use `set_global_assignment -name VHDL_INPUT_VERSION
  VHDL_2008`. For a VHDL-93 tool, list the sensitivity lists by hand.
- **Reset.** The templates use a synchronous, active-high `rst`. It maps well
  to FPGA fabric and keeps RAMs inferable. Bring an external asynchronous
  button in through `reset_sync`, as `top_level` does. For asynchronous reset
  in the two-process style, move the reset to the `regs` process.
- **Clock domain crossings.** Use `sync_2ff` for single-bit levels only, and
  only when they change slowly against the destination clock; `level_sync`
  covers the other clock ratios. For buses use a Gray-coded async FIFO or a
  handshake. Constrain the crossing in the XDC/SDC file (`set_false_path`,
  `set_max_delay -datapath_only`, or `set_clock_groups -asynchronous`).
- **Vendor attributes.** Every synchronizer chain carries both `async_reg`
  (Xilinx) and `SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS` (Intel).
  The protocol blocks get theirs from the `sync_2ff` cell they instantiate,
  whose chain has no reset, so a constraint can name the cell.
  `ram_style` and `mark_debug` are Xilinx; their Intel equivalents are in
  comments next to them.

### Simulating with GHDL

```sh
mkdir -p work
ghdl -a --std=08 --workdir=work tb_util_pkg.vhd entity_arch.vhd entity_arch_tb.vhd
ghdl -e --std=08 --workdir=work entity_arch_tb
ghdl -r --std=08 --workdir=work entity_arch_tb --wave=tb.ghw   # then: gtkwave tb.ghw
```

For a whole project use the mk build framework: `C-c t b` writes its
`project.mk`, or start one from the `project_mk` template. See
[Two-process blocks, test first](#two-process-blocks-test-first).

The testbenches print `TEST PASSED`. After a failed check they go on, and
`report_final` stops with `severity failure`, so `ghdl -r` exits non-zero
and works in CI.

## Tests

```sh
make test     # Elisp tests (ERT): engine, auto-insert, chooser, key bindings, indentation,
              # Org documents (links, generated tables, port table), examples
make sim      # render every template with its defaults, then GHDL
              # analyse, elaborate and simulate them (needs ghdl)
make tdd      # C-c t b bundle on the mk framework: RED on the skeleton,
              # GREEN after one line of comb (clones mk, needs git)
make examples # the worked examples: each testbench passes and every
              # mutant of the design in tb/mutants.txt is caught
make check    # all four
```

`make sim` runs ten testbenches, plus four runs that must fail and thirteen
planted faults that must be caught:

- `entity_arch_tb`: the rendered `testbench` template against `entity_arch`.
- `two_process_tb`: the rendered `two_process_tb` template against `two_process`.
- `axis_skid_tb`: the rendered `testbench_bfm` template against `axis_skid`.
- `test/tb_util.vhd`: `tb_util_pkg` and `sb_pkg` themselves: a 25 % clock
  and a clock with enable, `gen_pulse` timing, every `await_*` against a
  side process with known edge times, `check_stable`, planted errors and
  warnings announced with `increment_expected_alerts`, `random`, and the
  scoreboard with a planted mismatch and an unexpected value.
- `test/tb_util_fail.vhd`, four times: an unexpected error, the alert stop
  limit, a `FAILURE` alert, an unexpected warning. Each must exit non-zero,
  print `TEST FAILED` and never reach the line after the stop.
- `test/tb_bfm.vhd`: every BFM against a design or model it did not write.
  AXI-Stream and Avalon-ST through `axis_skid` (gaps, back-pressure,
  single-beat packets), AXI4-Lite against `axi_lite_regs`, Avalon-MM against
  `avalon_mm_regs`, UART against `uart_rx` and `uart_tx` plus BFM to BFM for
  7E1, 8O2, 5N1 and injected parity and framing errors, SPI slave against
  `spi_master`, and the SPI master in all four modes and five word formats
  against a separately written reference slave and against the slave BFM.
  The `spi_slave` template runs against the master BFM in the same 20
  mode / word format combinations: two normal frames, a frame one clock short
  (no `rx_valid`), a frame one clock long (first bits delivered once), and a
  normal frame again.
- `test/tb_i2c.vhd`: four bus pairings. `i2c_master` against the slave BFM
  (write, read, write then read with a repeated START, address NACK, a slave
  that stretches SCL), the master BFM against `i2c_slave` on a register file
  (pointer byte, write, read back, wrong address, START and STOP counts),
  `i2c_master` against `i2c_slave`, and master BFM against slave BFM. The bus
  is modelled open-drain with a weak pull-up, and a monitor proves that the
  stretching slave really held SCL low.
- `test/tb_functional.vhd`: counter, sync FIFO (including a write to a full
  and a read from an empty FIFO), two-process module, edge detector, both
  synchronizers.
- `test/tb_functional_ip.vhd`: debounce (glitches at several phases),
  pulse_sync, fifo_async (two unrelated clocks, 40 words through a 4-deep
  FIFO), PWM, LFSR period, shift register, ROM, MAC, UART loopback, UART
  receiver against +-3 % baud rate error, SPI loopback, AXI-Stream under
  back-pressure, AXI-Lite (byte strobes, held read data, SLVERR), and
  bus_sync_handshake in both directions between unrelated clocks (30 words
  each, the source changes its data while a transfer is in flight).
- `test/tb_level_sync.vhd`: level_sync in both polarities at three clock
  ratios (source 18 times faster, 18 times slower, nearly equal): pulses
  from 1 to 300 source cycles, a burst that ignores `src_busy`, and the
  source reset with the input held active.
- `test/tb_cdc_stress.vhd`: fifo_async and bus_sync_handshake together at
  ten clock ratios, from equal clocks to 1:116 in both directions, with
  random stalls on both sides: 4000 words through the FIFO and 500 through
  the handshake per ratio, each word once and in order, and the FIFO must
  run full or empty. Each is then reset six times with words inside (the
  handshake 0 to 5 dst_clk after a word was accepted), the two resets
  asserted and released in both orders, with a word offered during the
  reset: the FIFO must report full, `dst_data` may change only together
  with `dst_valid`, the offered word and the old words must not arrive,
  and the next words must. Timing checks hold each flag and
  each handshake step to the delay of two synchronizer flops, because a
  one-flop synchronizer moves the same data and no data check sees it.
  `test/cdc_mutants.txt` lists thirteen faults (a FIFO that never reports
  full, an empty flag one read late, a source that does not wait for the
  acknowledge, a destination that reads the live word, a destination that
  loads a word during reset, a source that reports ready during reset, a
  one-flop synchronizer in each of the four crossings, and a FIFO that in
  reset reports not full, reports not empty, or keeps its write pointer);
  `test/run-cdc-mutants.sh` plants each one and the testbench must fail.
  Simulation still cannot show metastability or timing: that needs the
  constraints and the vendor's timing and CDC reports.

The checks were validated by breaking the templates on purpose (wrong bit
order, off-by-one counters, dropped skid register, ...) and confirming that
the testbenches fail.

What simulation cannot show: metastability behaviour, timing, and how a
vendor tool maps the code. The CDC templates are functionally verified, but
you still need the constraints and a CDC report (`report_cdc` in Vivado).
`vivado_build` was syntax-checked but not run in Vivado.

### CI

To run the same checks on GitHub, save this as `.github/workflows/ci.yml`:

```yaml
name: CI
on: [push, pull_request]
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: sudo apt-get update && sudo apt-get install -y --no-install-recommends emacs-nox ghdl
      - run: make check
```

## Layout

```
vhdl-tpl.el     the whole engine (one file)
templates/      whole-file templates (VHDL, constraints, scripts, Org documents)
snippets/       fragments
partials/       shared pieces (file headers, Org keywords)
examples/       the documents filled in: an imaginary block, and two real
                templates with testbench, monitors and mutants
doc/            background on the method behind the document templates
test/           ERT tests, render script, functional testbenches
Makefile        make check
```
