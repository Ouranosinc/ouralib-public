from __future__ import annotations
from ast import literal_eval
from collections import UserList
from dataclasses import dataclass
from pathlib import Path
import warnings


def cast_attr(val: str, typeint: int):
    return {2: str, 3: int, 5: float}[typeint](val)


@dataclass
class Conversion:
    # Traduction
    # https://github.com/ECCC-ASTD-MRD/r.diag/blob/master/src/man/pdoc/attribut_netcdf.dat
    nom_oura: str
    nom_rpn: str
    mult: float
    add: float
    attributs: dict[str, str | float | int]

    @classmethod
    def from_bloclines(cls, lignes: list[str]):
        if not lignes[0].startswith('def_attribut['):
            raise ValueError("Entrée de bloc d'attribut invalide: ne commence pas pas def_attribut[")
        # Les lignes finissent toutes par ;, donc le dernier élément du split est vide et inutile
        nom_oura, nom_rpn, mult, *add = [p.strip() for p in lignes[0][13:].split(';')]
        if len(add) == 2:
            add = add[0]
        elif add == ['']:  # c'est optionnel
            add = 0
        else:
            raise ValueError(f"Première ligne du bloc d'attribut invalide : '{lignes[0]}'")
        mult = float(mult)
        add = float(add)

        attributs = {}
        # Toutes les lignes suivantes sont des attributs.
        for ligne in lignes[1:]:
            attr, valdef = ligne.split('=')
            valparts = valdef.split(';')
            if len(valparts) == 2:
                val = valparts[0].strip()
            else:
                typeint = int(valparts[-2].strip())
                if len(valparts) == 3:
                    val = cast_attr(valparts[0].strip(), typeint)
                else:
                    val = [cast_attr(v.strip()) for v in valparts[:-2]]
            attributs[attr.strip()] = val
        return cls(nom_oura, nom_rpn, mult, add, attributs)

    def to_oura(self, da):
        """Convert a DataArray from RPN to Oura."""
        da = (da - self.add) / self.mult
        return da.rename(self.nom_oura).assign_attrs(self.attributs)

    def to_rpn(self, da):
        """Convert a DataArray from Oura to RPN."""
        da = self.mult * da + self.add
        da = da.rename(self.nom__rpn)
        da.attrs = {}  # REAL MANLY VARIABLE DONT HAVE ATTRIBUTES
        return da


@dataclass
class OutCFG:
    grid: int
    levels: int
    steps: int


@dataclass
class VariableMRCC:
    """Classe décrivant une variable MRCC/SPS."""
    # Meta
    ouralib_intro: str
    gem_basefile: str
    vertical_dim: str
    intrants_nc: str
    extra_nc: str
    analogue_rpn: str
    intrants_rpn: str
    operations_rpn: str

    conversion: Conversion

    formule: str
    time_info: str
    outcfg: dict[str, OutCFG]
    name_convention_project: str

    area_type: str | None = None
    filename: Path | None = None
    cell_method: str | None = None
    vertical_info: str | None = None
    coordinate: str | None = None
    note: str | None = None
    zap_ip1: int | None = None
    LEVEL: str | None = None
    ip1: int | None = None

    @classmethod
    def from_dat(cls, path: str):
        """Initialisation de l'object à partir d'un fichier dat."""
        data = {'filename': Path(path)}

        with open(path, 'r') as dat:
            bloc_lines = []
            is_bloc = False
            for line in dat:
                try:
                    if line.startswith('#') or not line.strip():
                        continue
                    if is_bloc:
                        bloc_lines.append(line.strip())
                        if line.strip().endswith(']"'):
                            is_bloc = False
                    elif "=" in line:
                        key, val = line.split('=', maxsplit=1)
                        if key == 'bloc_attribut':
                            is_bloc = True
                            bloc_lines.append(val.strip()[1:])
                        elif not val.strip():
                            data[key.strip()] = ""
                        elif key == "coordinate":
                            data[key.strip()] = val.strip()
                        else:
                            val = literal_eval(val.strip())
                            data[key.strip()] = val
                except Exception as err:
                    raise ValueError("Incapable de comprendre la ligne '{line}'") from err

        if bloc_lines:
            data['conversion'] = Conversion.from_bloclines(bloc_lines)

        data['outcfg'] = {}
        for intrant_rpn in data.get('intrants_rpn', '').split() + data.get('analogue_rpn', '').split():
            v = intrant_rpn.lower()
            if f"outcfg_{v}_grid" in data:
                data['outcfg'][v] = OutCFG(
                    grid=data.pop(f"outcfg_{v}_grid", 1),
                    levels=data.pop(f"outcfg_{v}_levels", 1),
                    steps=data.pop(f"outcfg_{v}_steps", 1)
                )
        for k in list(data.keys()):
            if k.startswith('outcfg_'):
                data.pop(k)

        if (nb := data.pop('nb_note', 0)) > 0:
            if nb == 1 and 'note1' not in data and 'note' in data:
                pass
            else:
                data['note'] = '\n'.join([data.pop(f'note{n + 1}', '') for n in range(nb)])

        return cls(**data)


class VariableCollection(UserList):
    """A collection of VariableMRCC objects, with search and creation capabilities."""

    def add_from_file(self, path, errors='raise'):
        try:
            vv = VariableMRCC.from_dat(path)
        except TypeError as err:
            if errors == 'raise':
                raise
            else:
                warnings.warn(f"Can't add {path}, got {err}.")
        else:
            # Replace an existing Variable of the same name with the new
            for i in range(len(self)):
                if self[i].filename.name == vv.filename.name:
                    self[i] = vv
                    break
            else:  # We didn't have that one, append the new
                self.append(vv)

    def add_from_folder(self, path, errors='ignore'):
        for dat in Path(path).glob('*.dat'):
            if dat.name == 'udunits.dat':
                continue
            self.add_from_file(dat, errors=errors)

    def search_all(self, rpn=None, oura=None):
        res = []
        # Helper for variables with names starting in a number
        if rpn and rpn.startswith('_'):
            rpn = rpn[1:]
        for v in self:
            if (
                (rpn is None or rpn == v.conversion.nom_rpn)
                and (oura is None or oura == v.conversion.nom_oura)
            ):
                res.append(v)
        return res

    def search(self, rpn=None, oura=None):
        res = self.search_all(rpn=rpn, oura=oura)
        if len(res) > 1:
            raise ValueError('More than one variable found.')
        if len(res) == 0:
            raise ValueError('No variable found.')
        return res[0]
