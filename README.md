# DMA Controller Project

## Overview
This project implements a sophisticated dual-channel Direct Memory Access (DMA) controller in SystemVerilog. The architecture is designed to offload data transfer tasks from a host CPU, greatly accelerating memory copies while keeping CPU buses active. It supports multiple channels, dynamic arbitration policies, and varying transfer modes (Burst and Cycle Stealing).

To complement the hardware design, the project includes an interactive, web-based simulation replay dashboard built using Python. This visually animates DMA transactions from the SystemVerilog simulation waveform/logs onto memory grids.

## Project Structure

```
DMA/
│
├── dma_top.sv
├── dma_channel.sv
├── dma_arbiter.sv
├── main_ram.sv
├── io_rom.sv
│
├── tb_multi_channel.sv
├── tb_dma_vs_cpu.sv
├── tb_dma_compare.sv
│
├── generate_dashboard.py
├── run_sim.bat
├── run_compare.bat
│
├── sim_log.csv
├── dashboard.html
│
└── README.md
```


## Features
- **Concurrent Multi-Channel Transfers**: Channels 0 and 1 with independent parameters.
- **Dual Operating Modes**:
  - **Burst Mode**: Fast, continuous data transfer holding the bus until completion.
  - **Cycle Steal Mode**: Byte-by-byte transfer interleaved with CPU access.
- **Dynamic Arbitration**: Supports Fixed Priority (CH0 > CH1) and Round-Robin policies.
- **Visual Dashboard**: Python script parses validation logs to render animated HTML visualizations.

## Requirements
To compile the hardware, run the simulations, and view the outputs, you will need:
- **Hardware Simulation**: [Icarus Verilog (`iverilog`)](https://steveicarus.github.io/iverilog/) and `vvp`.
- **Waveform Viewer**: [GTKWave](https://gtkwave.sourceforge.net/) to view the generated `.vcd` files.
- **Dashboard UI**: Python 3.x (no external dependencies required, built with standard libraries).

## How to Run

### 1. Multi-Channel Simulation & Dashboard
To run the primary simulation that tests dual channels (Burst & Cycle Steal) and generates the Visual Dashboard:

**Windows Command Prompt:**
```cmd
> run_sim.bat
```
*(If on Linux/Mac, you can run the equivalent commands inside the batch script manually).*

This script will:
- Compile the SystemVerilog files.
- Run the simulation (`tb_multi_channel.sv`) and generate a `dump_multi.vcd` file.
- Produce a transaction log `sim_log.csv`.
- Run `generate_dashboard.py` to create `dashboard.html`.
- Automatically open the interactive dashboard in your default web browser.

### 2. DMA vs CPU Performance Comparison
To run the performance benchmark pitting a simulated CPU loop against the DMA Controller:

**Windows Command Prompt:**
```cmd
> run_compare.bat
```
This script compiles `tb_dma_vs_cpu.sv` and prints a time execution comparison log into `compare.log` and onto the console.

## Viewing Output in VCD
After running any of the functional tests, a `.vcd` file is generated (e.g., `dump_multi.vcd` or `dump.vcd`). 

Follow these steps to observe the waveform traces:

1. Open GTKWave with your target file. For example:
   ```cmd
   > gtkwave dump_multi.vcd
   ```

2. In the signal hierarchy pane (left), expand your testbench module (`tb_multi_channel` or `tb_dma_compare`) and select the `DUT` (Device Under Test) or specific `CH0`/`CH1` and `RAM` instances.

3. **Required Waveforms to Observe**: Add the following critical signals to your trace window to verify DMA functionality:
   - `clk`: Master system clock.
   - `start`: Trigger signal asserting DMA operation initiation.
   - `hrq`: Hold Request. Asserted by the DMA to request system bus control.
   - `hlda`: Hold Acknowledge. Asserted by the CPU granting the DMA bus control.
   - `ram_we`: RAM Write Enable. Pulses high during memory writes.
   - `rom_addr`: Active source memory address for the current cycle. 
   - `ram_addr`: Target destination address in Main RAM.
   - `ram_data`: Active payload data being pushed to the destination register.
   - `done` (or `status` bits): Indicates completion of the assigned data transfer payload.

Tracking these signals sequentially validates the complete Request → Grant → Transfer → Release transaction lifecycle.


## Author

Revanth Vishnu Reddy C B  
ADLD / Digital Systems Project