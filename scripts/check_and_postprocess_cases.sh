#!/bin/bash
# =============================================================================
# File: scripts/check_and_postprocess_cases.sh
# Purpose: Automate post-processing for OpenFOAM parametric studies: check run
#          completion, execute `postProcess`, and scrape pressure gradient data
#          into a CSV summary.
# Audience: Engineers on Windows 11 running WSL2 Ubuntu 24.04 (basic Linux); also
#           usable on HPC/module environments. 
# Runtime context:
# - Preferred interactive workflow: open an Apptainer shell, then source FOAM:
#       apptainer shell openfoam2412_Compiled.sif   # image not included in this repository
#       source /usr/lib/openfoam/openfoam2412/etc/bashrc
#   After that, run this script from the directory above your cases.
# - This script *also* invokes `postProcess` via `apptainer exec` internally for
#   the scraping step. The `.sif` path is controlled by the `sif_image` variable.
#
# HOW THIS SCRIPT FITS THE BIG PICTURE
# - Typical pipeline after solving: gather completion status, generate post-processed
#   fields using a provided dict, and extract the latest pressure gradient from
#   each case's solver log for comparison across runs.
# - Works with a hierarchy where each case contains `system/`, `0/`, `constant/`.
#
# WHAT IT DOES
# 1) Initializes/clears output files: a status summary, a post-process log, and
#    a CSV (`pressure_gradients.csv`).
# 2) Finds case directories by locating subfolders named `0` and operating per-case.
# 3) Modes (choose one argument):
#    - check       : report latest time directory per case
#    - postprocess : run `postProcess -dict system/foamPostProcessDict -time <latest>`
#    - scrape      : parse `log.simulation` for `pressure gradient = <value>` and
#                    append `alpha, velocity, dpdx_kPa_per_m, case` to the CSV
#    - all         : run all three steps
# 4) Skips cases that are missing expected files and logs warnings.
#
# SAFE USER KNOBS (edit to match your setup)
# - sif_image : path to Apptainer image. Defaults to openfoam2412_Compiled.sif in
#   the repository root (not included); override with the SIF_IMAGE variable:
#       SIF_IMAGE=/path/to/openfoam2412_Compiled.sif ./scripts/check_and_postprocess_cases.sh all
# - module_name : only relevant if your environment uses `module load`. On WSL2,
#   this may not exist; see NOTES below.
# - foamPostProcessDict : the script expects `system/foamPostProcessDict` in each case.
#
# DO NOT CHANGE UNLESS YOU KNOW WHY
# - Directory discovery via `find ... -name "0"` and the numeric sort for `latest_time`.
# - The regex patterns used to extract alpha/velocity from case paths.
# - The absolute-value conversion when reporting dp/dx in kPa/m.
#
# INPUT ASSUMPTIONS
# - Each case writes a `log.simulation` containing lines like:
#       pressure gradient = <value>
#   where `<value>` is in Pa/m. The script converts this to kPa/m and takes |value|.
# - Case naming convention embeds parameters:
#   - alpha in path:  .../alpha_<VALUE>/...
#   - velocity in path: .../U_<VALUE>/...
#   (Numbers may use `p` in place of decimal point, e.g. `0p10`.)
#
# OUTPUTS
# - simulation_status.txt : completion status with latest time per case
# - postprocess_logs.txt  : combined logs from `postProcess`
# - pressure_gradients.csv: CSV with columns `alpha,velocity,dpdx_kPa_per_m,case`
#
# USAGE EXAMPLES
# - Inside an Apptainer shell (recommended for WSL2):
#       apptainer shell openfoam2412_Compiled.sif   # image not included in this repository
#       source /usr/lib/openfoam/openfoam2412/etc/bashrc
#       cd <repository root>   # parent of your case folders
#       ./scripts/check_and_postprocess_cases.sh all
#
# NOTES & PITFALLS
# - `module load` is included for environments that use Environment Modules.
#   On WSL2, you likely do NOT have `module`; running it would error. If so either
#   ensure Modules are installed or comment/remove the `module load` line locally.
# - Ensure `system/foamPostProcessDict` exists in each case you want to post-process.
# - The CSV uses absolute dp/dx values in kPa/m; change only if your analysis requires sign.
#
# REFERENCES
# - Global README for repository workflow and case setup.
# - Thesis reference where pressure-gradient reporting is defined.
# =============================================================================

# --- CONFIGURATION ---
base_dir="$(pwd)"  # Use current directory dynamically
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"  # absolute, so it survives the per-case cd below
sif_image="${SIF_IMAGE:-$repo_root/openfoam2412_Compiled.sif}"
# module_name="2023r1" # Needed for running on HPC via slurm
csv_output="$base_dir/pressure_gradients.csv"
summary_file="$base_dir/simulation_status.txt"
log_file="$base_dir/postprocess_logs.txt"

# --- INITIALIZATION ---
: > "$summary_file"     # Clear summary log
: > "$log_file"         # Clear post-process log
: > "$csv_output"       # Clear pressure gradient CSV

# --- ARGUMENT HANDLING ---
mode="$1"
if [[ -z "$mode" ]]; then
    echo "Usage: $0 {check|postprocess|scrape|all}"
    exit 1
fi

# --- LOAD MODULES ---
module load "$module_name"

# --- TRAVERSE CASES ---
find "$base_dir" -type d -name "0" | while read zero_dir; do
    case_dir=$(dirname "$zero_dir")
    rel_path=${case_dir#$base_dir/}
    case_name=$(echo "$rel_path" | sed 's|/|_|g' | sed 's/\./p/g')

    cd "$case_dir" || continue

    # Extract latest time numerically (directories named as numbers)
    latest_time=$(ls -1d [0-9]* 2>/dev/null | sort -n | tail -n1)

    # --- STEP 1: CHECK COMPLETION ---
    if [[ "$mode" == "check" || "$mode" == "all" ]]; then
        if [[ -n "$latest_time" ]]; then
            echo "$case_name - Completed - Time $latest_time" | tee -a "$summary_file"
        else
            echo "$case_name - No time directories found" | tee -a "$summary_file"
        fi
    fi

    # --- STEP 2: POSTPROCESS ---
    if [[ "$mode" == "postprocess" || "$mode" == "all" ]]; then
        if [[ -n "$latest_time" ]]; then
            echo "Post-processing $case_name at time $latest_time..." | tee -a "$log_file"
            apptainer exec "$sif_image" \
                bash -lc "source /usr/lib/openfoam/openfoam2412/etc/bashrc && \
                          cd '$case_dir' && \
                          postProcess -dict system/foamPostProcessDict -time $latest_time" \
                >> "$log_file" 2>&1
        else
            echo "$case_name - Skipped post-process (no time directories found)" | tee -a "$log_file"
        fi
    fi

    # --- STEP 3: SCRAPE PRESSURE GRADIENT ---
    if [[ "$mode" == "scrape" || "$mode" == "all" ]]; then
        sim_log="$case_dir/log.simulation"
        if [[ -f "$sim_log" ]]; then
            gradient_line=$(grep "pressure gradient =" "$sim_log" | tail -n 1)
            dpdx_pa_per_m=$(echo "$gradient_line" | grep -oP "pressure gradient = \K[-0-9.eE]+")

            if [[ -n "$dpdx_pa_per_m" ]]; then
                # Convert to absolute value in kPa/m (|Pa/m| / 1000)
                dpdx_kpa_per_m=$(awk "BEGIN { printf \"%.6f\", ${dpdx_pa_per_m#-} / 1000 }")

                # Extract velocity and alpha from path if present (placeholders otherwise)
                velocity=$(echo "$case_dir" | grep -oP "U_\K[0-9p]+")
                alpha=$(echo "$case_dir" | grep -oP "alpha_\K[0-9p]+")

                velocity=${velocity:-N/A}
                alpha=${alpha:-N/A}

                echo "$alpha,$velocity,$dpdx_kpa_per_m,$rel_path" >> "$csv_output"
                echo "Logged: alpha=$alpha, velocity=$velocity, dpdx=$dpdx_kpa_per_m kPa/m"
            else
                echo "Warning: No valid pressure gradient found in $sim_log"
            fi
        else
            echo "Warning: Missing log.simulation in $case_dir"
        fi
    fi

done

# --- SUMMARY ---
echo -e "\nSummary written to: $summary_file"
echo "Postprocess logs written to: $log_file"
echo "Pressure gradients written to: $csv_output"
