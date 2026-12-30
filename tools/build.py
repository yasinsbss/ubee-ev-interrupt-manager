#!/usr/bin/env python3
"""Rebuild with the uBee repository RV32 assembler (not required on Windows)."""
import argparse
import pathlib
import subprocess
p=argparse.ArgumentParser()
p.add_argument('--assembler', required=True)
a=p.parse_args()
r=pathlib.Path(__file__).resolve().parents[1]
subprocess.run([a.assembler,'asm',str(r/'assembly/interrupt_manager.s'),
  '--devices',str(r/'ubee.toml'),'--pad',
  '-o',str(r/'compiled_assembly_files/imem.hex'),
  '--dmem',str(r/'compiled_assembly_files/dmem.hex')],check=True)
