@echo off
echo Compiling Multi-Channel DMA Project...
iverilog -g2012 -o sim_multi.out -I rtl tb/tb_multi_channel.sv rtl/dma_top.sv rtl/dma_arbiter.sv rtl/dma_channel.sv rtl/io_rom.sv rtl/main_ram.sv

if %errorlevel% neq 0 (
    echo Compilation Failed!
    pause
    exit /b %errorlevel%
)

echo Compilation Successful. Running Simulation...
vvp sim_multi.out

echo Generating Dashboard...
python generate_dashboard.py

echo Opening Dashboard...
start dashboard.html

echo Done.
pause
