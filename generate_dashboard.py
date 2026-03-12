import csv
import sys
import os
import json

LOG_FILE = "sim_log.csv"
HTML_FILE = "dashboard.html"

def generate_html(data):
    # Prepare Data for JS
    events_json = json.dumps(data)
    
    # Calculate stats
    writes = [r for r in data if r['Event'] == 'WRITE']
    total_bytes = len(writes)
    
    html = f"""
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>DMA Replay Studio</title>
    <link href="https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400;700&family=Inter:wght@400;600&display=swap" rel="stylesheet">
    <script src="https://cdn.tailwindcss.com"></script>
    <style>
        body {{ font-family: 'Inter', sans-serif; background: #0f172a; color: #e2e8f0; }}
        .mono {{ font-family: 'JetBrains Mono', monospace; }}
        .mem-grid {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 4px; }}
        .mem-cell {{ 
            background: #1e293b; border: 1px solid #334155; 
            aspect-ratio: 1; display: flex; flex-direction: column;
            align-items: center; justify-content: center;
            border-radius: 4px; transition: all 0.3s ease;
        }}
        /* PULSE ANIMATIONS */
        @keyframes pulse-read-ch0 {{
            0% {{ box-shadow: 0 0 0 0 rgba(79, 70, 229, 0.7); border-color: #4f46e5; transform: scale(1); }}
            50% {{ box-shadow: 0 0 0 10px rgba(79, 70, 229, 0); transform: scale(1.1); border-color: #818cf8; }}
            100% {{ box-shadow: 0 0 0 0 rgba(79, 70, 229, 0); transform: scale(1); border-color: #334155; }}
        }}
        @keyframes pulse-read-ch1 {{
             0% {{ box-shadow: 0 0 0 0 rgba(219, 39, 119, 0.7); border-color: #db2777; transform: scale(1); }}
            50% {{ box-shadow: 0 0 0 10px rgba(219, 39, 119, 0); transform: scale(1.1); border-color: #f472b6; }}
            100% {{ box-shadow: 0 0 0 0 rgba(219, 39, 119, 0); transform: scale(1); border-color: #334155; }}
        }}
        @keyframes pulse-write {{
             0% {{ background: #1e293b; }}
            50% {{ background: #22c55e; color: black; }} /* Green flash */
            100% {{ background: #1e293b; }}
        }}

        .anim-read-ch0 {{ animation: pulse-read-ch0 0.8s ease-out; }}
        .anim-read-ch1 {{ animation: pulse-read-ch1 0.8s ease-out; }}
        .anim-write {{ animation: pulse-write 0.5s ease-out; }}

        /* Status Box Coloring */
        .status-idle {{ border-left: 4px solid #64748b; }}
        .status-ch0 {{ border-left: 4px solid #4f46e5; background: rgba(79, 70, 229, 0.1); }}
        .status-ch1 {{ border-left: 4px solid #db2777; background: rgba(219, 39, 119, 0.1); }}
        .status-irq {{ border-left: 4px solid #FBBF24; background: rgba(251, 191, 36, 0.1); color: #FBBF24 !important; }}
        .addr-label {{ font-size: 0.6rem; color: #64748b; margin-bottom: 2px; }}
        .data-val {{ font-size: 0.9rem; font-weight: bold; color: #f8fafc; }}
        
        /* Custom Scrollbar */
        ::-webkit-scrollbar {{ width: 8px; }}
        ::-webkit-scrollbar-track {{ background: #0f172a; }}
        ::-webkit-scrollbar-thumb {{ background: #334155; border-radius: 4px; }}
        ::-webkit-scrollbar-thumb:hover {{ background: #475569; }}
    </style>
</head>
<body class="h-screen flex flex-col overflow-hidden">

    <!-- Header -->
    <header class="bg-gray-900 border-b border-gray-800 p-4 flex justify-between items-center">
        <div>
            <h1 class="text-xl font-bold text-white flex items-center gap-2">
                <span class="w-3 h-3 rounded-full bg-green-500"></span>
                DMA Replay Studio
            </h1>
            <p class="text-xs text-gray-500">Interactive Simulation Visualizer</p>
        </div>
        <div class="flex gap-4 text-sm">
             <div class="flex items-center gap-2">
                <span class="w-3 h-3 bg-indigo-600 rounded"></span> CH0
             </div>
             <div class="flex items-center gap-2">
                <span class="w-3 h-3 bg-pink-600 rounded"></span> CH1
             </div>
        </div>
    </header>

    <!-- Main Content -->
    <main class="flex-1 flex overflow-hidden">
        
        <!-- Left: Visualization -->
        <div class="flex-1 p-6 overflow-y-auto">
            
            <!-- Controls -->
            <div class="bg-gray-800 rounded-lg p-4 mb-6 border border-gray-700 flex items-center gap-4 sticky top-0 z-10 shadow-lg" style="background: rgba(31, 41, 55, 0.95); backdrop-filter: blur(4px);">
                <button onclick="togglePlay()" id="playBtn" class="bg-green-600 hover:bg-green-500 text-white px-4 py-2 rounded font-bold min-w-[80px]">PLAY</button>
                <button onclick="reset()" class="bg-gray-600 hover:bg-gray-500 text-white px-4 py-2 rounded">RESET</button>
                
                <div class="flex-1 mx-4">
                    <input type="range" id="progress" min="0" max="{len(data)-1}" value="0" class="w-full h-2 bg-gray-600 rounded-lg appearance-none cursor-pointer accent-blue-500" oninput="jumpTo(this.value)">
                    <div class="flex justify-between text-xs text-gray-400 mt-1">
                        <span>Time: <span id="timeDisplay">0</span>ns</span>
                        <span>Event: <span id="stepDisplay">0</span> / {len(data)}</span>
                    </div>
                </div>

                <select id="speed" class="bg-gray-700 text-white border border-gray-600 rounded p-2 text-sm">
                    <option value="1000">Slow (1s)</option>
                    <option value="500">Medium (500ms)</option>
                    <option value="100" selected>Fast (100ms)</option>
                    <option value="10">Turbo (10ms)</option>
                </select>
            </div>

            <!-- Memory Maps -->
            <div class="grid grid-cols-3 gap-6">
                <!-- RAM0 -->
                <div class="bg-gray-800 rounded-lg p-4 border border-gray-700">
                    <h3 class="text-gray-400 text-sm font-bold mb-3">RAM 0 (Source)</h3>
                    <div class="mem-grid" id="grid_ram0">
                        <!-- Generated by JS -->
                    </div>
                    <div class="mt-2 text-xs text-gray-500 text-center">Addr: 0x00 - 0x0F</div>
                </div>

                <!-- RAM1 -->
                <div class="bg-gray-800 rounded-lg p-4 border border-gray-700">
                    <h3 class="text-gray-400 text-sm font-bold mb-3">RAM 1 (Dest)</h3>
                    <div class="mem-grid" id="grid_ram1">
                         <!-- Generated by JS -->
                    </div>
                    <div class="mt-2 text-xs text-gray-500 text-center">Addr: 0x10 - 0x1F</div>
                </div>

                <!-- ROM -->
                <div class="bg-gray-800 rounded-lg p-4 border border-gray-700 opacity-75">
                    <h3 class="text-gray-400 text-sm font-bold mb-3">ROM</h3>
                    <div class="mem-grid" id="grid_rom">
                         <!-- Generated by JS -->
                    </div>
                    <div class="mt-2 text-xs text-gray-500 text-center">Addr: 0x20 - 0x2F</div>
                </div>
            </div>

            <!-- Status Box -->
            <div class="mt-6 bg-gray-800 p-4 rounded-lg border border-gray-700 transition-all duration-300 status-idle" id="statusBox">
                <h3 class="text-gray-400 text-sm font-bold mb-2">Current Operation</h3>
                <div class="mono text-2xl text-white" id="statusText">Ready</div>
            </div>

        </div>

        <!-- Right: Log -->
        <div class="w-80 bg-gray-900 border-l border-gray-800 flex flex-col">
            <div class="p-4 border-b border-gray-800 font-bold text-gray-400 uppercase text-xs">Event Log</div>
            <div class="flex-1 overflow-y-auto p-0" id="logContainer">
                <table class="w-full text-left text-sm">
                    <tbody id="logTable">
                        <!-- JS Injected -->
                    </tbody>
                </table>
            </div>
        </div>

    </main>

    <script>
        const EVENTS = {events_json};
        let currentStep = -1;
        let isPlaying = false;
        let timer = null;

        // Init Grid with Initial Patterns
        function initGrid(id, startAddr, endAddr, patternType) {{
            const container = document.getElementById(id);
            container.innerHTML = '';
            for(let i=startAddr; i<=endAddr; i++) {{
                const hexAddr = '0x' + i.toString(16).toUpperCase().padStart(2,'0');
                const relIdx = i - startAddr;
                let initVal = "--";
                
                // Pre-fill Memory Patterns
                if (patternType === 'INC') {{ // RAM0: 0, 1, 2...
                    initVal = '0x' + relIdx.toString(16).toUpperCase().padStart(2,'0');
                }} else if (patternType === 'ZERO') {{ // RAM1: 00
                    initVal = '0x00';
                }} else if (patternType === 'ROM') {{ // ROM Data from io_rom.sv
                     const romData = [0xA0, 0xB1, 0xC2, 0xD3, 0xE4, 0xF5, 0x06, 0x17, 0x28, 0x39, 0x4A, 0x5B, 0x6C, 0x7D, 0x8E, 0x9F];
                     if (relIdx < romData.length) {{
                         initVal = '0x' + romData[relIdx].toString(16).toUpperCase().padStart(2,'0');
                     }}
                }}
                
                const div = document.createElement('div');
                div.className = 'mem-cell';
                div.id = 'cell_' + hexAddr;
                div.innerHTML = `<div class="addr-label">${{hexAddr}}</div><div class="data-val">${{initVal}}</div>`;
                container.appendChild(div);
            }}
        }}

        initGrid('grid_ram0', 0x00, 0x0F, 'INC');  // RAM0 initialized to Incremental
        initGrid('grid_ram1', 0x10, 0x1F, 'ZERO'); // RAM1 initialized to Zeros
        initGrid('grid_rom', 0x20, 0x2F, 'ROM');   // ROM initialized to Fixed Data

        // Populate Log
        const logTable = document.getElementById('logTable');
        EVENTS.forEach((evt, idx) => {{
            const row = document.createElement('tr');
            row.id = 'log_row_' + idx;
            row.className = 'border-b border-gray-800 hover:bg-gray-800 transition-colors cursor-pointer';
            row.onclick = () => jumpTo(idx);
            
            let badge = '';
            if(evt.Channel === 'CH0') badge = '<span class="text-xs font-bold text-indigo-400">CH0</span>';
            if(evt.Channel === 'CH1') badge = '<span class="text-xs font-bold text-pink-400">CH1</span>';
            if(evt.Event === 'INTERRUPT') badge = '<span class="text-xs font-bold text-green-400">IRQ</span>';
            
            let desc = '';
            if (evt.Event === 'WRITE') desc = `WR ${{evt.Address}} &larr; ${{evt.Data}}`;
            else if (evt.Event === 'READ') desc = `RD ${{evt.Address}} &rarr; BUS`;
            else desc = 'Interrupt';

            row.innerHTML = `
                <td class="p-3">
                    <div class="flex justify-between items-center mb-1">
                        <span class="text-xs text-gray-500 mono">${{evt.Time}}ns</span>
                        ${{badge}}
                    </div>
                    <div class="text-xs text-gray-300 mono">${{desc}}</div>
                </td>
            `;
            logTable.appendChild(row);
        }});

        function updateUI(step) {{
            if(step < 0 || step >= EVENTS.length) return;
            
            const evt = EVENTS[step];
            
            // Update time
            document.getElementById('timeDisplay').textContent = evt.Time;
            document.getElementById('stepDisplay').textContent = step + 1;
            document.getElementById('progress').value = step;

            // Highlight Log
            document.querySelectorAll('tr').forEach(r => r.classList.remove('bg-gray-700'));
            const logRow = document.getElementById('log_row_' + step);
            if(logRow) {{
                logRow.classList.add('bg-gray-700');
                logRow.scrollIntoView({{ behavior: 'smooth', block: 'nearest' }});
            }}
            
            // Status Text and Box Style
            const status = document.getElementById('statusText');
            const statusBox = document.getElementById('statusBox');
            
            // Reset Styles
            statusBox.className = "mt-6 bg-gray-800 p-4 rounded-lg border border-gray-700 transition-all duration-300";
            document.querySelectorAll('.mem-cell').forEach(c => {{
                c.classList.remove('anim-read-ch0', 'anim-read-ch1', 'anim-write');
                // Don't remove data values
            }});

            // Logic Switch
            if(evt.Event === 'READ') {{
                // READ OPERATION (Source) -> BLUE PULSE
                status.textContent = `${{evt.Channel}} READING from ${{evt.Address}}`;
                status.style.color = evt.Channel === 'CH0' ? '#818cf8' : '#f472b6'; // Text Color matches CH
                statusBox.classList.add(evt.Channel === 'CH0' ? 'status-ch0' : 'status-ch1'); // Border matches CH
                
                let addrInt = parseInt(evt.Address, 16);
                let normAddr = '0x' + addrInt.toString(16).toUpperCase().padStart(2,'0');
                const cell = document.getElementById('cell_' + normAddr);
                if(cell) {{
                    cell.classList.add(evt.Channel === 'CH0' ? 'anim-read-ch0' : 'anim-read-ch1');
                }}

            }} else if (evt.Event === 'WRITE') {{
                // WRITE OPERATION (Dest) -> GREEN FLASH
                status.textContent = `${{evt.Channel}} WRITING ${{evt.Data}} to ${{evt.Address}}`;
                status.style.color = '#4ade80'; // Green Text
                statusBox.classList.add(evt.Channel === 'CH0' ? 'status-ch0' : 'status-ch1');
                
                let addrInt = parseInt(evt.Address, 16);
                let normAddr = '0x' + addrInt.toString(16).toUpperCase().padStart(2,'0');
                const cell = document.getElementById('cell_' + normAddr);
                if(cell) {{
                    cell.querySelector('.data-val').textContent = evt.Data; // Update Value
                    cell.classList.add('anim-write'); // Flash Green
                }}

            }} else if (evt.Event === 'INTERRUPT') {{
                // INTERRUPT -> YELLOW
                status.textContent = "CPU Interrupt Triggered!";
                status.style.color = '#FBBF24';
                statusBox.classList.add('status-irq');
            }}
        }}

        function step() {{
            if(currentStep < EVENTS.length - 1) {{
                currentStep++;
                updateUI(currentStep);
            }} else {{
                togglePlay(); // Stop at end
            }}
        }}

        function togglePlay() {{
            const btn = document.getElementById('playBtn');
            if(isPlaying) {{
                clearInterval(timer);
                isPlaying = false;
                btn.textContent = "PLAY";
                btn.classList.add('bg-green-600');
                btn.classList.remove('bg-red-600');
            }} else {{
                isPlaying = true;
                btn.textContent = "PAUSE";
                btn.classList.remove('bg-green-600');
                btn.classList.add('bg-red-600');
                const speed = document.getElementById('speed').value;
                timer = setInterval(step, speed);
            }}
        }}
        
        function jumpTo(val) {{
             // 1. Reset Visuals (Hard Reset needed to clear pulses)
             document.querySelectorAll('.mem-cell').forEach(c => c.classList.remove('anim-read-ch0', 'anim-read-ch1', 'anim-write'));
             
             // 2. Replay Data State (Writes only)
             // Reset Grid Data first
             initGrid('grid_ram0', 0x00, 0x0F, 'INC');
             initGrid('grid_ram1', 0x10, 0x1F, 'ZERO');
             initGrid('grid_rom', 0x20, 0x2F, 'ROM');

             // Apply all writes up to val
             for(let i=0; i<=val; i++) {{
                const evt = EVENTS[i];
                if(evt.Event === 'WRITE') {{
                    let addrInt = parseInt(evt.Address, 16);
                    let normAddr = '0x' + addrInt.toString(16).toUpperCase().padStart(2,'0');
                    const cell = document.getElementById('cell_' + normAddr);
                    if(cell) cell.querySelector('.data-val').textContent = evt.Data;
                }}
             }}
            
             currentStep = parseInt(val);
             updateUI(currentStep);
             
             if(isPlaying) togglePlay(); 
        }}

        function reset() {{
            if(isPlaying) togglePlay();
            currentStep = -1;
            
             // Hard Reset Data
             initGrid('grid_ram0', 0x00, 0x0F, 'INC');
             initGrid('grid_ram1', 0x10, 0x1F, 'ZERO');
             initGrid('grid_rom', 0x20, 0x2F, 'ROM');
             
            document.querySelectorAll('.mem-cell').forEach(c => c.classList.remove('anim-read-ch0', 'anim-read-ch1', 'anim-write'));
            document.getElementById('timeDisplay').textContent = "0";
            document.getElementById('stepDisplay').textContent = "0";
            document.getElementById('statusText').textContent = "Ready";
            document.getElementById('statusBox').className = "mt-6 bg-gray-800 p-4 rounded-lg border border-gray-700 transition-all duration-300 status-idle";
            document.querySelectorAll('tr').forEach(r => r.classList.remove('bg-gray-700'));
        }}

    </script>
</body>
</html>
    """
    
    with open(HTML_FILE, 'w') as f:
        f.write(html)
    print(f"Replay Dashboard Generated: {os.path.abspath(HTML_FILE)}")

def get_region_name(addr_str):
    try:
        addr = int(addr_str, 16)
        if 0x00 <= addr <= 0x0F: return "RAM0 (Source)"
        if 0x10 <= addr <= 0x1F: return "RAM1 (Dest)"
        if 0x20 <= addr <= 0x2F: return "ROM (Code)"
        return "UNKNOWN"
    except:
        return "?"

def print_terminal_summary(data):
    print("\n" + "="*80)
    print(f"{'DMA TRANSACTION LOG':^80}")
    print("="*80)
    print(f"{'TIME(ns)':<12} | {'CH':<4} | {'ADDR':<6} | {'DATA':<6} | {'EVENT':<10} | {'TARGET REGION':<15}")
    print("-" * 80)
    
    for row in data:
        time = row['Time']
        ch = row.get('Channel', '-')
        addr = row['Address']
        data_val = row['Data']
        evt = row['Event']
        
        region = ""
        if evt == "WRITE":
            region = get_region_name(addr)
        elif evt == "READ":
            region = get_region_name(addr)
            
        print(f"{time:<12} | {ch:<4} | {addr:<6} | {data_val:<6} | {evt:<10} | {region:<15}")
    
    print("-" * 80)
    print("Summary:")
    writes = [r for r in data if r['Event'] == 'WRITE']
    reads  = [r for r in data if r['Event'] == 'READ']
    ch0_ops = sum(1 for r in data if r.get('Channel') == 'CH0')
    ch1_ops = sum(1 for r in data if r.get('Channel') == 'CH1')
    
    print(f"Total Transfers: {len(writes)} Writes, {len(reads)} Reads")
    print(f"  - Channel 0: {ch0_ops} Operations")
    print(f"  - Channel 1: {ch1_ops} Operations")
    print("="*80 + "\n")

def main():
    if not os.path.exists(LOG_FILE):
        print("Log file not found.")
        return
    
    data = []
    with open(LOG_FILE, 'r') as f:
        reader = csv.DictReader(f)
        for row in reader:
            data.append(row)
    
    generate_html(data)
    print_terminal_summary(data)

if __name__ == "__main__":
    main()
