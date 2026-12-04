#!/bin/bash
set -euo pipefail

# =============================================================================
# File: scripts/single_case_generator.sh
# Purpose: Create ONE ready-to-run OpenFOAM case by copying the clean template
#          and applying your chosen physics + mesh settings (no parameter sweeps).
# Audience: Engineers on Windows 11 + WSL2 Ubuntu 24.04 (basic Linux only).
# Runtime context: Run *inside* an Apptainer shell with OpenFOAM v2412 sourced.
#
#   apptainer shell openfoam2412_Compiled.sif   # image not included in this repository
#   source /usr/lib/openfoam/openfoam2412/etc/bashrc
#   cd <repository root>   # directory that contains V7_clean/ and scripts/
#   ./scripts/single_case_generator.sh
#
# HOW THIS SCRIPT FITS THE BIGGER PICTURE (global README tie-in)
# - This is the simplest case generator. It copies the baseline case (V7_clean)
#   into a new folder and edits a small set of dictionaries so you can mesh
#   (blockMesh), initialise (setFields if needed), and solve immediately.
# - For multi-case studies, use scripts/deployment.sh (the sweep-oriented tool).
#
# WHAT GETS MODIFIED IN THE NEW CASE
#   system/fvOptions                         → Ubar := (Ubar_ms 0 0)
#   0/alpha.particles, 0/alpha.water         → uniform internalFields (water = 1 - particles)
#   constant/phaseProperties                 → particles{ d <particle_diameter_m>; }
#   0/T.particles, 0/T.water                 → uniform internalFields := temperature_K
#   0/U.particles & 0/Theta.particles (wall) → specularityCoefficient := specularity
#   0/Theta.particles (wall)                 → restitutionCoefficient := e_wall
#   constant/turbulenceProperties.particles  → kineticTheoryCoeffs.e := e_pp
#   system/blockMeshDict                     → pipeDiameterTarget := pipe_diameter_m
#                                              refineLevel       := refine_level
#
# OUTPUT: A new folder <repository root>/<project_name>/ containing the modified case.
#         The script refuses to overwrite an existing folder of the same name.
#
# SAFE USER KNOBS (edit in the USER SETTINGS section below)
#   project_name, particle_diameter_um, temperature_K, pipe_diameter_m,
#   refine_level, alpha_particles, Ubar_ms, e_pp, e_wall, specularity.
#
# DO NOT CHANGE UNLESS YOU KNOW WHY
# - The sed/regex patterns: they are scoped to the intended keys and easy to
#   break. If you change case layout or dictionary structure, update patterns
#   carefully.
# - Base path ./V7_clean: adjust *only* if your clean case has a different name
#   (e.g. ./TEST_CODE). The script does not auto-detect.
#
# DEPENDENCIES
# - rsync, sed (GNU), bc. On Ubuntu 24.04:
#     sudo apt-get update && sudo apt-get install -y rsync bc
#
# NEXT STEPS AFTER GENERATION (typical)
#	cd <repository root>
#	cp scripts/blockscript.sh <project_name>
#   cd <project_name>
# 	./blockscript.sh 
#   twoPhaseEulerFoamGK >> log.simulation
# =============================================================================

################################################################################
# Single-Case OpenFOAM Generator (no sweeps)
# - Run this script from the repository root (where V7_clean resides).
# - It copies ./V7_clean to ./<project_name> and applies the settings below.
# - If ./<project_name> already exists, the script WARNs and exits (no overwrite).
#
# Dependencies: rsync, sed, bc
################################################################################

# ---------------------- USER SETTINGS (all single values) --------------------
# Formatting notes are given for each parameter. Adjust as needed.

# 1) Name of the case folder to create under the repository root
#    Why this default: placeholder to remind you to set your project name.
project_name="MyProjectName"  # string, target folder name; e.g. "Gillies_alpha0p19_U4p5", "TEST_RUN2"

# 2) Particle diameter in micrometres (µm)
#    Why this default: 90 µm is your small-particle baseline (from Gillies).
#    Formatting: number with optional decimal point using a dot, e.g. 90 or 90.5
particle_diameter_um="90"

# 3) Temperature in Kelvin (applied to T.water and T.particles)
#    Why this default: 297 K is your baseline (from Gillies).
#    Formatting: integer or decimal, e.g. 297 or 297.5
temperature_K="297"

# 4) Pipe diameter in metres (blockMeshDict: pipeDiameterTarget)
#    Why this default: 0.103 m (Gillies pipe); adjust to your geometry as needed.
#    Formatting: decimal with dot, e.g. 0.103
pipe_diameter_m="0.103"

# 5) Mesh refinement level (blockMeshDict: refineLevel)
#    Why this default: 2 is preferred working refinement for cases, see thesis chapter on mesh refinemnt.
#    Formatting: decimal or integer, e.g. 2 or 2.0
refine_level="2"

# 6) Alpha of particles (sets alpha.particles; alpha.water := 1 - alpha.particles)
#    Why this default: 0.19 is baseline for small particles (from Gillies).
#    Formatting: decimal in range 0 -> 1, e.g. 0.19
alpha_particles="0.19"

# 7) Mean velocity Ubar in m/s (system/fvOptions)
#    Why this default: 4.5 m/s is a central test condition (from Gillies).
#    Formatting: decimal with dot, e.g. 4.5
Ubar_ms="4.5"

# 8) Particle–particle restitution e (constant/turbulenceProperties.particles)
#    Why this default: 0.90 is your baseline. in range 0 -> 1
#    Formatting: decimal, e.g. 0.90
e_pp="0.90"

# 9) Particle–wall restitution coefficient (0/Theta.particles)
#    Why this default: 0.01 is your baseline wall restitution. in range 0 -> 1
#    Formatting: decimal, e.g. 0.01
e_wall="0.01"

# 10) Wall specularity coefficient (0/U.particles and 0/Theta.particles)
#     Why this default: 0.10 is your baseline wall slip setting. in range 0 -> 1
#     Formatting: decimal, e.g. 0.10
specularity="0.10"

# 11) Base case (relative to current working directory = repository root)
base_dir="./V7_clean"   # NOTE: If your folder is named something else, update this path.


# ---------------------- DO NOT EDIT BELOW ------------------------------------
# ---------------------- DO NOT EDIT BELOW ------------------------------------
# ---------------------- DO NOT EDIT BELOW ------------------------------------


target_root_dir="$(pwd)"
target_case_dir="${target_root_dir}/${project_name}"

# --- Dependency checks (as requested) ---
for cmd in rsync sed bc; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Missing dependency: $cmd (please install it and re-run)."
    exit 1
  fi
done

# --- Basic path checks ---
if [[ ! -d "$base_dir" ]]; then
  echo "Base directory not found: $base_dir"
  echo "Run this script from the repository root (which must contain V7_clean/)."
  exit 1
fi

if [[ -e "$target_case_dir" ]]; then
  echo "Target case folder already exists: $target_case_dir"
  echo "Refusing to overwrite. Choose a different project_name and re-run."
  exit 1
fi

# --- Helper: count decimals and compute with matching precision ---
# Given a numeric string X, returns the number of digits after the dot.
count_decimals() {
  local s="$1"
  if [[ "$s" == *.* ]]; then
    local frac="${s#*.}"
    echo "${#frac}"
  else
    echo "0"
  fi
}

# Convert micrometres to metres, emitting a fixed-point decimal whose scale
# equals (decimals_in_um + 6), preserving user's precision (no scientific notation).
um_to_m_decimal() {
  local um="$1"
  local dec_um
  dec_um="$(count_decimals "$um")"
  local scale=$(( dec_um + 6 ))
  echo "$(bc -l <<< "scale=${scale}; ${um}/1000000")"
}

# Compute (1 - alpha) with the same number of decimals as alpha input.
one_minus_with_same_precision() {
  local a="$1"
  local dec_a
  dec_a="$(count_decimals "$a")"
  echo "$(bc -l <<< "scale=${dec_a}; 1 - (${a})")"
}

# --- Your exact working sed patterns bundled as functions ---

modify_velocity() {
  local case_dir="$1"
  local velocity="$2"
  local file="$case_dir/system/fvOptions"
  echo "Updating Ubar -> (${velocity} 0 0)"
  sed -i -E \
    '/^[[:space:]]*\/\//! s|^([[:space:]]*Ubar[[:space:]]*)\([^)]*\)([[:space:]]*;)|\1('"$velocity"' 0 0)\2|g' \
    "$file"
  grep -n 'Ubar' "$file" || true
}

modify_alpha_fields() {
  local case_dir="$1"
  local alpha="$2"
  local alpha_water
  alpha_water="$(one_minus_with_same_precision "$alpha")"
  echo "Setting alpha.particles=${alpha}, alpha.water=${alpha_water}"
  sed -i "s|internalField.*|internalField   uniform   $alpha;|"       "$case_dir/0/alpha.particles"
  sed -i "s|internalField.*|internalField   uniform   $alpha_water;|" "$case_dir/0/alpha.water"
}

update_phase_properties_diameter() {
  local case_dir="$1"
  local d_m="$2"
  local file="$case_dir/constant/phaseProperties"
  echo "Setting particle diameter d = ${d_m} m (phaseProperties)"
  sed -i -E '/particles[[:space:]]*\{/,/^\}/ s|(^[[:space:]]*d[[:space:]]+)[0-9.eE+-]+;|\1'"$d_m"';|' "$file"
}

modify_temperature() {
  local case_dir="$1"
  local temp="$2"
  echo "Setting T.water = T.particles = ${temp} K"
  for phase in particles water; do
    local file="$case_dir/0/T.$phase"
    sed -i "s|internalField.*|internalField       uniform $temp;|" "$file"
  done
}

modify_specularity() {
  local case_dir="$1"
  local spec="$2"
  echo "Setting specularityCoefficient = ${spec}"
  sed -i -E "s/(specularityCoefficient)[[:space:]]+[0-9.]+/\1   $spec/" \
      "$case_dir/0/U.particles" \
      "$case_dir/0/Theta.particles"
}

modify_ewall() {
  local case_dir="$1"
  local ew="$2"
  echo "Setting restitutionCoefficient (wall) = ${ew}"
  sed -i -E "s/(restitutionCoefficient)[[:space:]]+[0-9.]+/\1   $ew/" \
      "$case_dir/0/Theta.particles"
}

modify_epp() {
  local case_dir="$1"
  local e_pp="$2"
  echo "Setting kineticTheoryCoeffs.e (e_pp) = ${e_pp}"
  sed -i -E "s/^([[:space:]]*e[[:space:]]+)[0-9.eE+-]+([[:space:]]*;)([[:space:]]*\/\/.*)?$/\1$e_pp\2\3/" \
      "$case_dir/constant/turbulenceProperties.particles"
}

set_pipe_diameter() {
  local case_dir="$1"
  local diameter="$2"
  local file="$case_dir/system/blockMeshDict"
  sed -i "s|pipeDiameterTarget\s\+.*;|pipeDiameterTarget   $diameter;|" "$file"
  echo "Set pipeDiameterTarget = ${diameter} m"
}

set_refinement() {
  local case_dir="$1"
  local refine="$2"
  local file="$case_dir/system/blockMeshDict"
  sed -i "s|refineLevel\s\+.*;|refineLevel          $refine;|" "$file"
  echo "Set refineLevel = ${refine}"
}

# --- Summary ---
echo "Planned single-case generation:"
echo "  project_name           = ${project_name}"
echo "  particle_diameter_um   = ${particle_diameter_um} µm -> will convert to metres"
echo "  temperature_K          = ${temperature_K} K"
echo "  pipe_diameter_m        = ${pipe_diameter_m} m"
echo "  refine_level           = ${refine_level}"
echo "  alpha_particles        = ${alpha_particles} (alpha.water = 1 - alpha.particles)"
echo "  Ubar_ms                = ${Ubar_ms} m/s"
echo "  e_pp                   = ${e_pp}"
echo "  e_wall                 = ${e_wall}"
echo "  specularity            = ${specularity}"
echo

# --- Create target and copy base ---
echo "Copying base case: ${base_dir} -> ${target_case_dir}"
rsync -a --info=progress2 "${base_dir}/" "${target_case_dir}/"

# --- Apply edits in the new case ---
# Convert diameter to metres in fixed-point with preserved precision
d_m="$(um_to_m_decimal "$particle_diameter_um")"

modify_velocity              "$target_case_dir" "$Ubar_ms"
modify_alpha_fields          "$target_case_dir" "$alpha_particles"
update_phase_properties_diameter "$target_case_dir" "$d_m"
modify_temperature           "$target_case_dir" "$temperature_K"
modify_specularity           "$target_case_dir" "$specularity"
modify_ewall                 "$target_case_dir" "$e_wall"
modify_epp                   "$target_case_dir" "$e_pp"
set_pipe_diameter            "$target_case_dir" "$pipe_diameter_m"
set_refinement               "$target_case_dir" "$refine_level"

echo
echo "Done. New case created at: ${target_case_dir}"
echo "You can now run your usual preprocessing/solver pipeline inside that folder."
