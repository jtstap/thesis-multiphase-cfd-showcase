# Two-phase CFD of slurry flow in pipelines

**MSc thesis, TU Delft (2025), with Boskalis and Van Oord. Can a two-fluid CFD model be trusted to predict dense sand–water flow in dredging pipelines, and where does it fall short?**

| | |
| --- | --- |
| **What** | Euler–Euler two-fluid simulations of turbulent sand–water slurry in a horizontal pipe, above the limit deposit velocity. The model is benchmarked against theory and experiments. |
| **My role** | Simulation set-up, verification, the full parameter study, the workflow scripts, post-processing and analysis. |
| **Stack** | OpenFOAM v2412 in an Apptainer container on WSL2, Bash, ParaView, Python for analysis. |
| **Result** | The model reproduces the trends across velocity, concentration and particle size, with a carried numerical uncertainty of ±4 % on the mean pressure gradient. It deviates more for coarse particles and dense slurries. |
| **Used by** | The simulation set-up and a technical report were delivered to Boskalis and Van Oord as a basis for their future modelling work. |

The code and case files are in a private repository, because they belong to a confidential industry project. This page describes the question, the method and the results.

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

The model itself: Euler–Euler two-fluid equations with kinetic theory of granular flow for the particle phase and buoyancy-corrected k–ε turbulence, in a periodic (cyclic) pipe section driven at a fixed bulk velocity.

## Results

- **Trends are right.** Across bulk velocity, solids concentration and particle size, the model follows the same trends as theory and experiments.
- **Deviations grow with coarse particles and dense slurries.** The model predicts too little stratification (sand stays too well mixed) and over-predicts the pressure gradient. That error grows with velocity, concentration and particle size.
- **Settling controls particle support, not turbulence.** From fine to coarse sand, the ratio of settling velocity to turbulent velocity fluctuations rises about six times, while the turbulence intensity changes by only about 2 %. So how close the flow is to dropping its particles is set by settling, not by turbulence.
- **The wall matters most.** In a sensitivity study, the wall specularity coefficient was the main lever on the pressure gradient (up to 50–60 % at high velocity). Particle–particle restitution mattered less (about 10 %), and particle–wall restitution hardly at all above the limit deposit velocity.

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

---

© 2025–2026 Jelle Stap. Code and case files are confidential and not included.
