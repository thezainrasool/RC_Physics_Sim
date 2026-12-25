# Reproducing v0.3

Run the following from the extracted root using the README environment. The two standard builds, flight cases, plots and tests work offline after installation. A comparable timing run sets OPENBLAS_NUM_THREADS to 1.

```sh
python builder/build_aircraft.py planes/aeroscout_s2.yaml --fly all
python builder/build_aircraft.py planes/rascal.yaml
python builder/plots.py aircraft/aeroscout_s2
python builder/convergence.py planes/aeroscout_s2.yaml --out validation/convergence.csv
python builder/sensitivity.py
python -m pytest builder -q
```

### Resolution and solver

The YAML analysis keys spanwise and chordwise are subdivisions per segment, including mirrored sections. The sample has 6 wing, 2 horizontal tail and 1 fin segments. 30 × 12 × 9 = 3,240. Change these integers and rebuild for other designs. The study uses fixed levels and a default 2% MAC wake core. Pass --wake when changing this assumption. Panel count varies with geometry. The model holds an N × N double precision matrix and a factorization, so allow at least 16 N² bytes plus workspace.

The NumPy batch solver uses AeroSandbox's cambered mesh and horseshoe kernel. It solves six nondimensional rate perturbations (±0.01 in pb/2V, qc/2V, rb/2V) plus ±2° incidence in one factorization. Residual is the maximum normal velocity error divided by speed. Legacy settings are checked against the original AeroSandbox solver. Uniform spacing avoids concentrating tiny panels at control breakpoints. A finite core replaces only cross-surface wake terms. It regularizes close encounters and remains a modelling assumption. The legacy cosine result is retained because the low algebraic residual alone failed to reveal a grid-sensitive answer.

```sh
python builder/convergence.py planes/aeroscout_s2.yaml --spacing cosine --core 1e-8 --wake 0 --out validation/cosine.csv
python builder/convergence.py planes/aeroscout_s2.yaml --spacing mixed --core 1e-8 --wake 0 --out validation/uniform.csv
python builder/convergence.py planes/aeroscout_s2.yaml --spacing uniform --core 1e-12 --wake 0 --out validation/grid.csv
```

Since v0.7.1, lifting-surface CL and Cm below 4° come directly from the coupled VLM, plus AeroBuildup's fuselage increment, and hand back to the sectional model by 10° with a smoothstep. This removes a low-Re NeuralFoil (Ncrit 9) kink near zero local alpha that had doubled the Rascal's near-zero static margin. The drag polar is shifted by the resulting induced-drag change (e = 0.8). Outside that core, the full minus isolated VLM difference in the midpoint and slope at ±2° corrects AeroBuildup lift and pitching moment. The slope increment saturates as 0.2 tanh(alpha/0.2) in radians. Results blend to flat-plate forces from 15° to 20°. A tabulated control fade, an approximate induced differential drag contribution to yaw with assumed efficiency 0.8, and VLM damping supplement the model. The 2% convergence target applies to the three damping derivatives. Recheck other configurations independently.

Use analysis.speeds_mps to change the strictly increasing grid. The reference speed is included automatically. End values are held outside the grid. prop_mass_kg controls propeller inertia only. Account for component weight in components as before. size_m gives the length, width and height of a uniform box centred at the given position. Optional gear settings are spring_n_m, damping_ns_m and rolling_friction. The default contact coefficients remain estimates. The APC curve is a fourth-order fit to the [manufacturer's 6x4E computation](https://www.apcprop.com/files/PER3_6x4E.dat) at 16,000 rpm over J = 0 to 0.8. Higher-J windmilling is extrapolated. This is a proxy for the unmeasured sample propeller.

### External comparisons

```sh
python builder/section_check.py --xfoil xfoil
python builder/benchmark.py
```

The first optional command requires a working XFOIL 6.99 executable. The Debian build in the test environment trapped floating-point exceptions at startup of viscous analysis. It was run with non-trapping IEEE arithmetic for that process. Only completed polar rows are paired. A missing point is left blank in sections.csv. NeuralFoil large and XFOIL use the same NACA 2412 coordinates, free transition, Ncrit 9, and Mach 0. NeuralFoil is trained on XFOIL output, so this comparison gauges agreement between codes only.

The benchmark fetches three hash-checked XML files from [ArduPilot's Rascal directory](https://github.com/ArduPilot/ardupilot/tree/master/Tools/autotest/aircraft/Rascal) or accepts --source pointing to a local copy with Engines/. The bundled project contains no third-party Rascal XML. A temporary copy disables the reference TCP input. The generated airframe uses [SIG's manual](https://www.lindinger.at/media/3c/3a/92/1629366791/9768803_FR_Manuel.pdf) for span, area and length. Loaded mass 14.5 lb and tail areas match the simulator reference. This mass exceeds the manual's 11–13 lb range. Airfoil, mass split, control geometry and mounting angles are estimates.

Both cases initialize at 250 ft AGL. Clean stall is the lowest speed that supports weight over a 4°–20° static sweep at 0.25° spacing. Neutral trim solves aerodynamic lift equal to weight and zero aerodynamic pitch moment at neutral elevator, neglecting thrust and axial balance. Peak roll is the largest absolute body roll rate during the first 0.5 seconds at full aileron from 16 m/s, zero angle of attack and zero throttle. These are standardized comparisons, not performance promises. The independent threshold is 20% per metric. The three additional sensitivity trials progressively substitute the reference loaded inertia, aileron moment slope and approximate near-zero pitch law into temporary XML. These trials never change the generated aircraft or count toward acceptance.

### Evidence audit

Run `python builder/acceptance.py` from the project root after regenerating the evidence. This checks saved results separately from software regression tests. The v0.3 preview deliberately reports two misses and exits 1 on the Rascal comparison. The benchmark and study CSVs are snapshots, so regenerate them after editing aircraft settings. The release PDF summarizes the packaged baseline.
