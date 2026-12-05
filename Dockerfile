# StructuralInspectionPlanner (Bircher et al., ICRA 2015) -- headless replication image.
#
# Upstream targets ROS Indigo (Ubuntu 14.04); this image uses ROS Melodic (Ubuntu 18.04),
# the oldest ROS 1 distro with maintained Docker images, and builds the three catkin
# packages (optec = qpOASES, koptplanner = planner service node, request = scenario clients).
#
# Build:
#   docker build --progress=plain -t osrr/ethz-asl__structuralinspectionplanner:demo .
# Run the demo (Hoa Hakanaia statue scenario from the paper, rotorcraft model, 20 iterations):
#   docker run --rm --name osrr_sip osrr/ethz-asl__structuralinspectionplanner:demo
# Other bundled scenarios (argument = request node: hoaHakanaia | bigBen | solarPlant | all):
#   docker run --rm --name osrr_sip osrr/ethz-asl__structuralinspectionplanner:demo all
# Copy the generated MATLAB/Octave result files out:
#   docker run --rm --name osrr_sip -v $PWD/out:/out osrr/ethz-asl__structuralinspectionplanner:demo
# ROS master runs inside the container on port ${ROS_MASTER_PORT} (default 11362).
FROM ros:melodic-ros-base-bionic

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential libeigen3-dev \
        ros-melodic-tf ros-melodic-cmake-modules ros-melodic-visualization-msgs \
        ros-melodic-nav-msgs ros-melodic-shape-msgs ros-melodic-geometry-msgs \
        ros-melodic-octomap ros-melodic-octomap-msgs \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /catkin_ws
COPY optec        /catkin_ws/src/StructuralInspectionPlanner/optec
COPY koptplanner  /catkin_ws/src/StructuralInspectionPlanner/koptplanner
COPY request      /catkin_ws/src/StructuralInspectionPlanner/request
# NOTE: the code allocates memory inside assert(), e.g. assert(line = (char*) malloc(80)),
# so it must be compiled WITHOUT -DNDEBUG (the default Release flags would drop the malloc
# and the request nodes segfault). Keep -O3 but override the Release flags.
RUN . /opt/ros/melodic/setup.sh && catkin_make -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_FLAGS_RELEASE=-O3 -DCMAKE_CXX_FLAGS_RELEASE=-O3 -j"$(nproc)"

COPY docker/run_demo.bash /run_demo.bash
RUN chmod +x /run_demo.bash
ENV ROS_MASTER_PORT=11362
ENTRYPOINT ["/run_demo.bash"]
CMD ["hoaHakanaia"]
