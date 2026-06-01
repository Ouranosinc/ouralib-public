"""
Vérification des listes de variables.
=====================================
Ce script permet de générer des rapports sur les variables du MRCC à partir de la configuration de gem (outcfg.out).

Les variables « secondaires » sont devinées à partir de listes fixes ou données par l'utilisateur et non en lisant quelconque configuration.
Si des changements sont faits aux scripts de la post-prod, il faut aussi venir changer les listes par défaut dans la classe "nc_secondaires" de ce fichier.

 - bilhum -> "bilan_humidite.sh"
 - solhum -> "variables_sol_humidite.sh"
 - bilrad -> "termes_bilan_radiatif.sh"
 - invariants -> "traducteur_geop.sh"
 - quot -> "lance_stat_mens.py"
"""
import argparse
from collections import Counter
from dataclasses import dataclass
import logging
from pathlib import Path

try:
    from .core import OutCFG, VariableCollection
except ImportError:
    # Hack pour que ce script soit exécutable même si "ouralib" n'est pas un paquet de l'environnement
    from core import OutCFG, VariableCollection

logger = logging.getLogger('varcheck')
Variables = VariableCollection()
Variables.add_from_folder(Path(__file__).parent.parent)


class nc_secondaires:
    bilhum = ("dfq", "ebq", "drdt", "dedt")
    solhum = ("mrsfl", "mrsol", "mrso", "mrfso", "mrsos")
    bilrad = ("rsus", "rlus", "rsaa")
    invariants = ("sftlf", "sftof", "wetlandFrac", "clayfrac", "sandfrac", "porosity", "ksat", "fldcapacity", "mrsofc")
    quot = ('tasmax', 'tasmin', 'hursmin', 'hursmax', 'sfcWindmax')


def _parse_num(s):
    if '.' in s:
        return float(s)
    return int(s)


def _parse_element(string):
    if string.startswith("["):
        N = len(string[1:-1].split(','))
        return f"{N}"
    if string.startswith('<'):
        step = _parse_num(string[1:-1].split(',')[-1])
        return f"{step}"
    arg = _parse_num(string)
    if arg == -1 or arg == "all":
        return "tous"
    return f"#{arg}"


def _parse_steps(line):
    n, unit, arg = line.split('=')[1].split(';')[0].split(',', maxsplit=2)
    lbl = _parse_element(arg.strip())
    unit = unit.strip()
    unit = {'hour': 'hr', 'step': 'pas'}.get(unit, unit)
    if lbl.startswith('#'):
        if lbl == '#0':
            return int(n.strip()), "fx"
        return int(n.strip()), f"{unit} {lbl}"
    return int(n.strip()), f"{lbl} {unit}"


def _parse_grid(line):
    n, typ, *pref = line.split('=', maxsplit=1)[1].split(';')[0].split(',')
    if len(pref) == 0:
        pref = ""
    else:
        pref = pref[0].split('=')[1][:-1]
    return int(n.strip()), pref

def _parse_levels(line):
    n, typ, arg = line.split('=')[1].split(';')[0].split(',', maxsplit=2)
    lbl = _parse_element(arg.strip())
    typ = typ.strip()
    typ = {'eta': 'modèle', 'pres': 'pression'}.get(typ, typ)
    if lbl.startswith('#'):
        return int(n.strip()), f"niveau {typ} {lbl}"
    return int(n.strip()), f"{lbl} niveaux {typ}"


@dataclass
class Variable:
    freq: str
    level: str
    gridset: str
    source : str
    rpn : str = None
    nc: str = None
    deps: list = None
    stat : bool = True


def _get_var(coll, nc=None, rpn=None):
    for v in coll:
        if nc is not None and v.nc == nc:
            return v
        if rpn is not None and v.rpn == rpn:
            return v
    return None


def _add_extra(extras, source, from_rpn, NCcoll):
    errs = []
    for varname in extras:
        var = Variables.search(oura=varname)
        if from_rpn:
            intrants = list(map(str.strip, var.intrants_rpn.split()))
        else:
            intrants = list(set(map(str.strip, var.intrants_nc.split())) - {'coeff'})
        for intrant in intrants:
            if from_rpn and _get_var(NCcoll, rpn=intrant) is None:
                errs.append(f"La variable rpn {intrant} est nécessaire pour le calcul de {varname} dans {source}, mais elle n'est pas dans le outcfg.")
                logger.error(errs[-1])
                break
            if not from_rpn and _get_var(NCcoll, nc=intrant) is None:
                rpns = Variables.search_all(oura=intrant)
                if len(rpns) == 1:
                    rpn = rpns[0]
                else:
                    rpn = "<nom inconnu!>"
                errs.append(f"La variable NC {intrant} est nécessaire pour le calcul de {varname} dans {source}, mais elle n'est pas dans le outcfg (rpn {rpn}).")
                logger.error(errs[-1])
                break
        else:
            if _get_var(NCcoll, nc=varname) and varname in intrants:
                # on permet d'écraser une variable primaire préexistante si elle dépend explicitement d'elle même (invariants)
                # Pas besoin d'ajouter à la liste, mais on m'est à jour les infos
                v = _get_var(NCcoll, nc=varname)
                v.deps = intrants
                v.source = v.source + '+' + source
                continue
            src = _get_var(NCcoll, rpn=intrant) if from_rpn else  _get_var(NCcoll, nc=intrant)
            v = Variable(src.freq, src.level, src.gridset, source, var.conversion.nom_rpn, varname, intrants)
            logger.debug(f'Ajout de {v} en provenance de {source}.')
            NCcoll.append(v)
    return errs


def _trouve_doublons(coll, nom='nc'):
    counts = Counter([getattr(v, nom) for v in coll])
    doublons = []
    for vname, N in counts.most_common():
        if N == 1:
            break
        doublons.append([v for v in coll if getattr(v, nom) == vname])
    return doublons


def analyse_outcfg(
    outcfg,
    bilhum=nc_secondaires.bilhum,
    solhum=nc_secondaires.solhum,
    bilrad=nc_secondaires.bilrad,
    invariants=nc_secondaires.invariants,
    quot=nc_secondaires.quot
):
    """Produit un rapport analysant le outcfg et les étapes de post-prod demandées.

    Cette fonction s'attend à une correspondance presque parfaite entre les entrées du "outcfg.out" et
    les fichiers .dat, particulièrement les champs suivants:
    - intrants_nc, intrants_rpn : pour les variables secondaires
    - bloc_attribut : pour le lien entre nom netCDF et RPN
    - outcfg_XX_[levels|steps|grid] : déterminer quel fichier dat utiliser pour une entrée rpn donnée.

    Entrées
    -------
    outcfg : fichier outcfg.out de la simulation.
    bilhum, solhum, bilrad, invariants : listes de noms de variables secondaires qui sont demandées par les scripts
        bilan_humidite.sh, variables_sol_humidite.sh, termes_bilan_radiatif.sh et traducteur_geop.sh, respectivement.
        L'analyse relèvera une erreur si ces variables ne peuvent pas être calculées (dépendances manquantes).
    quot : listes de noms de variables quotdiennes qui sont potentiellement calculées par le script lance_stat_mens.py.
        L'analyse avertira (mais ce n'est pas une erreur) si ces variables ne peuvent pas être calculées.

    Sorties
    -------
    nccoll : liste de variables qui sortiront en netCDFs (series et statmens)
    rpncoll : pour chaque préfixe demandé, liste de variables qui sortiront en format FST (bruts)
    inconnues : liste de variables RPN qui sont mentionnées dans outcfg,
        qui n'ont pas été demandées pour la sortie "brute", et pour lesquelles aucune traduction netCDF n'est connue.
    errs : liste de messages d'erreurs concernant les variables secondaires dont on ne trouve pas les intrants ou sur les doublons
    """
    NCcoll = []     # Les variables qui seront dans "series", en netCDFs (+ les versions mensuelles)
    RPNcoll = {}    # Celles qui seront dans "bruts", divisées selon le préfixe.
    inconnues = []  # Celles dans outcfg qu'on ne reconnait pas
    grids, levels, steps = {}, {}, {}
    errs = []
    # Source 1 : outcfg.out
    with open(outcfg) as f:
        for line in map(str.strip, f):
            if line.startswith('grid'):
                k, v = _parse_grid(line)
                grids[k] = v
            elif line.startswith('levels'):
                k, v = _parse_levels(line)
                levels[k] = v
            elif line.startswith('steps'):
                k, v = _parse_steps(line)
                steps[k] = v
            elif line.startswith('sortie'):
                vvs, args = line[:-1].split('(')[1].split(']')
                vvs = vvs[1:].split(',')
                args = list(map(str.strip, args.split(',')))[1:]
                if args[0] != 'grid' or args[2] != 'levels' or args[4] != 'steps':
                    raise ValueError(f'Unexpected sortie args : {args}')
                
                igrid = int(args[1])
                gridset = grids[igrid]
                ilvl = int(args[3])
                lvl = levels[ilvl]
                istep = int(args[5])
                
                frq = steps[istep]
                out = OutCFG(grid=igrid, levels=ilvl, steps=istep)

                if gridset != "":  # thus prefix, it is meant for RPN output
                    for vv in map(str.strip, vvs):
                        v = Variable(frq, lvl, gridset, 'outcfg.out', vv, None)
                        logger.debug(f'Ajout de {v} aux sorties RPN dans le préfix {gridset}.')
                        RPNcoll.setdefault(gridset, []).append(v)
                    continue

                for vv in map(str.strip, vvs):
                    res = Variables.search_all(rpn=vv)
                    if len(res) == 0:
                        logger.warning(f'Variable {vv} inconnue dans le outcfg.')
                        inconnues.append(Variable(frq, lvl, "inconnu", "outcfg.out", vv, "?"))
                        continue
                    for var in res:
                        if var.outcfg and var.outcfg[vv.lower()] == out:
                            v = Variable(frq, lvl, "series", 'outcfg.out', vv, var.conversion.nom_oura)
                            logger.debug(f'Ajout de {v} en provenance du outcfg')
                            NCcoll.append(v)
                            break
                    else:
                        if len(res) > 1:
                            msg = f"La variable {vv} possède plusieurs traductions netCDFs, mais aucune n'a une configuration outcfg qui correspond à ce qui a été trouvé : {out}"
                            for var in res:
                                msg = msg + f"\n     {var.conversion.nom_oura} : {var.outcfg.get(vv.lower())}"
                            errs.append(msg)
                            logger.error(msg)
                            inconnues.append(Variable(frq, lvl, "inconnu", "outcfg.out", vv, "?"))
                        else:
                            oldout = res[0].outcfg.get(vv.lower())
                            v = Variable(frq, lvl, "series", 'outcfg.out', vv, var.conversion.nom_oura)
                            logger.warning(
                                f"La variable {vv} a une seule traduction netCDF, mais celle-ci n'a pas la configuration outcfg attendue. Elle a {oldout}."
                                f"\n On l'ajoute quand même : {v}"
                            )
                            NCcoll.append(v)
            else:
                pass

    # Source 2 : bilan_humidite.sh, à partir des RPNs
    errs.extend(_add_extra(bilhum, 'bilan_humidite.sh', True, NCcoll))

    # Source 3 : variables_sol_humidite.sh
    errs.extend(_add_extra(solhum, 'variables_sol_humidite.sh', False, NCcoll))

    # Source 4 : termes_bilan_radiatif.sh
    errs.extend(_add_extra(bilrad, 'termes_bilan_radiatif.sh', False, NCcoll))
    
    # Source 5 : traducteur_geop.sh
    errs.extend(_add_extra(invariants, "traducteur_geop.sh", False, NCcoll))

    # Source 6 : stat_quot
    source = 'statmens.py'
    for varname in quot:
        var = Variables.search(oura=varname)
        intrants = list(map(str.strip, var.intrants_nc.split()))
        for intrant in intrants:
            v = _get_var(NCcoll, nc=intrant)
            if v is None:
                logger.warning(f"La variable netCDF {intrant} est nécessaire pour l'aggrégation quotidienne de {varname}, mais elle n'est pas dans le outcfg, on assume que c'est volontaire.")
                break
            # else : si v est un intrant pour une agg quot, on en fait donc pas de stats mensuelles
            v.stat = False
        else:
            src = _get_var(NCcoll, nc=intrant)
            v = Variable('24 hr', src.level, src.gridset, source, var.conversion.nom_rpn, varname, intrants)
            logger.debug(f'Ajout de {v} par aggrégation quotidienne.')
            NCcoll.append(v)

    # Doublons : séries
    doublons = _trouve_doublons(NCcoll, 'nc')
    for dups in doublons:
        msg = (
            f"La variable netCDF {dups[0].nc} apparait plusieurs fois :\n\t"
            + '\n\t'.join(f'{i} : {v}' for i, v in enumerate(dups))
        )
        errs.append(msg)
        logger.error(msg)

    # Doublons : RPN
    for prefix, coll in RPNcoll.items():
        doublons = _trouve_doublons(coll, 'rpn')
        for dups in doublons:
            msg = (
                f"La variable RPN {dups[0].rpn} apparait plusieurs fois dans les FST de préfixe {prefix} :\n\t"
                + '\n\t'.join(f'{i} : {v}' for i, v in enumerate(dups))
            )
            errs.append(msg)
            logger.error(msg)

    return NCcoll, RPNcoll, inconnues, errs


def _tableau(coll, *cols):
    cells = []
    lengths = []
    for colname, colfmt in cols:
        rows = [colfmt.format(**var.__dict__) for var in coll]
        lengths.append(max(map(len, rows + [colname])))
        cells.append(rows)
    
    out = [
        ' | '.join(f"{colname:^{lgt}s}" for (colname, _), lgt in zip(cols, lengths)),
        '-+-'.join('-' * lgt for lgt in lengths)
    ] + sorted([
        ' | '.join(f"{v:{lgt}s}" for v, lgt in zip(vals, lengths))
        for vals in zip(*cells)
    ])
    return out


def _rapport(args, nccoll, rpncoll, inconnues, errs):
    r = [f"Rapport pour le fichier {args.outcfg}"]
    r.append("=" * len(r[0]))
    r.append("La configuration de sortie du modèle a été analysée selon la configuration: ")
    for k, v in args.__dict__.items():
        if k in ['verbose', 'outcfg']:
            continue
        r.append(f"    {k} = {v}")
    r.append(f"et en utilisant les .dat dans {Path(__file__).parent.parent}.")
    r.append("")

    r.append("Variables netCDF (series et statmens) : ")
    r.extend(_tableau(nccoll, ("Var", "{nc}"), ('Fréquence', "{freq}"), ('Niveaux', "{level}"), ('Source', "{source} ({deps})")))
    r.append("")

    for prefix, rcoll in rpncoll.items():
        r.append(f"Variables RPN (bruts) - Préfixe {prefix} :")
        r.extend(_tableau(rcoll, ('Var', "{rpn}"), ('Fréquence', "{freq}"), ('Niveaux', "{level}")))
        r.append("")

    r.append("Variables inconnues dans outcfg :")
    r.extend(_tableau(inconnues, ("Var", "{rpn}"), ('Fréquence', "{freq}"), ('Niveaux', "{level}")))
    r.append("")

    r.append("Erreurs :")
    for i, err in enumerate(errs):
        r.append(f"{i} - {err}")

    return '\n'.join(r)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description=(
            "Analyse le fichier outcfg.out d'une simulation et imprime un rapport des différentes variables attendues à la fin de la postprod."
            "\nSi les variables secondaires ont été modifiées par rapport à la post-prod officielle, les nouvelles listes peuvent être passées ici."
        )
    )
    parser.add_argument('--bilhum', help='Variables secondaires calculées par le script bilan_humidite.sh (liste comme var1,var2,var3)', default=nc_secondaires.bilhum)
    parser.add_argument('--solhum', help='Variables secondaires calculées par le script variables_sol_humidite.sh (liste comme var1,var2,var3)', default=nc_secondaires.solhum)
    parser.add_argument('--bilrad', help='Variables secondaires calculées par le script termes_bilan_radiatif.sh (liste comme var1,var2,var3)', default=nc_secondaires.bilrad)
    parser.add_argument('--invariants', help='Invariants secondaires calculés par le script traducteur_geop.sh (liste comme var1,var2,var3)', default=nc_secondaires.invariants)
    parser.add_argument('--quot', help='Aggrégation quotidiennes calculables par le script lance_stat_mens.py (liste comme var1,var2,var3)', default=nc_secondaires.quot)
    parser.add_argument('--verbose', '-v', help='Verbosité. 0x: rapport, 1x : erreurs et avertissements, 2x : debug.', action='count', default=0)
    parser.add_argument('--liste', help='Au lieu de générer le rapport, imprime la/les listes de variables finales (all, SE, SM, FX, RPN{prefix}).')
    parser.add_argument('outcfg', help='Chemin vers le fichier outcfg.')
    args = parser.parse_args()

    lvls = {0: logging.CRITICAL, 1: logging.WARNING, 2: logging.DEBUG}
    ft = logging.Formatter("%(levelname)-8s %(message)s")
    sh =  logging.StreamHandler()
    sh.setFormatter(ft)
    sh.setLevel(lvls[args.verbose])
    logger.addHandler(sh)
    logger.setLevel(lvls[args.verbose])

    def _split(arg):
        if isinstance(arg, str):
            return arg.split(',')
        return arg

    nccoll, rpncoll, inconnues, errs = analyse_outcfg(
        args.outcfg,
        bilhum=_split(args.bilhum),
        solhum=_split(args.solhum),
        bilrad=_split(args.bilrad),
        invariants=_split(args.invariants),
        quot=_split(args.quot)
    )

    if args.liste is None:
        print(_rapport(args, nccoll, rpncoll, inconnues, errs))
        if len(errs) > 0:
            exit(1)

    if args.liste == 'all':
        print('VARS_NC=\"' + ' '.join(sorted([v.nc for v in nccoll if v.freq != 'fx'])) + '\"')
        print('VARS_FX=\"' + ' '.join(sorted([v.nc for v in nccoll if v.freq == 'fx'])) + '\"')
        for prefix, rcoll in rpncoll.items():
            print(f'VARS_RPN{prefix}=\"' + ' '.join(sorted([v.rpn for v in rcoll])) + '\"')
    elif args.liste == 'SE':
        print(' '.join(sorted([v.nc for v in nccoll if v.freq != 'fx'])))
    elif args.liste == 'SM':
        print(' '.join(sorted([v.nc for v in nccoll if v.freq != 'fx' and v.stat])))
    elif args.liste == 'FX':
        print(' '.join(sorted([v.nc for v in nccoll if v.freq == 'fx'])))
    elif args.liste is not None:
        prefix = args.liste[3:]
        print(' '.join(sorted([v.rpn for v in rpncoll[prefix]])))
