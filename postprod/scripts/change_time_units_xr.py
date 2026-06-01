######################################################################
#
# note : ne fonctionne pas avec l'environnement 2018 ...
#
1/0
######################################################################

import xarray as xr
import sys
import os
import numpy as np

f_nc_entree = sys.argv[1]
n_time_units = sys.argv[2]
f_nc_sortie = sys.argv[3]

# lecture du fichier original
print(f"lecture de {f_nc_entree}")
ds = xr.open_dataset(f_nc_entree, decode_times=False)

# on prepare l'encoding pour la sortie
d_encoding = {}
d_encoding['time']={'units':n_time_units}

# on regarde s'il y a des attributs time_bnds.units et time_bnds.calendar
time_bnds_present = "time_bnds" in ds
if time_bnds_present:
   print(f"time_bnds present")
   tb_units_present = 'units' in ds.time_bnds.attrs
   tb_cal_present = 'calendar' in ds.time_bnds.attrs
   if tb_units_present:
      print(f"time_bnds:units present")
      # patch pour time_bnds.units avec des " extras
      tampon = ds.time_bnds.attrs['units']
      tampon = tampon.replace('"', '')
      ds.time_bnds.attrs['units'] = tampon
   if tb_cal_present:
      print(f"time_bnds:calendar present")
   # ajout de l'encoding des time_bnds
   d_encoding['time_bnds']={'units':n_time_units}
   
# decodage des dates   
ds = xr.decode_cf(ds)

# sauvegarde du fichier de sortie
print(f"ecriture de {f_nc_sortie}")

# on efface le fichier de sortie s'il est deja present
if os.path.exists(f_nc_sortie):
   os.remove(f_nc_sortie)

ds.to_netcdf(f_nc_sortie, encoding=d_encoding)
   
   # ds2 = xr.open_dataset('toto.nc')
   # if not tb_units_present:
   #    ds2.time_bnds.attrs.pop('units')
   # if not tb_cal_present:
   #    ds2.time_bnds.attrs.pop('calendar')
   # ds2.to_netcdf('toto.nc')


# verification des nouvelles valeurs
ds2 = xr.open_dataset(f_nc_sortie)

t1 = ds.time.dt.round('min').values
t2 = ds2.time.dt.round('min').values
tb1 = ds.time_bnds.dt.round('min').values
tb2 = ds2.time_bnds.dt.round('min').values

assert(np.alltrue(np.equal(t1, t2)))
assert(np.alltrue(np.equal(tb1, tb2)))

# note
#xr.testing.assert_allclose(ds.time.dt.round('min')ds.time.dt.round('min'), ds2.time.dt.round('min'))
#xr.testing.assert_allclose(ds.time_bnds.dt.round('min'), ds2.time_bnds.dt.round('min'))
#
# ne fonctionne pas, difference dans les coords ...

ds.close()
ds2.close()
print(f"fin normale")


   




# est-ce que la variable time_bnds est presente
# sortie=`ncdump -h $f_ori | grep "time_bnds("`

#if [ -n "$sortie" ] ;
#then
#    echo "time_bnds present"
#else
#     echo "time_bnds pas present"
#fi    
#


#ncap2 -O -s '@units="days since 1950-12-1";time=udunits(time,@units);time@units=@units' f_in.nc out.nc
