# Parse variable definitions
from collections import namedtuple
from cf_xarray.units import units as cfu
import pandas as pd
from pathlib import Path
import re
import sys
import cmcdict
from ouralib.data import check


Var = namedtuple('Variable', ['nom_out', 'nom_code', 'nom_in', 'description_code', 'bus', 'units', 'ndims', 'dim', 'schema', 'realm', 'sources'])
ON_PATT = re.compile(r"ON=(\w+)")
VN_PATT = re.compile(r"VN=(\w+)")
IN_PATT = re.compile(r"[^M]IN=(\w+)")
VD_PATT = re.compile(r"VD=([^\;\"]+)")
VS_PATT = re.compile(r"VS=([^\;\),]+)")
VB_PATT = re.compile(r"VB=([^\;\),]+)")
UNIT_PATT = re.compile(r"\(([\w\/]+)\)")
WRONG_TRAD = ["3G", "3P", "CA", "ER", "FH", "HV", "L2", "LC", "LS", "LT", "R1", "RO", "ST"]

dims = {
    'A*2': "2niv",
    'A*26': "type végétation" ,
    'A*3': "3niv",
    'A*5': "5niv",
    'A*4': '4niv',
    'A*9': "classes CTEM plantes",
    'A*12': "mois de l'année",
    'A*nagg': "type surface",
    'A*ngl': "niveaux sol (SVS)",
    'A*nglp1': "entre niveaux sol",
    'A*nlklv': "niveaux lac",
    'A*nrow': "niveaux glace de mer",
    'A*nstel': 'niveaux argile et sable',
    'A*nstpl': 'niveaux argile et sable',
    'A*ncvp': 'classes de végétation (CLASS) + urbain',
    'A*ncg': 'niveaux sol (CLASS)',
    'A*ncv': 'classes de végétation (CLASS)',
    'A*ncvxcg': 'classes de végétation X niveaux sol (CLASS)',
    'A*nicc': 'PFTs de CTEM',
    'A*niccxcg': 'PFTs de CTEM X niveaux sol',
    'A*niccp': 'PFTs de CTEM + 1',
    'A@nm' : '?',
    'M': 'niveaux momentum',
    'T': 'niveaux thermo',
    'E': 'niveaux énergie',

}


schemas = {
    "IF_ISBA:": "ISBA", "endif IF_ISBA": "",
    "IF_CLASS:": "CLASS", "endif IF_CLASS": "",
    "IF_SVS:": "SVS", "endif IF_SVS": "",
    "if (schmlake == 'FLAKE') then": "FLAKE",
    "if (schmlake == 'CSLM') then": "CSLM", "endif IF_LAKES": "",
    "if (schmurb /= 'TEB') return": "TEB"
}

def read_phyvar(line):
    name = ON_PATT.search(line).groups()[0]
    codename = VN_PATT.search(line).groups()[0]

    bus = VB_PATT.search(line).groups()[0].replace('"', '').replace("'", "").replace("//", "").strip()
    dim = ''
    if (match := VS_PATT.search(line)):
        dim = match.groups()[0].replace('"', '').replace("'", "").replace("//", "").strip()
        dim = dims.get(dim, "?")

    inname = None
    if (match := IN_PATT.search(line)):
        inname = match.groups()[0]

    desc = VD_PATT.search(line).groups()[0].strip()
    units = ''
    if (match := UNIT_PATT.search(desc)):
        raw_units = match.groups()[0]
        try:
            cfu.parse_units(raw_units)
        except Exception:
            pass
        else:
            units = raw_units
            desc = desc.replace(f"({units})", "").strip()

    return {'nom_out': name, 'nom_in': inname, 'nom_code': codename, 'bus': bus, 'dim': dim, 'units': units, 'ndims': int(line[6]), 'description_code': desc}


def read_fortran_inits(path):
    vv = []
    schema = ''
    sfc = path.stem.startswith('sfc')
    with path.open() as f:
        for i, line in enumerate(map(str.strip, f), 1):
            if line.startswith('PHYVAR'):
                try:
                    info = read_phyvar(line)
                except Exception as err:
                    print(f'Incapable de comprendre la ligne :\n\t {line}\n\t{type(err)} - {err}')
                else:
                    vv.append(Var(
                        sources=f"{path.name}::{i}",
                        schema=schema,
                        realm='surface' if sfc else 'physique',
                        **info
                    ))
            if sfc:
                for patt, sch in schemas.items():
                    if line.startswith(patt):
                        schema = sch
                        break

    return vv


def read_units_rdict(path, vv):
    with path.open() as f:
        for line in map(str.strip, f):
            name = line[:6].strip().upper()
            desc = line[6:67].strip()
            units = line[67:].strip()
            vv.setdefault(name, {'source': path.name}).update(
                description=desc,
                units=units,
            )


def traduction(vv):
    meta = cmcdict.get_metvar_metadata(vv or 'und')
    if vv in WRONG_TRAD or meta is None:
        return pd.Series({'desciption_cmc_en': None, 'desciption_cmc_fr': None, 'units_cmc': None})
    if '1195' in meta:
        meta = meta['1195']
    elif 'nomvar' not in meta:
        _, meta = meta.popitem()
    try:
        return pd.Series({
            'desciption_cmc_en': meta['description_short_en'],
            'desciption_cmc_fr': meta['description_short_fr'],
            'units_cmc': meta['units']
        })
    except KeyError:
        print(vv, meta)
        raise


def noms_mrcc_cmip(vv, cmip6):
    if vv is None:
        return pd.Series({
            'noms_mrcc': None,
            'units_mrcc': None,
            'standard_name_mrcc': None,
            'long_name_mrcc': None,
            'units_cmip': None,
            'standard_name_cmip': None,
            'long_name_cmip': None
        })
    meta = check.Variables.search_all(rpn=vv)
    noms = {m.conversion.nom_oura for m in meta}
    std_name = {m.conversion.attributs.get('standard_name') for m in meta}
    lng_name = {m.conversion.attributs.get('long_name') for m in meta}
    units = {m.conversion.attributs.get('units') for m in meta}
    units_cm = set()
    std_name_cm = set()
    lng_name_cm = set()
    for nm in noms:
        cm = cmip6[cmip6['Variable ID'] == nm]
        if not cm.empty:
            cm = cm.iloc[0]
            units_cm.add(cm['Units'])
            std_name_cm.add(cm['Standard Name'])
            lng_name_cm.add(cm['Long Name'])
    def take(s):
        if len(s) == 0:
            return None
        if len(s) == 1:
            return s.pop()
        return s
    return pd.Series({
        'noms_mrcc': take(noms),
        'units_mrcc': take(units),
        'standard_name_mrcc': take(std_name),
        'long_name_mrcc': take(lng_name),
        'units_cmip': take(units_cm),
        'standard_name_cmip': take(std_name_cm),
        'long_name_cmip': take(lng_name_cm)
    })


if __name__ == '__main__':
    root = Path(sys.argv[-1])
    cmip6 = pd.read_csv(sys.argv[-2])
    if (root / 'src' / 'rpnphy' / 'src').is_dir():
        # sps / gem > 5.2
        phy = read_fortran_inits(root / 'src' / 'rpnphy' / 'src' / 'base' / 'phyvar.hf')
        dphy = pd.DataFrame(phy)
        print(f'On a trouvé {len(dphy)} variables dans phyvar.hf')
        sfc = read_fortran_inits(root / 'src' / 'rpnphy' / 'src' / 'surface' / 'sfc_businit.F90')
        dsfc = pd.DataFrame(sfc)
        print(f'On a trouvé {len(dsfc)} variables dans sfc_businit.F90')
    else:
        # mrcc / gem < 5.1
        phy = read_fortran_inits(root / 'src' / 'rpnphy' / 'base' / 'phyvar.hf')
        dphy = pd.DataFrame(phy)
        print(f'On a trouvé {len(dphy)} variables dans phyvar.hf')
        sfc = read_fortran_inits(root / 'src' / 'rpnphy' / 'surface' / 'sfc_businit.F90')
        dsfc = pd.DataFrame(sfc)
        print(f'On a trouvé {len(dsfc)} variables dans sfc_businit.F90')

    dtot = pd.concat([dsfc, dphy], ignore_index=True)
    cmc_o = dtot.nom_out.apply(traduction)
    cmc_i = dtot.nom_in.apply(traduction)
    cmc = cmc_o.fillna(cmc_i)
    print(f'{cmc.units_cmc.notnull().sum()} variables sont documentées par le CMC')
    cmip_o = dtot.nom_out.apply(noms_mrcc_cmip, cmip6=cmip6)
    cmip_i = dtot.nom_in.apply(noms_mrcc_cmip, cmip6=cmip6)
    cmip = cmip_o.fillna(cmip_i)
    print(f'{cmip.noms_mrcc.notnull().sum()} variables sont traduites par le MRCC')
    print(f'{cmip.units_cmip.notnull().sum()} variables sont documentées dans CMIP6.')
    dtot = pd.concat((dtot, cmc, cmip), axis=1)
    dtot.to_excel('RPN_variables.xlsx', index=False)
