#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
verglas_compute
===============
Functions to run precipitation type algorithms.

Used in `verglas_diag.py`.

Author: Christoper McCray, Ouranos
License: Apache 2.0
Contact: bourgault.pascal@ouranos.ca
"""
from numba import float64, guvectorize, njit, vectorize
from numba.types import UniTuple
import numpy as np
C2K = 273.15


@njit(UniTuple(float64, 3)(float64[:], float64[:], float64[:], float64[:], float64[:], float64))
def baldwin(pressures, heights, ta, tw, tdd, tdd_pcp=6.):
    """
    Baldwin and Contorno (1993) Algorithm Implementation

    This function implements the Baldwin and Contorno (1993) algorithm
    to calculate precipitation types (freezing rain, ice pellets, freezing drizzle)
    based on thermodynamic profiles.

    Parameters:
        pressures (array-like): Atmospheric pressures (hPa), ordered from surface to top of the atmosphere.
        heights (array-like): Corresponding heights (meters) for the pressure levels.
        ta (array-like): Temperature (Kelvin) at the given pressure levels.
        tw (array-like): Wet-bulb temperature (Kelvin) at the given pressure levels.
        tdd (array-like): Dew point depression (Kelvin) at the given pressure levels.
        tdd_pcp (float): Threshold for identifying a saturated layer (default: 6 K).

    Returns:
        - fzra_ba (float): Freezing rain indicator (1. or 0.)
        - icep_ba (float): Ice pellets indicator (1. or 0.)
        - fzdz_ba (float): Freezing drizzle indicator (1. or 0.)

    Key Notes:
    - The function identifies a saturated layer based on `tdd` below the `tdd_pcp` threshold.
    - Saturated layers are restricted to be between 70 hPa above ground level (AGL) and 500 hPa.
    - Precipitation type is determined by analyzing temperature profiles, including areas
      above and below freezing within the identified saturated layer.
    - In the original NCEP version, freezing rain determination uses the lowest layer's
      layer-averaged temperature. Here, the surface temperature (`tas`) is used instead.
    - Freezing rain and freezing drizzle are not distinguished in the NCEP code, we add a distinction
      here based on formation mechanism (snow falling through melting layer = freezing rain,
      rain forming in a shallow saturated layer = freezing drizzle). To compare results with
      other algorithms, sum fzra_ba + fzdz_ba.

    Baldwin Algorithm Steps:
    1. Sort heights, pressures, and temperature arrays from surface to top if not already sorted.
    2. Calculate layer-averaged dew point depression (`tdd_l`), temperature (`ta_l`), and wet-bulb temperature (`tw_l`).
    3. Identify saturated layers where `tdd_l` is below `tdd_pcp` (default 6 K) and within 70 hPa AGL and 500 hPa.
    4. If a saturated layer exists:
        - Determine minimum (`tcold`) and maximum (`twarm`) temperatures within the layer.
        - Integrate warm and cold areas above and below freezing.
    5. Determine precipitation type based on thresholds:
        - If warm area is large and surface is below freezing, classify as freezing rain.
        - If no warm layer or very cold conditions exist, classify as ice pellets.
        - If precipitation forms in a shallow saturated layer near the surface, classify as freezing drizzle.

    References:
    - Baldwin, M. E., and S. Contorno, 1993: Development of a weathertype prediction system for NMC’s mesoscale Eta model.
        13th Conf. on Weather Analysis and Forecasting, Vienna, VA, Amer. Meteor. Soc., 86–87.
    - Based on code from the NCEP operational models:
        https://www.nco.ncep.noaa.gov/pmb/codes//nwprod/sref.v7.1.6/sorc/sref_post.fd_save/CALWXT.f
    """
    fzra_ba = 0
    icep_ba = 0
    fzdz_ba = 0

    # Ensure heights are from bottom up
    if heights[0] > heights[-1]:
        heights = heights[::-1]
        pressures = pressures[::-1]
        ta = ta[::-1]
        tw = tw[::-1]
        tdd = tdd[::-1]
    sfc_idx = 0
    tas = ta[sfc_idx]

    # Get layer averages
    tdd_l = ((tdd + np.append(tdd[1:], np.nan)) / 2)[:-1]
    p_top = pressures[1:]
    p_bot = pressures[:-1]
    p_l = (p_bot + p_top) / 2

    # In original NCEP code, precip generating layer needed to be between 500 and 70 hPa above the surface.
    # This criteria is not adapted to situations with only a few vertical levels
    sat_layer = np.where((tdd_l < 6) & (p_l >= 500))[0]

    if len(sat_layer) > 0:
        tw_l = ((tw + np.append(tw[1:], np.nan)) / 2)[:-1]
        ta_l = ((ta + np.append(ta[1:], np.nan)) / 2)[:-1]

        ice_lvl = sat_layer[-1]

        # In fortran code, twarm/cold must be greater/less than tsfc, not sure why
        tcold = min(ta_l[sat_layer])
        twarm = max(ta_l[sat_layer])

        # If coldest temp in saturated layer <= -4C, assume ice nucleation and precip starts as solid
        # Otherwise, precip starts as liquid (will refreeze at surface as FZRA (really FZDZ) if cold enough
        if tcold <= 269.15:
            AreaP4 = 0.
            AreaS8 = 0.
            ifrzl = 0.
            iwrml = 0.
            surfc = 0.
            surfw = 0.

            # Start calculation of Area1 at either 500 or top of sat layer
            dzs = np.diff(heights.copy())
            for idx, (dz, pres, tw_layer, ta_layer) in enumerate(zip(dzs[:-1], p_l[:-1], tw_l[:-1], ta_l[:-1])):
                # Calculate areas between -4C and Tw and 0C and Tw below ice generation level
                if idx <= ice_lvl:
                    Area2 = (tw_layer - 269.15) * dz
                    if tw_layer >= 269.15:
                        AreaP4 += Area2

                # Calculate net area w.r.t freezing in lowest 150 hPa
                if p_top[idx] >= pressures[sfc_idx] - 150:
                    AreaS8 += (tw_layer - 273.15) * dz

                # Calculate surface based warm/cold layer areas
                if (ifrzl == 0) and (ta_layer <= 273.15):
                    ifrzl = 1

                if (iwrml == 0) and (ta_layer >= twarm):
                    iwrml = 1

                Area1 = (tw_layer - 273.15) * dz
                if (ifrzl == 0) and (tw_layer >= 273.15):
                    surfw += Area1

                if (iwrml == 0) and (tw_layer <= 273.15):
                    surfc += Area1

            # Decision tree for Baldwin version 1
            if AreaP4 >= 3000:
                if (surfc <= -3000) or (AreaS8 <= -3000 and surfw < 50):
                    icep_ba = 1.0
                elif (tas < 273.15):
                    fzra_ba = 1.0
        else:
            # Freezing rain (freezing drizzle) if no ice nucleation and t sfc <= 0C
            if tas <= 273.15:
                fzdz_ba = 1.0

    return fzra_ba, icep_ba, fzdz_ba


@njit(UniTuple(float64, 3)(float64[:], float64[:], float64[:], float64[:], float64))
def ramer(pressures, ta, tw, rh, rh_pcp=0.80):
    """
    Ramer (1993) Algorithm Implementation

    This function determines precipitation types (freezing rain, ice pellets, freezing drizzle)
    based on atmospheric thermodynamic profiles using the Ramer (1993) algorithm.

    Parameters:
        pressures (array-like): Atmospheric pressures (hPa), ordered from surface to top of the atmosphere.
        tw (array-like): Wet-bulb temperature (Kelvin) at the given pressure levels.
        ta (array-like): Temperature (Kelvin) at the given pressure levels.
        rh (array-like): Relative humidity (fraction, e.g., 0.9 for 90%) at the given pressure levels.
        rh_pcp (float): Minimum relative humidity threshold to identify a precipitation generation layer
                        (default: 0.8).

    Returns:
        - fzra_r (float): Freezing rain indicator (1. or 0.)
        - icep_r (float): Ice pellets indicator (1. or 0.)
        - fzdz_r (float): Freezing drizzle indicator (1. or 0.)

    Key Notes:
    - The function identifies a precipitation generation layer by analyzing pressure levels
      where relative humidity exceeds `rh_pcp`.
    - It calculates hydrometeor ice fraction and temperature changes throughout the atmospheric column
      to determine the final precipitation type.
    - Freezing rain and freezing drizzle are not distinguished in most implementations, we add a distinction
      here based on formation mechanism (snow falling through melting layer = freezing rain,
      rain forming in a shallow saturated layer = freezing drizzle). To compare results with
      other algorithms, sum fzra_r + fzdz_r.

    Ramer Algorithm Steps:
    1. Sorting Input Data:
       - Ensures that input arrays (pressures, temperatures, relative humidity) are ordered
         from surface to top of the atmosphere.
    2. Precipitation Generation Layer Identification:
       - Identifies the layer where relative humidity exceeds `rh_pcp` and other conditions are met.
       - Determines whether precipitation starts as ice or liquid at the top of this layer.
    3. Ice Fraction Calculation:
       - Loops downward through the identified generation layer to calculate changes in ice fraction
         due to melting or refreezing.
    4. Precipitation Type Decision:
       - Classifies precipitation based on the final ice fraction and surface wet-bulb temperature.

    Reference:
    - Ramer, J., 1993: An empirical technique for diagnosing precipitation type from model output.
        Fifth Int. Conf. on Aviation Weather Systems, Vienna, VA, Amer. Meteor. Soc., 227–230.
    """
    fzra_r = 0
    icep_r = 0
    snow_r = 0
    fzdz_r = 0

    # Make sure pressures are sorted from bottom to top - idx 0 is surface
    if pressures[0] < pressures[-1]:
        tw = tw[::-1]
        ta = ta[::-1]
        rh = rh[::-1]
        pressures = pressures[::-1]

    sfc_idx = 0

    # Ramer constants
    delta_g = 1.02
    tw_ice = 273.15 - 6.6
    e_melt = 0.045

    rh_max = 0.0
    pbot = pressures[0]
    k1 = 0  # top of precip generating layer
    k2 = 0  # layer of maximum rh

    if rh[0] < rh_pcp:
        toodry = 1
    else:
        toodry = 0

        # First identify generation layer
    # If max Tw in layer is < -6.6C = snow. If Tw_sfc > 2C = rain
    if (np.nanmax(tw) > tw_ice) and (tw[sfc_idx] <= 275.15):
        # Find precip generation level
        for idx, (rh_lvl, p_lvl) in enumerate(zip(rh, pressures)):
            if (p_lvl >= 400) and (idx > 0):
                # Identify level of max RH and max RH
                if rh_lvl > rh_max:
                    rh_max = rh_lvl
                    k2 = idx
                p_prev = pressures[idx - 1]
                rh_prev = rh[idx - 1]
                # Min rh in level has to be > 0.9
                if (rh_lvl >= rh_pcp) or (toodry == 0):
                    if toodry != 0:
                        dpdrh = np.log(p_lvl / p_prev) / (rh_lvl - rh_prev)
                        pbot = np.exp(np.log(p_lvl) + (rh_pcp - rh_lvl) * dpdrh)
                        ptw = p_lvl
                        toodry = 0
                    elif rh_lvl >= rh_pcp:
                        ptw = p_lvl
                    else:
                        toodry = 1
                        dpdrh = np.log(p_lvl / p_prev) / (rh_lvl - rh_prev)
                        ptw = np.exp(np.log(p_lvl) + (rh_pcp - rh_lvl) * dpdrh)

                    if pbot / ptw >= delta_g:
                        k1 = idx
                        ptop = ptw

        # Check if generational layer has been identified
        if k1 != 0:
            # First, identify ice fraction at top
            # If ice in gen layer and below freezing below -> snow

            # Check if top pressure is already in pressures
            # Otherwise, interpolate to top
            if ptop == pressures[k1]:
                tw_top = tw[k1]
                rh_top = rh[k1]
                k2 = k1
                k1 -= 1
            else:
                k2 = k1
                k1 -= 1
                wgt1 = np.log(ptop / pressures[k2]) / np.log(pressures[k1] / pressures[k2])
                wgt2 = 1.0 - wgt1
                tw_top = tw[k1] * wgt1 + tw[k2] * wgt2
                rh_top = rh[k1] * wgt1 + rh[k2] * wgt2

            # Max temp in gen layer
            tw_max = np.nanmax(tw[:k1 + 1])

            if (tw_top <= tw_ice):
                # Starts as ice
                ice_frac = 1.0
                if tw_max <= 273.15:
                    # Snow
                    snow_r = 1
                    # lll 0 if completely solid, 1 if liquid
                lll = 0
            else:
                ice_frac = 0  # Entirely liquid
                lll = 1

            ice_frac_gen = ice_frac
            if snow_r == 0:
                # Loop downwards from gen layer to calculate ice fraction
                # Loop until 1 before the surface index (calculates layers using current level and next level below)
                # Loop downward to calculate ice fraction change
                for idx, (tw_lvl, rh_lvl, p_lvl) in enumerate(zip(tw[k1:0:-1], rh[k1:0:-1], pressures[k1:0:-1])):
                    next_lvl_idx = k1 - idx - 1

                    # tw_layer_avg = (tw_lvl + tw[next_lvl_idx]) / 2
                    # rh_layer_avg = (rh_lvl + rh[next_lvl_idx]) / 2
                    tw_top = tw_lvl
                    tw_bot = tw[next_lvl_idx]
                    rh_top = rh_lvl
                    rh_bot = rh[next_lvl_idx]
                    p_top = p_lvl
                    p_bot = pressures[next_lvl_idx]
                    # E = e_melt * rh_layer_avg

                    # If liquid in generation layer, don't refreeze until tw<tw_s
                    # If solid in generation layer, don't melt until tw > 0
                    # If ice fraction is between 0 and 1, also calculate dI regardless of tw
                    # if ((ice_frac_gen == 0) and (tw_layer_avg < tw_s)) or ((ice_frac_gen == 1) and (tw_layer_avg > 273.15)):
                    if (ice_frac >= 1.0) and (tw_bot >= 273.15) and (tw_top != tw_bot):
                        # Melting
                        wgt1 = (273.15 - tw_bot) / (tw_top - tw_bot)
                        rh_avg = rh_bot + wgt1 * (rh_top - rh_bot) / 2
                        dt_avg = (273.15 - tw_bot) / 2
                        dpk = wgt1 * np.log(p_bot / p_top)
                        mye = e_melt * rh_avg
                        ice_frac += dpk * dt_avg / mye

                    elif ice_frac <= 0.0:
                        lll = 1
                        if tw_bot > tw_ice:
                            # No freezing
                            next  # break?
                        else:
                            # Refreezing if sufficiently cold
                            if tw_bot == tw_top:
                                wgt1 = 0.5
                            else:
                                wgt1 = (tw_ice - tw_bot) / (tw_top - tw_bot)
                            rh_avg = rh_bot + wgt1 * (rh_top - rh_bot) / 2
                            dt_avg = 273.15 - (tw_bot + tw_ice) / 2
                            dpk = wgt1 * np.log(p_bot / p_top)
                            mye = e_melt * rh_avg
                            ice_frac += dpk * dt_avg / mye

                    elif tw_bot <= 273.15:  # Need to check here - in Fortran it's tw_bot<=twmelt and tw_bot < tw_melt..weird)
                        # Refreezing with ice_frac between 0 and 1
                        rh_avg = (rh_bot + rh_top) / 2
                        dt_avg = 273.15 - (tw_bot + tw_top) / 2
                        dpk = np.log(p_bot / p_top)
                        mye = e_melt * rh_avg
                        ice_frac += dpk * dt_avg / mye
                    else:
                        # Melting with ice_frac between 0 and 1
                        if (tw_top != tw_bot):
                            wgt1 = (273.15 - tw_bot) / (tw_top - tw_bot)
                            wgt2 = 1.0 - wgt1
                            rh_avg = rh_top + wgt2 * (rh_bot - rh_top) / 2
                            dt_avg = (273.15 - tw_top) / 2
                            dpk = wgt2 * np.log(p_bot / p_top)
                            mye = e_melt * rh_avg
                            ice_frac += dpk * dt_avg / mye
                            ice_frac = min(1.0, max(ice_frac, 0.0))
                            if ice_frac <= 0.0:
                                # Ice has completely melted
                                if tw_bot > tw_ice:
                                    # No freezing
                                    next  # break?
                                else:
                                    wgt1 = (tw_ice - tw_bot) / (tw_top - tw_bot)
                                    dt_avg = 273.15 - (tw_bot + tw_ice) / 2
                            else:
                                dt_avg = (273.15 - tw_bot) / 2

                            rh_avg = rh_bot + wgt1 * (rh_top - rh_bot) / 2
                            dpk = wgt1 * np.log(p_bot / p_top)
                            mye = e_melt * rh_avg
                            ice_frac = + dpk * dt_avg / mye
                            # Constrain ice fraction to 0-1
                    ice_frac = min(1.0, max(ice_frac, 0.0))

                # Determine precip type
                if (ice_frac >= 0.85) and (lll != 0):
                    icep_r = 1
                    # Snow if lll == 0
                elif (ice_frac <= 0.04) and (tw[sfc_idx] < 273.15):
                    if ice_frac_gen == 0.0:
                        fzdz_r = 1
                    else:
                        fzra_r = 1
                elif (ice_frac > 0.04) and (ice_frac < 0.85) and (tw[sfc_idx] < 273.15):
                    # Freezing rain/ice pellet mix
                    icep_r = 0.5
                    fzra_r = 0.5

    return fzra_r, icep_r, fzdz_r


@njit(UniTuple(float64, 2)(float64[:], float64[:], float64[:]))
def bourgouin(heights, pressures, ta):
    """
    Bourgouin (2000) Algorithm Implementation

    This function implements the Bourgouin (2000) algorithm for diagnosing precipitation types
    (freezing rain and ice pellets) by calculating the positive and negative
    areas of warm and cold layers. It determines the degree of melting
    and refreezing of hydrometeors based on temperature and pressure profiles.

    Parameters:
        heights (array-like): Heights (meters) corresponding to the pressure levels. Must be ordered
                              from top to bottom (e.g., top of the atmosphere to the surface).
        pressures (array-like): Atmospheric pressures (hPa), ordered correspondingly with `heights`.
        ta (array-like): Temperature (Kelvin) at each pressure level.

    Returns:
        tuple: A tuple containing:
            - fzra_bo (float): Freezing rain indicator (fractional amount 0.-1.).
            - icep_bo (float): Ice pellets indicator (fractional amount 0.-1.).

    Key Notes:
    - This algorithm evaluates the vertical profile of temperatures to calculate:
        - Warm area (positive area where `ta > 0°C`).
        - Cold area (negative area where `ta < 0°C`).
    - Uses these areas to estimate the melting and refreezing of hydrometeors
    - Unlike Ramer and Baldwin methods, Bourgouin allows for mixtures of freezing rain and ice pellets.
      Returned values fzra_bo and icep_bo will therefore be a percentage between 0 and 1, and both may be non-zero.

    Bourgouin Algorithm Steps:
    1. Sorting Input Data:
       - Ensures the input arrays are ordered from top to bottom (lowest to highest pressure).
    2. Warm and Cold Area Calculation:
       - Integrates the warm and cold areas using temperature and pressure values.
    3. Melting and Refreezing Process:
       - Calculates the fraction of hydrometeors that melt in the warm layer.
       - Determines how much liquid water refreezes as ice pellets in the cold layer.
    4. Precipitation Type Decision:
       - Final precipitation type probabilities (`fzra_bo`, `icep_bo`) are derived based on
         the computed warm and cold areas and surface temperature.

    References:
    -  Bourgouin, P. (2000). A method to determine precipitation types. Weather and Forecasting, 15(5), 583-592.
    -  This implementation is based on the code used for online calculation of precipitation types in the CRCM5,
       see /home/giguere/CODE_MODELES/code_mrcc5/bourge1.f on neree
    """

    fzra_bo = 0.
    icep_bo = 0.
    # Cp_d = 1005   # J/(kg·K) - Specific heat capacity of dry air at constant pressure
    Rd = 287.058  # J/(kg·K) - Specific gas constant for dry air
    # g = 9.80665   # m/s2 - Gravitational acceleration

    m1 = 5.6   # J/kg
    m2 = 13.2  # J/kg
    f1 = 46.   # J/kg
    f2 = 66.   # J/kg
    fslope = 0.66

    # Make sure heights are sorted from top to bottom - idx -1 is surface
    if heights[0] < heights[-1]:
        heights = heights[::-1]
        pressures = pressures[::-1]
        ta = ta[::-1]

    nk = len(pressures)
    sfc_idx = nk - 1
    # top_idx = 0
    s = pressures / pressures[sfc_idx]

    # Factor for linear interpolation in the context of partial melting
    mfactor = 1 / (m2 - m1)

    wrk1 = np.zeros(nk)
    fsnow = np.zeros(nk + 1)
    fip = np.zeros(nk + 1)
    warm = 0
    wa = 0
    ca = 0
    ficetop = 0
    rip = 0
    riptop = 0

    for k in np.arange(1, nk - 1):
        wrk1[k] = np.log((s[k + 1] + s[k]) / (s[k] + s[k - 1]))

    wrk1[nk - 1] = np.log((1.0 + s[nk - 1]) / (s[nk - 1] + s[nk - 2]))

    # In original code, fsnow for first 2 levels = 1, fip = 0.
    # not appropriate here where we may have only a few vertical levels and
    # the top levels may not be very high up
    fsnow[0] = 1.0
    fip[0] = 0.0
    fice = 1
    wa = ca = rip = warm = 0.0
    for idx in np.arange(1, nk):
        if pressures[idx] < 200:
            fsnow[idx + 1] = 1
            fip[idx + 1] = 0
        else:
            if ta[idx] > 273.15:

                # Warm layer
                if warm == 0:
                    # Start of the warm layer
                    warm = 1
                    ficetop = fice
                    riptop = rip
                # Reduction of total warm area due to the cold area above
                if ca > 0:
                    wa = max(0, wa - rip * ca)
                area = Rd * (ta[idx] - 273.15) * wrk1[idx]
                wa += area

                # If wa < m1, warm area too small for melting - don't change fice
                # If wa > m2, area sufficient for complete melting
                # Otherwise, partial melting - linear interpolation between m1 and m2
                area = min(1, max(0, 1 - (wa - m1) * mfactor))
                # Melt snow (fice) and ice pellets (rip)
                fice = ficetop * area
                rip = riptop * area
                # Forget about above cold layer
                ca = 0
            elif wa > .00001:
                # Cold layer below warm layer
                if warm == 1:
                    # Start of cold layer
                    warm = 0
                    riptop = rip
                area = Rd * (273.15 - ta[idx]) * wrk1[idx]
                ca += area

                seuil1 = f1 + fslope * wa
                seuil2 = f2 + fslope * wa
                # Refreezing
                area = min(1, max(0, (ca - seuil1) / (seuil2 - seuil1)))
                # Make ice pelles from available liquid water fraction
                rip = riptop + (1 - fice - riptop) * area

            fsnow[idx + 1] = fice
            if fice > 0.9999:
                fip[idx + 1] = 0.
            else:
                fip[idx + 1] = rip / (1 - fice)

    # Fractions at the lowest layer near the surface
    fsnow = fsnow[-1]
    fip = fip[-1]

    fliq = 1. - fsnow
    icep_bo = fliq * fip
    frain = fliq * (1 - fip)
    if ta[sfc_idx] < 273.15:
        fzra_bo = frain

    return fzra_bo, icep_bo


@vectorize([float64(float64)])
def saturation_vapor_pressure(temperature):
    '''
    Calculate saturation vapor pressure (hPa) from temperature (°C)
    '''
    return 6.112 * np.exp(17.67 * temperature / (temperature + 243.5))


@vectorize([float64(float64, float64)])
def mixing_ratio(part_pres, pressure):
    '''
    Calculate mixing ratio from partial pressure and total pressure
    Pressures must be in same units (i.e., both hPa or both Pa)
    '''
    epsilon = 0.6219800858985514
    return epsilon * part_pres / (pressure - part_pres)


@vectorize([float64(float64)])
def mixing_ratio_from_specific_humidity(spec_hum):
    '''
    Calculate mixing ratio from specific humidity
    Formula from [Salby1996]_ pg. 118 (metpy docs)
    '''
    return spec_hum / (1 - spec_hum)


@vectorize([float64(float64)])
def dewpoint(e):
    '''
    Calculate the ambient dewpoint given the vapor pressure.
    Accepts vapor pressure e in hPa
    Returns dewpoint in deg C
    '''
    val = np.log(e / 6.112)
    # return 0. * units.degC + 243.5 * units.delta_degC * val / (17.67 - val)
    return 0. + 243.5 * val / (17.67 - val)


@vectorize([float64(float64, float64, float64)])
def relative_humidity_from_specific_humidity(specific_humidity, temperature, pressure):
    '''
    Calculate the relative humidity (0-1) from specific humidity (unitless).
    Accepts temperature in K, pressure in hPa
    '''
    e_s = saturation_vapor_pressure(temperature - C2K)
    # mixing_ratio(e_s, pressure) is the saturation mixing ratio
    rh = mixing_ratio_from_specific_humidity(specific_humidity) / mixing_ratio(e_s, pressure)
    return rh


@vectorize([float64(float64, float64)])
def dewpoint_from_relative_humidity(temperature, rh):
    '''
    Calculate dewpoint from RH and temperature
    Accepts temperature in K, RH 0-1
    Returns dewpoint in deg C
    '''
    return dewpoint(rh * saturation_vapor_pressure(temperature - C2K))


@vectorize([float64(float64, float64, float64)])
def Tw_nws(T, Td, P):
    '''
    Calculate wet bulb temperature (Tw) from temperature (T) and dew point (Td) (deg C), and pressure (hPa)

    Tw is calculated using 10 iterations.
    Code from the U.S. National Weather Service (NWS) retrieved from
    https://github.com/Unidata/MetPy/issues/409#issuecomment-348599375
    adapted as vectorized function
    '''
    #   set constants
    c1 = 0.0091379024
    c2 = 6106.396
    f = 0.0006355

    if Td >= T:
        Td = T

    #   calculate saturation vapor pressures using the
    #   Bolton (1980) form of the Clausius-Clapeyron Equation
    es = saturation_vapor_pressure(T)
    #   calculate dewpoint vapor pressures
    ed = saturation_vapor_pressure(Td)
    #   compute dewpoint depression
    dewptDep = (T - Td)
    #   clip to avoid divide-by-zero
    # dewptDep = where(less_equal(dewptDep, 0.0), 0.00001, dewptDep)
    if dewptDep <= 0:
        dewptDep = 0.1
    #   s is an intermediate in the Tw calculation
    s = (es - ed) / (dewptDep)

    #   convert T and Td to K
    tK = T + C2K
    tdK = Td + C2K
    #   calculate first guess Tw
    tWK = ((tK * f * P) + (tdK * s)) / ((f * P) + s)
    #       where f is the constant Cp/0.622Lv
    #    Solve for tW iteratively by attempting an energy balance
    #    Ten steps should be sufficient
    for i in np.arange(0, 11, 1):
        #       calculate wet bulb vapor pressures
        ew = saturation_vapor_pressure(tWK - C2K)
        #       calculate difference values (after Iribarne and Godson (1981))
        de = (f * P * (tK - tWK)) - (ew - ed)
        #       take derivative of difference value w.r.t. Tw to find zero value of function
        der = (ew * (c1 - (c2 / tWK ** 2))) - (f * P)
        #       calculate next guess of tW
        tWK = tWK - (de / der)

    return tWK - C2K


@guvectorize([(float64[:], float64[:], float64[:], float64[:], float64,
               float64, float64, float64, float64, float64[:], float64[:])],
             "(p), (p),(p),(p),(),(),(),(),(),(m)->(m)", nopython=True)
def run_algorithms(height, pressure, ta, hus, tas, huss, zs, ps, pr, dummy, out):
    """
    Takes arrays at vertical profiles at one point of height (m), pressure (Pa), temperature (K), specific humidity (0-1), surface temperature (K),
    surface specific humidity (0-1), surface elevation (m), surface pressure (Pa), and precipitation amount (mm)

    Applies various precipitation type algorithms on these fields.
    """

    # Initialise all precip types as 0
    fzraBaldwin = fzdzBaldwin = prrpBaldwin = 0.0
    fzraBourgouin = prrpBourgouin = 0.0
    fzraRamer = prrpRamer = fzdzRamer = 0.0

    # Minimum precipitation rate 1 mm/day =0.001 m / (86400 s) (x density 1000 kg m-3 to get a flux)= 1/86400 kg m-2 s-1
    # and land fraction > 0 and (lf > 0)
    if (pr >= (1 / 86400)) and (tas < 283.15):
        # Take only pressure levels at or above the surface
        # Add 2 m data into pressure level data and sort by pressure to order arrays from highest to lowest level
        # First value in array is data at highest altitude (lowest pressure)

        plevs = np.append(ps, pressure)
        plevs_order = plevs.argsort()
        plevs = plevs[plevs_order]
        p_above_ground = np.where(plevs[plevs <= ps])[0]
        plevs = plevs[p_above_ground]  # [::-1]
        ta = np.append(tas, ta)[plevs_order][p_above_ground]  # [::-1]
        hus = np.append(huss, hus)[plevs_order][p_above_ground]  # [::-1]
        heights = np.append(zs, height)[plevs_order][p_above_ground] - zs

        # Convert from Pa to hPa
        pressures = plevs / 100

        rh = relative_humidity_from_specific_humidity(hus, ta, pressures)
        td = dewpoint_from_relative_humidity(ta, rh) + 273.15
        tdd = ta - td
        # Wet bulb temperature
        tw = Tw_nws(ta - 273.15, td - 273.15, pressures) + 273.15

        # Baldwin
        if min(tdd) < 6:
            # NO interpolation
            # Baldwin - arrays from bottom to top
            fzraBaldwin, prrpBaldwin, fzdzBaldwin = baldwin(pressures[::-1], heights[::-1], ta[::-1], tw[::-1], tdd[::-1], tdd_pcp=6.)

        # Ramer - arrays from bottom to top
        if max(rh) >= 0.80:
            fzraRamer, prrpRamer, fzdzRamer = ramer(pressures[::-1], ta[::-1], tw[::-1], rh[::-1], rh_pcp=0.80)

        # Bourgouin
        if max(ta) >= 273.15:
            fzraBourgouin, prrpBourgouin = bourgouin(heights, pressures, ta)

    # Set output variables
    prfrBaldwin = fzraBaldwin + fzdzBaldwin
    prfrRamer = fzraRamer + fzdzRamer
    prfrBourgouin = fzraBourgouin

    output_vars = [prfrBaldwin, prrpBaldwin,
                   prfrBourgouin, prrpBourgouin,
                   prfrRamer, prrpRamer]

    n = 0
    for output_var in output_vars:
        out[n] = output_var * pr
        n += 1
