#!/bin/bash
# =============================================================================
# File: scripts/blockscript.sh
# Purpose: Bulk pre-processing helper — find OpenFOAM cases under the current
#          directory and run `blockMesh` then `checkMesh` in each case.
# - Pre-processing step before running the solver on each case.
# - Assumes a standard case layout: <case>/system, <case>/0, <case>/constant.
# - You typically copy `V7_clean` → make your own project folder → run this here.
#
# WHAT IT DOES
# - Recursively searches from the current directory for files named `blockMeshDict`.
# - For each hit, infers the case directory (two levels above: <case>/system/blockMeshDict).
# - Runs `blockMesh` and `checkMesh` in that case, capturing logs locally as:
#       log.blockmesh    and    log.checkmesh
#
# SAFE USER KNOBS (you may edit)
# - `exception_cases=( ...)` : list of case paths (relative to where you run)
#   that you want to skip because they’re already meshed or intentionally excluded.
#   Example: exception_cases=("CaseA" "experiments/CaseB")
#
# PREREQUISITES
# - Run inside the Apptainer container that contains OpenFOAM v2412 + your custom libs.
# - The current working directory should be the parent under which your case folders live.
#
# USAGE EXAMPLES (WSL2)
#   # From the repository root (where V7_clean/ and scripts/ live; place the
#   # .sif image here as well — it is not included in this repository):
#   # 1) Copy the clean case and adjust variables you need:
#   cp -r V7_clean MyProject
#   # 2) Enter MyProject and execute this script *inside* the container:
# 		apptainer shell openfoam2412_Compiled.sif
# 		source /usr/lib/openfoam/openfoam2412/etc/bashrc
# 		cd MyProject && ../scripts/blockscript.sh

#
# OUTPUTS
# - For each case processed: `log.blockmesh` and `log.checkmesh` inside that case folder.
# - Console summary lines indicating success/failure per case.
#
# NOTES & PITFALLS
# - This script does not source OpenFOAM; the container environment provides it.
# - The `find` pattern expects standard naming: <case>/system/blockMeshDict.
# - If your case layout differs, adapt locally.
#
# REFERENCES
# - See global README for how this step connects to solving and post-processing.
# =============================================================================

base_dir="$(pwd)"
echo "📦 Starting mesh generation and checks in $base_dir..."

# Optional: list relative paths of case directories to skip.
# Examples:
#   exception_cases=("CaseA" "series/Run_02")
exception_cases=(

)

# Search for each case's blockMeshDict (typically at <case>/system/blockMeshDict)
# and loop over the results.
find "$base_dir" -type f -name "blockMeshDict" | while read bmd; do
    # Derive the case directory: two levels up from .../system/blockMeshDict → <case>
    case_dir=$(dirname "$(dirname "$bmd")")
    # Make a relative name for user-friendly printing
    rel_case="${case_dir#$base_dir/}"

    # If this case is listed in the exceptions, skip it.
    if printf '%s\n' "${exception_cases[@]}" | grep -qx "$rel_case"; then
        echo "⏩ Skipping (already meshed): $rel_case"
        continue
    fi

    echo "🔧 Processing case: $rel_case"
    (
        # Enter the case; if this fails, abort this subshell with an error.
        cd "$case_dir" || { echo "❌ Could not enter $case_dir" >&2; exit 1; }

        # Run blockMesh and log everything. If blockMesh fails, exit with error.
        blockMesh > log.blockmesh 2>&1 && \
        echo "✔ blockMesh OK in $rel_case" || \
        { echo "❌ blockMesh FAILED in $rel_case" >&2; exit 1; }

        # Run checkMesh and log everything. Its failure is treated as a warning.
        checkMesh > log.checkmesh 2>&1 && \
        echo "✔ checkMesh OK in $rel_case" || \
        echo "⚠️  checkMesh failed in $rel_case"
    )
done

echo "✅ Mesh generation and checking completed."
