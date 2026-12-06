---
venue: ICRA
year: 2015
repo: ethz-asl__StructuralInspectionPlanner
url: https://github.com/ethz-asl/StructuralInspectionPlanner
commit: 7f4d851
paper: Structural inspection path planning via iterative viewpoint resampling with application to aerial robotics
languages: C, C++ (LKH, qpOASES, ROS nodes); MATLAB only for plotting
ros: "ROS 1 Melodic (upstream: Indigo)"
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/run_demo.bash
base_image: ros:melodic-ros-base-bionic
gpu_required: "no"
data: bundled (STL meshes of Hoa Hakanaia, solar power plant, Big Ben)
demo: private roscore + koptplanner service + request node for the paper's Hoa Hakanaia scenario (optionally solarPlant, bigBen); checks path, cost and cost reduction over 20 resampling iterations
run_command: docker build --progress=plain -t osrr/ethz-asl__structuralinspectionplanner:demo . && docker run --rm --name osrr_sip osrr/ethz-asl__structuralinspectionplanner:demo [all]
result: success
result_detail: "Hoa Hakanaia 225 facets: 452-waypoint path, tour cost 1808.12 -> 1126.88 (-37.7%) in 6.2 s; solarPlant 278 facets cost 1952 -> 1302; bigBen 526 facets cost 2060 -> 809; PASS"
fixes: added missing ros-melodic-octomap/octomap-msgs (headers included by planner); build without -DNDEBUG because malloc is done inside assert() (request nodes segfaulted); ROS_MASTER_URI exported before sourcing setup.bash
image_size: 1.32 GB
build_minutes: 2
work_minutes: 25
date: "2026-12-04"
---

## Summary

The structural inspection planner (koptplanner + qpOASES "optec" + LKH TSP solver) builds under ROS Melodic in Docker and runs the paper's scenarios headlessly. The default container run plans the full inspection path for the Hoa Hakanaia statue mesh (225 facets) in ~6 s and the demo checks the produced path, its cost and that the iterative viewpoint resampling reduced the tour cost (1808 -> 1127). All three bundled scenarios (Hoa Hakanaia, solar power plant, Big Ben) pass with `all`.

## Repository

- Three catkin packages: `optec` (qpOASES), `koptplanner` (service node `plan`, service `inspectionPath`, rotorcraft model compiled in by default, RRT* + LKH-2.0.7 sources compiled into the binary), `request` (client nodes `request`, `hoaHakanaia`, `bigBen`, `solarPlant` that read an ASCII STL, call the service and write `visualization/inspectionScenario.m`).
- Per-scenario parameter YAMLs and launch files in `koptplanner/`; meshes in `request/meshes/`.
- Upstream: ROS Indigo, no Dockerfile, visualization via RViz or MATLAB script (not needed for the demo).
- `utils/` Python exporters to PX4/DJI/RotorS (not exercised).

## Steps

1. Read README, CMakeLists, `plan.cpp`, request nodes. All meshes bundled; no MATLAB needed for planning.
2. Dockerfile on `ros:melodic-ros-base-bionic` (oldest ROS 1 distro with maintained images) with Eigen, tf, cmake_modules, msgs; `catkin_make`.
   - Build error: `TriangleObject.hpp:17: fatal error: octomap/octomap.h: No such file or directory` -> added `ros-melodic-octomap ros-melodic-octomap-msgs` (header-only use, as listed in README).
3. Demo script `docker/run_demo.bash`: roscore on port 11362, `roslaunch koptplanner <scenario>.launch`, `rosrun request <scenario>`, parse outputs.
   - `profile.d/10.roslaunch.sh: ROS_MASTER_URI: unbound variable` -> dropped `set -u`, export ROS_MASTER_URI before sourcing.
   - Request node `Segmentation fault` immediately: the STL reader does `assert(line = (char *) malloc(MaxLine = 80));`, which disappears under `-DNDEBUG` (Release, also forced by `set(CMAKE_BUILD_TYPE Release)` in koptplanner; `plan.cpp` does the same for the LKH buffers). Fixed in the Dockerfile with `-DCMAKE_C_FLAGS_RELEASE=-O3 -DCMAKE_CXX_FLAGS_RELEASE=-O3` (no upstream file edited).
   - Python 3.6 in bionic has no `math.dist` -> replaced in the check.
4. Added parsing of `koptplanner/data/tourlength.m` (cost after each improvement) to report initial/final tour cost; PASS requires a finite positive cost, >= 2 waypoints, final <= initial and consistency between service cost and history.
5. Ran default (Hoa Hakanaia) and `all`. Results deterministic across two runs (same cost 1126.88).

## Result

```
================ [demo] scenario: hoaHakanaia ================
[ INFO] Calculation time was:  6200 ms   (LKH 5309 ms, viewpoint sampling 815 ms)
Number of facets: 225   Range: (4, 8)m   Iterations: 20
[demo] hoaHakanaia: facets=225 path_waypoints=452 geometric_length=251.51 m reported_cost=1126.88 wall_time=12 s
[demo] hoaHakanaia: tour cost over iterative viewpoint resampling: initial=1808.12 final=1126.88 (37.7% reduction, 11 improvements)
[demo] RESULT: PASS
```

With `all` (1 min total):
```
[demo] solarPlant: facets=278 path_waypoints=558 geometric_length=525.96 m reported_cost=1301.86 wall_time=15 s   (initial 1952.11)
[demo] bigBen: facets=526 path_waypoints=1054 geometric_length=713.88 m reported_cost=809.13 wall_time=31 s       (initial 2060.45)
[demo] RESULT: PASS
```
(cost is the planner's tour cost, i.e. travel time with the rotorcraft speed/yaw-rate limits from the YAML.)

## How to reproduce

```sh
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/ethz-asl__StructuralInspectionPlanner.git
cd ethz-asl__StructuralInspectionPlanner
docker build --progress=plain -t osrr/ethz-asl__structuralinspectionplanner:demo .
docker run --rm --name osrr_sip osrr/ethz-asl__structuralinspectionplanner:demo            # Hoa Hakanaia
docker run --rm --name osrr_sip -v $PWD/out:/out osrr/ethz-asl__structuralinspectionplanner:demo all   # all 3, .m files to ./out
```
Logs: `/data/ecervera/replication_scratch/ethz-asl__StructuralInspectionPlanner/` (build.log, run_default.log, run_all.log, out/).

## Limitations / notes

- ROS Melodic instead of Indigo; no RViz/MATLAB visualization in the container (the `.m` outputs can be plotted with `request/visualization/inspectionPathVisualization.m` in MATLAB/Octave outside).
- Only the default rotorcraft model was built; the fixed-wing model requires editing `plan.hpp` (compile-time switch), not done to avoid touching upstream files.
- The generic `request` node uses `rPlane.stl` with the default `koptParam.yaml`; not part of the demo (the paper scenarios are covered).
- Coverage is guaranteed by construction (one viewpoint per facet satisfying constraints); the demo does not independently re-verify visibility.
- Cost values are not compared numerically against the paper's tables (different hardware/version); qualitative behaviour (monotone cost reduction across resampling iterations) matches.
- CPU only; no GPU needed.
