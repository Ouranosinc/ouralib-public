#!/usr/bin/bash
# 
# Couture des cyclones
#
# Ce script prend tous les cyclones détectés et coud ensemble les trajectoires avec TempestExtremes
#
# Nécessite un environnement python avec ouralib.diags
# Nécessite TempestExtremes dans le path
#
# Variables nécessaires:
#   AN : Année à calculer
#   ARCH_DIR : Répertoire de toutes les simulations
#   CYLC_WORKFLOW_FINAL_CYCLE_POINT : Timestamp final de CYLC
#   CYLC_WORKFLOW_INITIAL_CYCLE_POINT : Timestamp initial de CYLC
#   CY_CONTOUR_DELTA : Différence (Pa) entre le candidat et le contour fermé à trouver : 200
#   CY_CONTOUR_DIST : Rayon (°) minimal du contour fermé autour d'un candidat :  6
#   CY_HALO : Épaisseur (en pixels) de la bordure à ignorer autour du domaine : 10
#   CY_MAXGAP : Nombre maximal de noeuds contigüs manquants dans la trajectoire : 1
#   CY_MERGEDIST : Distance (°) minimale entre deux candidats. Si plus petit, le noeud avec le minimum de psl est conservé. : 3.6
#   CY_MINTIME : Durée de vie minimum d'un cyclone : 24h
#   CY_MIN_ENDPOINT_DIST : Longueur (°) minimale de la trajectoire : 9.0
#   CY_RANGE : La distance maximale entre deux noeuds dans la trajectoire : 4.5
#   DIAG_DIR : Répertoire des diagnostics
#   SIM : Code 3 lettres de la simulation (et donc dossier sous ARCH_DIR)
set -uexa

allnodes_file="${DIAG_DIR}/traj_cyclones/${SIM}/allnodes_${SIM}_psl-contour-${CY_CONTOUR_DELTA}Pa-${CY_CONTOUR_DIST}deg_mergedist-${CY_MERGEDIST}deg_enleve-${CY_HALO}pts.txt"
# Merge all nodes
cat ${DIAG_DIR}/traj_cyclones/${SIM}/nodes_${SIM}_*.txt > $allnodes_file

date_ini=${CYLC_WORKFLOW_INITIAL_CYCLE_POINT:0:4}
date_fin=${CYLC_WORKFLOW_FINAL_CYCLE_POINT:0:4}

outfile="${DIAG_DIR}/traj_cyclones/${SIM}/stitch_${SIM}_psl-contour-${CY_CONTOUR_DELTA}Pa-${CY_CONTOUR_DIST}deg_mergedist-${CY_MERGEDIST}deg_enleve-${CY_HALO}pts_range-${CY_RANGE}deg_mint-${CY_MINTIME}_maxgap-${CY_MAXGAP}_minendpointdist-${CY_MIN_ENDPOINT_DIST}_${date_ini}-${date_fin}.csv"

# StitchNodes will ignore lines beginning with a #, so no need to clean up the different headers in the merged product.
StitchNodes --in_fmt "lon,lat,psl_smooth,psl,orog,wind_speed_10m_max_500km,wind_speed_850hPa_max_500km" --in $allnodes_file \
    --range ${CY_RANGE} --mintime ${CY_MINTIME} --min_endpoint_dist ${CY_MIN_ENDPOINT_DIST} --maxgap ${CY_MAXGAP} \
    --out $outfile \
    --out_file_format csv

# Convert to netCDF
parameters_attr="
smoothing : gaussian, sigma=8
mergedist : ${CY_MERGEDIST}
closedcontourcmd : psl_smooth,${CY_CONTOUR_DELTA}.0,${CY_CONTOUR_DIST}.0,0
range: ${CY_RANGE}
mintime: ${CY_MINTIME}
min_endpoint_dist : ${CY_MIN_ENDPOINT_DIST}
maxgap: ${CY_MAXGAP}"

python -m ouralib.diags.tempetes stitch2nc -t ${ARCH_DIR}/${SIM}/series/${AN}/psl_${SIM}_${AN}_se.nc \
    -o ${DIAG_DIR}/traj_cyclones/${SIM} \
    -a parameters "$parameters_attr" \
    $outfile

echo "On nettoie."
rm -v $allnodes_file
