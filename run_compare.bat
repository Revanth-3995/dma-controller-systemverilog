@echo off
iverilog -g2012 -o compare_sim.out -I ./rtl -I ./tb tb/tb_dma_vs_cpu.sv rtl/dma_top.sv rtl/dma_arbiter.sv rtl/dma_channel.sv rtl/main_ram.sv rtl/io_rom.sv
vvp compare_sim.out > compare.log
type compare.log
del compare_sim.out
