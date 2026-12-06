# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Structural Inspection Planner (Bircher et al., ICRA 2015, "Structural inspection path planning via iterative viewpoint resampling with application to aerial robotics"). Given a triangular mesh (ASCII STL) of a structure, it computes a path for a rotorcraft (default) or fixed-wing UAV that views every facet under sensor constraints (FoV, pitch, min/max distance, incidence angle). It alternates two steps for `numIterations` iterations:
1. **Viewpoint sampling** per facet: a small QP (qpOASES) that places the viewpoint to minimise the connection distance to its tour neighbours, subject to visibility constraints.
2. **Tour optimisation**: pairwise connection costs (straight line, or RRT* around obstacles / Dubins-like fixed-wing paths) and a TSP solved by LKH-2.0.7.

Targeted ROS Indigo; ROS 1 catkin packages, no ROS 2.

## Layout (three catkin packages)

- `optec/` — bundled qpOASES (QP solver), built as a catkin library.
- `koptplanner/` — the planner node `plan` (`src/plan.cpp`), offering service `inspectionPath` (`srv/inspection.srv`: bounding box, required start/end poses, inspection facets, cuboid obstacles, incidence angle, min/max distance, numIterations → path, cost).
  - Vehicle model chosen at compile time in `include/koptplanner/plan.hpp` (`USE_ROTORCRAFT_MODEL` / `USE_FIXEDWING_MODEL`); `Rotorcraft.cpp`, `FixedWing.cpp`, `ptpPlanner.cpp` (RRT* in `include/planner_rrts`), LKH sources compiled into the binary from `include/LKH-2.0.7/SRC`.
  - Parameter YAMLs (camera FoV/pitch, speeds) per scenario: `koptParam.yaml`, `hoaHakanaiaParam.yaml`, `bigBenParam.yaml`, `solarPlantParam.yaml`; launch files in `launch/`.
  - Writes `data/report.log` and `data/tourlength.m` (cost history per improvement, timing).
- `request/` — client nodes `request` (uses `meshes/regularPlanes/rPlane.stl`), `hoaHakanaia`, `bigBen`, `solarPlant`; they read the STL, publish it for RViz, call the service and write `visualization/inspectionScenario.m` (path, cost, mesh) for `visualization/inspectionPathVisualization.m` (MATLAB).
- `utils/` — Python exporters (PX4, DJI, RotorS, trajectory) of the CSV/`.m` path.

## Build / run (native)

```sh
# in catkin_ws/src
catkin_make -DCMAKE_C_FLAGS_RELEASE=-O3 -DCMAKE_CXX_FLAGS_RELEASE=-O3   # see NDEBUG note below
roslaunch koptplanner hoaHakanaia.launch   # shell 1
rosrun request hoaHakanaia                 # shell 2
```

Dependencies: Eigen3, `tf`, `cmake_modules`, `octomap`, `octomap_msgs` (headers only), nav/shape/geometry/visualization msgs. RViz optional (topics `visualization_marker`, `viewpoint_marker`, `stl_mesh`, `scenario`, frame `/kopt_frame`).

**NDEBUG pitfall:** the code allocates inside `assert(...)` (e.g. `assert(line = (char*) malloc(80))` in the request nodes, `assert(par = malloc(...))` in `plan.cpp`). With standard Release flags (`-DNDEBUG`) these allocations disappear and the nodes segfault. Build without `-DNDEBUG`.

## Docker

- `Dockerfile` (root): `ros:melodic-ros-base-bionic`, builds the workspace without `-DNDEBUG`; entrypoint `docker/run_demo.bash`.
- `docker/run_demo.bash [hoaHakanaia|solarPlant|bigBen|all]`: starts a private roscore on `$ROS_MASTER_PORT` (default 11362), launches the planner with the scenario YAML, runs the request node, parses `inspectionScenario.m` and `tourlength.m`, prints facets / waypoints / cost and initial→final tour cost, then `[demo] RESULT: PASS|FAIL`. Mount `/out` to get the `.m` files.

```sh
docker build --progress=plain -t osrr/ethz-asl__structuralinspectionplanner:demo .
docker run --rm --name osrr_sip osrr/ethz-asl__structuralinspectionplanner:demo        # Hoa Hakanaia, ~15 s
docker run --rm --name osrr_sip -v $PWD/out:/out osrr/ethz-asl__structuralinspectionplanner:demo all
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/ethz-asl__structuralinspectionplanner:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/ethz-asl__structuralinspectionplanner:demo osrr/ethz-asl__structuralinspectionplanner:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
