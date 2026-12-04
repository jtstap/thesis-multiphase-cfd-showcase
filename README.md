# Two-phase CFD of slurry flow in pipelines

**MSc thesis, TU Delft (2025), with Boskalis and Van Oord. Can a two-fluid CFD model be trusted to predict dense sand–water flow in dredging pipelines, and where does it fall short?**

| | |
| --- | --- |
| **What** | Euler–Euler two-fluid simulations of turbulent sand–water slurry in a horizontal pipe, above the limit deposit velocity. The model is benchmarked against theory and experiments. |
| **My role** | Simulation set-up, verification, the full parameter study, the workflow scripts, post-processing and analysis. |
| **Stack** | OpenFOAM v2412 in an Apptainer container on WSL2, Bash, ParaView, Python for analysis. |
| **Result** | The model reproduces the trends across velocity, concentration and particle size, with a carried numerical uncertainty of ±4 % on the mean pressure gradient. It deviates more for coarse particles and dense slurries. |
| **Used by** | The simulation set-up and a technical report were delivered to Boskalis and Van Oord as a basis for their future modelling work. |

This repository holds the case template, the workflow scripts and the full thesis ([`docs/thesis.pdf`](docs/thesis.pdf)). The custom solver is not included: it is part of a confidential industry project. This page describes the question, the method, the results and how the code is organised.

---

## The question

Dredging companies pump sand and water through long pipelines. The pressure gradient decides how much pumping power that takes. Engineers mostly use (semi-)empirical theory for this, which is fast but gives no detail on *where* the sand sits in the pipe.

A two-fluid CFD model can give that detail. The question was whether it is reliable enough to use:

- Does it give stable, steady predictions of the pressure gradient, the solids concentration profile and the velocity profile?
- Where does it agree with theory and experiments, and where does it not?

## Approach: verification before validation

A CFD result is only worth comparing with experiments once you know the numbers are not an artefact of the mesh or the time step. So every run had to pass a certification protocol before it counted:

- **Boundedness:** volume fractions stay between 0 and 1.
- **Conservation:** the total amount of solids in the pipe stays constant.
- **Time step:** the Courant condition holds for *both* phases.
- **Steady state:** the pressure-gradient statistics are taken on a stationary window that is detected automatically, not picked by eye.

From this came a minimal, robust numerical recipe, and a mesh and time-step study that gives every result an uncertainty band: **±4 %** on the mean pressure gradient and **±6 %** on its 95th-percentile tails.

<p align="center">
  <img src="docs/figures/mesh-independence.png" width="800" alt="Mean pressure gradient and its 95th percentile against mesh refinement factor, levelling off inside the ±4 % and ±6 % bands">
  <br>
  <em>Mesh study: mean pressure gradient (left) and its 95th percentile (right) against the refinement factor, with the ±4 % and ±6 % bands. The production mesh uses refinement level 2. (Thesis Fig. 3.2)</em>
</p>

The model itself: Euler–Euler two-fluid equations with kinetic theory of granular flow for the particle phase and buoyancy-corrected k–ε turbulence, in a periodic (cyclic) pipe section driven at a fixed bulk velocity.

<p align="center">
  <img src="docs/figures/mesh-cross-section.png" width="420" alt="Structured multi-block mesh of the circular pipe cross-section">
  <br>
  <em>The parametric pipe mesh: a structured multi-block cross-section with three radial zones and grading towards the wall. (Thesis Fig. 4.1)</em>
</p>

## Results

The model is validated against the pipe-loop experiments of Gillies et al. (2004): sand of 90 µm and 270 µm in a 103 mm pipe.

- **Trends are right.** Across bulk velocity, solids concentration and particle size, the model follows the same trends as theory and experiments.

<p align="center">
  <img src="docs/figures/pressure-gradient-vs-velocity.png" width="800" alt="Pressure gradient against bulk velocity: simulation points, Gillies et al. experimental data and empirical model curves">
  <br>
  <em>Pressure gradient against bulk velocity for fine sand (d<sub>50</sub> = 90 µm, C<sub>vs</sub> = 0.19, D = 103 mm): simulations (open circles), the experiments of Gillies et al. (2004) and the empirical models (Wilson 4-component, Fuhrböter, Durand, ELM) as set out by Miedema (2019). (Thesis Fig. 5.6)</em>
</p>

- **Deviations grow with coarse particles and dense slurries.** The model predicts too little stratification (sand stays too well mixed) and over-predicts the pressure gradient. That error grows with velocity, concentration and particle size.

<p align="center">
  <img src="docs/figures/concentration-profiles.png" width="560" alt="Solids concentration against height in the pipe: simulation lines and experimental points for two concentrations">
  <br>
  <em>Solids concentration over the pipe height for fine sand at U<sub>bulk</sub> = 3 m/s and C<sub>vs</sub> = 0.19 and 0.29: simulation (lines) against the measurements of Gillies et al. (2004) (points). (Thesis Fig. 5.1)</em>
</p>

- **Settling controls particle support, not turbulence.** From fine to coarse sand, the ratio of settling velocity to turbulent velocity fluctuations rises about six times, while the turbulence intensity changes by only about 2 %. So how close the flow is to dropping its particles is set by settling, not by turbulence.
- **The wall matters most.** In a sensitivity study, the wall specularity coefficient was the main lever on the pressure gradient (up to 50–60 % at high velocity). Particle–particle restitution mattered less (about 10 %), and particle–wall restitution hardly at all above the limit deposit velocity.

<p align="center">
  <img src="docs/figures/wall-parameter-sensitivity.png" width="900" alt="Three panels of pressure gradient against bulk velocity, with bands showing the spread over wall specularity, particle–particle restitution and particle–wall restitution">
  <br>
  <em>Spread in the pressure gradient when varying (a) wall specularity, (b) particle–particle restitution and (c) particle–wall restitution, for fine sand at C<sub>vs</sub> = 0.29. Lines are the base case; bands show the min–max over the variants. (Thesis Fig. 5.10)</em>
</p>

**Conclusion.** With certified numerics and the uncertainty bands, the model is a robust *trend* tool for design above the limit deposit velocity. For general questions, the established theoretical models hold up surprisingly well. CFD earns its cost when you need detail that theory can't give, such as concentration profiles or wall loads.

**Next steps the thesis suggests:** better modelling of upward solids transport (dispersion, lift) and of near-wall interactions; the split of wall loads and radial force budgets; large-diameter pipes at a fixed Reynolds number; and mixed particle sizes.

**Scope.** One particle size per run, RANS turbulence, a hydraulically smooth wall, a small pipe diameter, and flow above the limit deposit velocity.

---

## The workflow

A parameter study means many cases that must differ only in what you intend to change. I automated every step, so a case is generated, meshed, run and post-processed the same way each time:

| Step | What the tooling does |
| --- | --- |
| **Generate** | One script creates a case from a clean, annotated template. It writes each physical parameter (particle size, concentration, bulk velocity, pipe diameter, wall coefficients, temperature) into every file that needs it, so the files never contradict each other. |
| **Mesh** | A parametric pipe mesh. You set the diameter and a refinement level; the cell counts are computed inside the mesh definition. A batch script finds every case, meshes it and checks mesh quality, with a log per case. |
| **Run** | A containerised OpenFOAM build (Apptainer), so every run uses the same solver version and build on any machine. |
| **Post-process** | One command checks which cases finished, runs the post-processing and collects the pressure gradients of all cases into a single CSV for analysis. |
| **Organise** | Folder names encode the parameters, so a sweep sorts itself and scripts can read the parameters back from the path. |

The template, the scripts and a step-by-step manual were written so that an engineer with basic Linux skills and little OpenFOAM experience can go from zero to a finished simulation. That handover package was part of what I delivered.

## What's in this repository

```
├── V7_clean/            case template (OpenFOAM v2412); the system/ files carry inline notes
│   ├── 0/               initial and boundary conditions
│   ├── constant/        phase, thermophysical and turbulence properties
│   └── system/          parametric blockMeshDict, controlDict, fvOptions, fvSchemes,
│                        fvSolution, foamPostProcessDict
├── scripts/
│   ├── single_case_generator.sh        create one case with the chosen parameters
│   ├── blockscript.sh                  blockMesh + checkMesh for every case below the current folder
│   └── check_and_postprocess_cases.sh  run status, postProcess, pressure gradients → CSV
└── docs/
    ├── thesis.pdf
    └── figures/
```

**Not included:** the custom solver `twoPhaseEulerFoamGK` (a modified `twoPhaseEulerFoam`) and the Apptainer image `openfoam2412_Compiled.sif` that contains it. With stock OpenFOAM v2412 you can generate and mesh a case, but not run it.

## Running a case

Run everything from the repository root, inside the container, with OpenFOAM sourced. The scripts need `rsync`, GNU `sed` and `bc`.

```bash
apptainer shell openfoam2412_Compiled.sif        # image placed in the repository root
source /usr/lib/openfoam/openfoam2412/etc/bashrc

# 1. Set the parameters in the USER SETTINGS block, then generate the case
./scripts/single_case_generator.sh               # creates ./<project_name>/

# 2. Mesh it
cd <project_name> && ../scripts/blockscript.sh   # writes log.blockmesh and log.checkmesh

# 3. Solve (needs the solver from the image)
twoPhaseEulerFoamGK | tee -a log.simulation

# 4. Post-process all cases from the repository root
cd .. && ./scripts/check_and_postprocess_cases.sh all
# → simulation_status.txt, postprocess_logs.txt, pressure_gradients.csv
```

`check_and_postprocess_cases.sh` calls `apptainer exec` itself. It looks for the image in the repository root, or wherever the `SIF_IMAGE` environment variable points.

---

## Acknowledgements

This project is part of SSB Project 36 of Stichting Speurwerk Bagger and builds on earlier research in that project by Thijs Schouten and Tariq Shajahan.

## References

- **Experimental data:** R. G. Gillies, C. A. Shook and J. Xu (2004), "Modelling heterogeneous slurry flows at high velocities", *The Canadian Journal of Chemical Engineering* 82(5), 1060–1065. [doi:10.1002/cjce.5450820523](https://doi.org/10.1002/cjce.5450820523)
- **Empirical pressure-gradient models:** S. A. Miedema (2019), *Slurry Transport: Fundamentals, a Historical Overview and the Delft Head Loss & Limit Deposit Velocity Framework*, 2nd edition. [doi:10.5074/t.2019.002](https://doi.org/10.5074/t.2019.002)

The full reference list is in the [thesis](docs/thesis.pdf).

## Licence and citation

The case template and scripts are released under the [MIT License](LICENSE). You may use, copy and adapt them, as long as you keep the copyright notice and licence text. The licence does not cover the thesis PDF or the figures in `docs/`, and it does not cover the custom solver, which is not included here.

If you use this work, please cite the thesis:

> J. T. Stap (2025). *Computational Modelling and Benchmarking Two-Phase CFD Models for Turbulent Slurry Flow in Horizontal Pipelines Above LDV.* MSc thesis, Delft University of Technology.

---

© 2025–2026 Jelle Stap. The custom solver is confidential and not included.
