#!/usr/bin/env python3
"""Read-only package checks. Python standard library only."""
import csv,hashlib,json
from pathlib import Path
r=Path(__file__).resolve().parents[1]
base=json.loads((r/'evidence/ubee_rtl_baseline.json').read_text())
for path,sha in base['files'].items():
    assert hashlib.sha256((r/path).read_bytes()).hexdigest()==sha,path
sensors=json.loads((r/'sensors.json').read_text())
assert [s['id'] for s in sensors]==list(range(1,19))
assert [s['code'] for s in sensors]==list('ABCDEFGHIJKLMNOPQR')
assert [s['priority'] for s in sensors]==sorted([s['priority'] for s in sensors],reverse=True)
e=r/'evidence/verilator'
for mode in ('smoke','full','frontend','faults'):
    assert (e/f'{mode}_status.txt').read_text().startswith('PASS\n'),mode
data=list(csv.DictReader((e/'full_events.csv').open()))
assert len(data)==197
assert [int(x['sequence']) for x in data]==list(range(197))
assert {int(x['logical_id']) for x in data}==set(range(1,19))
decoded=''.join(x['uart_code'] for x in data)
assert decoded==(e/'full_uart.txt').read_text().strip()
assert decoded[18:36]=='ABCDEFGHIJKLMNOPQR'
assert decoded[55:59]=='PAQR'
assert 'late_critical_ack_cycles=226' in (e/'full_status.txt').read_text()
if (r/'evidence/full_status.txt').exists():
    assert (r/'evidence/full_status.txt').read_text().splitlines()[0]=='PASS'
    windows=list(csv.DictReader((r/'evidence/full_events.csv').open(newline='')))
    assert windows==data,'Windows event records differ from local reference'
    provenance=json.loads((r/'evidence/windows_validation.json').read_text())
    for f in provenance['received_files']:
        assert hashlib.sha256((r/f['saved_as']).read_bytes()).hexdigest()==f['sha256']
    print('PASS Windows/Vivado full evidence: all 197 records match the local RTL reference')
manifest=r/'evidence/source_manifest.json'
if manifest.exists():
    for path,sha in json.loads(manifest.read_text())['files'].items():
        assert hashlib.sha256((r/path).read_bytes()).hexdigest()==sha,path
print(f'PASS package verification: {len(base["files"])} unchanged MCU RTL files; 197 ordered UART events; 18 identities; 4 successful RTL suites')
