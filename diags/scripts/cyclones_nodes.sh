#!/usr/bin/bash
# 
# Détection de cyclones
#
# Ce script détecte les cyclones avec TempestExtremes
#
# Pour chaque année, lisse le champ PSL et détecte les tempêtes avec TempestExtremes.
# Le résultat est un fichier texte : ${DIAG_DIR}/traj_cyclones/${SIM}/nodes_${AN}_${SIM}_dg.txt
#
# Nécessite un environnement python avec ouralib.diags
# Nécessite TempestExtremes dans le path
#
# Variables
#   AN : Année à calculer
#   ARCH_DIR : Répertoire de toutes les simulations
#   CYLC_TASK_WORK_DIR : Dossier de travail de CYLC
#   CY_CONTOUR_DELTA : Différence (Pa) entre le candidat et le contour fermé à trouver : 200
#   CY_CONTOUR_DIST : Rayon (°) minimal du contour fermé autour d'un candidat :  6
#   CY_HALO :  Épaisseur (en pixels) de la bordure à ignorer autour du domaine : 10
#   CY_MERGEDIST : Distance (°) minimale entre deux candidats. Si plus petit, le noeud avec le minimum de psl est conservé. : 3.6
#   CY_PSL_FREQ : Fréquence des champs lissés de psl et des vitesses de vent : 3h
#   CY_RANGE : La distance maximale entre deux noeuds dans la trajectoire : 4.5
#   DIAG_DIR : Répertoire des diagnostics
#   NWORKERS : Nombre de workers Dask à utiliser
#   SIM : Code 3 lettres de la simulation (et donc dossier sous ARCH_DIR)
set -uexa

indir=${ARCH_DIR}/${SIM}/series/${AN}


# Smooth the PSL field
python -m ouralib.diags.tempetes smooth-dataset --suffix smooth --per-day --freq ${CY_PSL_FREQ} "${indir}/psl_${SIM}_${AN}_se.nc" psl_smooth.nc

# Extract winds
python -m ouralib.diags.tempetes extract-wind-speed --levels 10m,850hPa --freq ${CY_PSL_FREQ} -W 8 --per-day "${indir}" wind_speeds.nc

for file in psl_smooth_*
do
	dateExt=`echo $file | cut -d '_' -f 3`
	echo "psl_smooth_${dateExt};wind_speeds_${dateExt};${ARCH_DIR}/${SIM}/invariants/orog_${SIM}_fx.nc" >> in_data_list
	echo "nodes_${dateExt%.nc}.txt" >> out_data_list
done

cat out_data_list

# Detect Nodes
bbox=`python -m ouralib.diags.tempetes bbox --halo ${CY_HALO} ${CY_HALO} ${CY_HALO} ${CY_HALO} "${indir}/psl_${SIM}_${AN}_se.nc"`
minLon=`echo $bbox | cut -d' ' -f1`
maxLon=`echo $bbox | cut -d' ' -f2`
minLat=`echo $bbox | cut -d' ' -f3`
maxLat=`echo $bbox | cut -d' ' -f4`

mpirun -N ${NWORKERS:-4} DetectNodes \
	--in_data_list in_data_list --out_file_list out_data_list \
	--searchbymin 'psl_smooth' \
	--mergedist ${CY_MERGEDIST} \
	--closedcontourcmd "psl_smooth,${CY_CONTOUR_DELTA}.0,${CY_CONTOUR_DIST}.0,0" \
 	--regional \
 	--out_header \
 	--outputcmd "psl_smooth,min,0;psl,min,${CY_MERGEDIST};orog,min,0;wind_speed_10m,max,${CY_RANGE};wind_speed_850hPa,max,${CY_RANGE}" \
 	--latname "rlat" --lonname "rlon" \
 	--maxlat $maxLat --minlat $minLat \
 	--maxlon $maxLon --minlon $minLon

cat nodes_????????.txt > "nodes_${AN}.txt"

# Fix coords : from rotated pole to plate carrée
# Also, removes extra headers from the cat above
mkdir -p ${DIAG_DIR}/traj_cyclones/${SIM}/
python -m ouralib.diags.tempetes fix-node-coords "${indir}/psl_${SIM}_${AN}_se.nc" "nodes_${AN}.txt" "nodes_${AN}_fixed.txt" 

out_file="${DIAG_DIR}/traj_cyclones/${SIM}/nodes_${SIM}_psl-contour-${CY_CONTOUR_DELTA}Pa-${CY_CONTOUR_DIST}deg_mergedist-${CY_MERGEDIST}deg_enleve-${CY_HALO}pts_${AN}.txt"

cat > $out_file <<END
# Storm nodes from TempestExtremes
# simulation : $SIM
# year : ${AN}
# variable : psl
# smoothing : gaussian, sigma=8
# mergedist : ${CY_MERGEDIST}
# closedcontourcmd : psl_smooth,${CY_CONTOUR_DELTA}.0,${CY_CONTOUR_DIST}.0,0
# regional
END
cat "nodes_${AN}_fixed.txt" >> $out_file

echo "On nettoie."
rm -v $CYLC_TASK_WORK_DIR/*