# Original source

Repository: https://github.com/smakonin/EoC
Pinned revision: 8847f98c50eed892ef8abff656981ba5af9b1450
Original copyright (C) 2010–2011 Stephen Makonin and contributors. Original paper: Stephen Makonin, Philippe Pasquier, Lyn Bartram, "Elements of Consumption: An Abstract Visualization of Household Consumption," Smart Graphics, 2011, pp. 194–198.

The original Processing 1.5.1 code used MSAFluidSolver2D, with particle code credited to Memo Akten / MSA Visuals. The original package's LICENSE and per-file notices remain in OG; the Godot prototype independently implements a small projected grid solver and retains attribution. No third-party binaries are copied into Godot.

Source-derived mappings:
- EoC.pde: normal mode uses accumulated last-24h / historical daily mean, ceil; inverse mode uses instantaneous rate relative to historical positive mean plus 1.8 standard deviations, with maximum swarm population 32 per utility and minimum one for a valid baseline.
- ConsumptionData.pde: electricity is not a pulse channel and its inverse rate subtracts half the mean then floors at zero. Water and natural gas use pulse-rate values unadjusted.
- AlifeAgent.pde: electricity random walk, water smooth cubic Bezier motion, natural gas diagonal bounce. Hue 45°, 165°, 285° (electricity, water, gas). Canvas one includes sparks; canvas two uses bouncing swarm agents and no sparks.
- Canvas.pde: original grids 120 cells wide and 360 wide, fade .003, viscosity .0001, fixed solver dt .5. New prototype uses the 120×68 grid for both fluid modes and changed timestep/diffusion; numerical and visual parity remain future work.

## eco-vis
Repository: https://github.com/smakonin/eco-vis
Pinned revision: 789b115d6b2d914f75834997633351bcadb2550e
Original copyright (C) 2010–2011 Stephen Makonin and contributors; Leaves and Spiral code credits Stephen Makonin and Maryam H Kashani; original palette and framework credits retained. Original paper: Stephen Makonin, Maryam H Kashani and Lyn Bartram, "The Affect of Lifestyle Factors on Eco-Visualization Design," CGI 2012. Leaf source credits Andrew S. Glassner's Fall Leaves project. All per-file notices and licenses retained in OG-eco-vis.
The new local visual prototypes use source-derived palette values and display ideas, with independent Godot geometry. Autumn and Spring palettes, stippled leaf masks, all-appliance and selected-vs-explicit-total views are implemented. Exact original stippling, historical playback animation and numerical parity remain future work.
