from pathlib import Path
import json


tables = {}


for table in (Path(__file__).parent.parent / 'cordex-cmor-tables').glob('*.json'):
    with table.open() as t:
        name = table.stem.split('_')[1]
        tables[name] = json.load(t)
