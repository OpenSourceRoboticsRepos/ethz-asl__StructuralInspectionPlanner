#!/bin/bash
# Headless demo: start a private roscore, the koptplanner service node with the scenario's
# parameter file, then the scenario request node. The request node reads the bundled STL mesh,
# calls the "inspectionPath" service and writes request/visualization/inspectionScenario.m.
# Prints "[demo] RESULT: PASS|FAIL".
PORT=${ROS_MASTER_PORT:-11362}
export ROS_MASTER_URI=http://localhost:${PORT}
source /catkin_ws/devel/setup.bash
export ROS_HOSTNAME=localhost
WS=/catkin_ws/src/StructuralInspectionPlanner
SCEN=${1:-hoaHakanaia}
[ "$SCEN" = "all" ] && SCEN="hoaHakanaia solarPlant bigBen"
TIMEOUT=${DEMO_TIMEOUT:-1200}

roscore -p "$PORT" >/tmp/roscore.log 2>&1 &
for i in $(seq 1 30); do rosparam list >/dev/null 2>&1 && break; sleep 1; done

overall=0
for s in $SCEN; do
  case $s in
    hoaHakanaia) launch=hoaHakanaia.launch ;;
    bigBen)      launch=bigBen.launch ;;
    solarPlant)  launch=solarPlant.launch ;;
    *) echo "[demo] unknown scenario $s"; exit 2 ;;
  esac
  echo "================ [demo] scenario: $s ================"
  rm -f $WS/request/visualization/inspectionScenario.m $WS/koptplanner/data/tourlength.m
  roslaunch koptplanner $launch >/tmp/plan_$s.log 2>&1 &
  LPID=$!
  for i in $(seq 1 30); do rosservice list 2>/dev/null | grep -q inspectionPath && break; sleep 1; done
  t0=$(date +%s)
  timeout "$TIMEOUT" rosrun request "$s"
  rc=$?
  t1=$(date +%s)
  kill -INT $LPID 2>/dev/null; wait $LPID 2>/dev/null
  echo "---- planner log (excerpt) ----"
  grep -E "ITERATION|time|Error|ERROR|response" /tmp/plan_$s.log | sed 's/\x1b\[[0-9;]*m//g' | tail -12
  echo "---- report.log ----"; cat $WS/koptplanner/data/report.log
  M=$WS/request/visualization/inspectionScenario.m
  if [ $rc -eq 0 ] && [ -s "$M" ]; then
    python3 - "$M" "$s" "$((t1-t0))" "$WS/koptplanner/data/tourlength.m" <<'PY' || overall=1
import sys, re, math
txt = open(sys.argv[1]).read()
path = re.search(r"inspectionPath = \[(.*?)\];", txt, re.S).group(1).strip().splitlines()
pts = [[float(v) for v in l.strip().rstrip(';').split(',')] for l in path if l.strip()]
cost = float(re.search(r"inspectionCost = ([^;]+);", txt).group(1))
nfac = len([l for l in re.search(r"meshX = \[(.*?)\];", txt, re.S).group(1).strip().splitlines() if l.strip()])
L = sum(math.sqrt(sum((x-y)**2 for x, y in zip(a[:3], b[:3]))) for a, b in zip(pts, pts[1:]))
print(f"[demo] {sys.argv[2]}: facets={nfac} path_waypoints={len(pts)} geometric_length={L:.2f} m "
      f"reported_cost={cost:.2f} wall_time={sys.argv[3]} s")
ok = len(pts) >= 2 and math.isfinite(cost) and cost > 0 and nfac > 0
# tourlength.m: one row "cost, elapsed_ms" per improvement of the tour over the iterations
try:
    hist = [float(l.split(',')[0].replace('length=[', '')) for l in open(sys.argv[4]).read().split('];')[0].splitlines() if l.strip()]
    print(f"[demo] {sys.argv[2]}: tour cost over iterative viewpoint resampling: initial={hist[0]:.2f} "
          f"final={hist[-1]:.2f} ({100*(1-hist[-1]/hist[0]):.1f}% reduction, {len(hist)} improvements)")
    ok = ok and hist[-1] <= hist[0] and abs(hist[-1] - cost) < 1e-2 * cost
except Exception as e:
    print("[demo] could not parse tourlength.m:", e); ok = False
sys.exit(0 if ok else 1)
PY
    if [ -d /out ]; then cp "$M" /out/inspectionScenario_$s.m; cp $WS/koptplanner/data/tourlength.m /out/tourlength_$s.m 2>/dev/null; fi
  else
    echo "[demo] $s: request node failed (rc=$rc)"; overall=1
  fi
done
kill %1 2>/dev/null
[ $overall -eq 0 ] && echo "[demo] RESULT: PASS" || echo "[demo] RESULT: FAIL"
exit $overall
