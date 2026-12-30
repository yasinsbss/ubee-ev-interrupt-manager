#!/usr/bin/env python3
"""Run the same self-checking SV testbench in Verilator; requires a C++ compiler."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
p=argparse.ArgumentParser()
p.add_argument('--verilator',required=True)
p.add_argument('--mode',choices=['smoke','full','frontend','faults'],default='smoke')
p.add_argument('--build-dir',required=True)
a=p.parse_args()
r=Path(__file__).resolve().parents[1]
e=r/'evidence'/'verilator'
e.mkdir(parents=True,exist_ok=True)
inc=r/'RTL_files'/'sim_1'
h=f'`define HW3_SMOKE {int(a.mode=="smoke")}\n'
paths={'HW3_IMEM':r/'compiled_assembly_files/imem.hex','HW3_DMEM':r/'compiled_assembly_files/dmem.hex',
       'HW3_STATUS':e/f'{a.mode}_status.txt','HW3_CSV':e/f'{a.mode}_events.csv','HW3_UART':e/f'{a.mode}_uart.txt'}
for k,v in paths.items(): h+=f'`define {k} "{v.as_posix()}"\n'
(inc/'hw3_paths.svh').write_text(h)
b=Path(a.build_dir).resolve()
b.mkdir(parents=True,exist_ok=True)
top='tb_hw3_frontend' if a.mode=='frontend' else 'tb_hw3_interrupts'
if a.mode=='faults': top='tb_hw3_faults'
sources=sorted((r/'IP/uBee_soc/src').glob('*.sv'))+sorted((r/'RTL_files/sources_1').glob('*.sv'))+[inc/(top+'.sv')]
cmd=[a.verilator,'--binary','--timing','--top-module',top,
     '-Wno-fatal','-Wno-PINMISSING','-Wno-TIMESCALEMOD','-j','4','-CFLAGS','-std=c++20',
     '--Mdir',str(b),'-I'+str(r/'IP/uBee_soc/src'),'-I'+str(inc)]+[str(s) for s in sources]
if sys.platform=='darwin':
    cmd[1:1]=['-MAKEFLAGS','CFG_CXXFLAGS_PCH_I=-include-pch CFG_GCH_IF_CLANG=.gch PYTHON3=python3']
env=os.environ.copy()
env['VERILATOR_ROOT']=str(Path(a.verilator).resolve().parents[1])
with (e/f'{a.mode}_build.log').open('w') as f:
    build=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,env=env)
if build.returncode:
    print((e/f'{a.mode}_build.log').read_text()[-10000:])
    raise SystemExit(build.returncode)
with (e/f'{a.mode}_console.log').open('w') as f:
    run=subprocess.run([str(b/('V'+top))],stdout=f,stderr=subprocess.STDOUT)
print((e/f'{a.mode}_console.log').read_text()[-6000:])
status=paths['HW3_STATUS']
if run.returncode or not status.exists() or not status.read_text().startswith('PASS\n'):
    raise SystemExit(1)
