#!/bin/bash
# OSRR headless demo for EmaroLab/smartwatches_apps (NepWearAmi). See the Dockerfile header.
set -u
source /opt/ros/kinetic/setup.bash
export ROS_MASTER_URI=http://localhost:${ROS_PORT:-11734} ROS_HOSTNAME=localhost
W=/tmp/osrr; mkdir -p $W; export OSRR_PACKETS=$W/packets.txt
G="./gradlew --offline --no-daemon -I /opt/osrr/init.gradle -Dorg.gradle.workers.max=3"
cd /opt/NepWearAmi
res=PASS; fail() { echo "[demo] step failed: $*"; res=FAIL; }

echo "[demo] 1/4 static APK checks"
/opt/osrr/verify_apks.sh || fail "APK checks"

echo "[demo] 2/4 wear app on the JVM (Robolectric): SensorEvents -> Wearable messages"
$G :wear:testDebugUnitTest > $W/wear_test.log 2>&1 || fail "wear Robolectric test"
grep -E "\[wear\]|PASSED|FAILED|Exception|Error|BUILD" $W/wear_test.log | head -30
[ -s $OSRR_PACKETS ] || fail "no wear packets"

echo "[demo] 3/4 phone app on the JVM: Wearable messages -> TCP 8080 (test's own server)"
$G :mobile:testDebugUnitTest -Dosrr.ownServer=true > $W/phone_test1.log 2>&1 || fail "phone test (own server)"
grep -E "\[phone\]|PASSED|FAILED|Exception|Error|BUILD|expected" $W/phone_test1.log | head -20

echo "[demo] 4/4 phone app -> py_sockets ros_server.py (EmaroLab) -> ROS topics"
roscore -p ${ROS_PORT:-11734} > $W/roscore.log 2>&1 &
for i in $(seq 30); do rostopic list >/dev/null 2>&1 && break; sleep 1; done
(cd /opt/py_sockets/src && exec python ros_server.py > $W/ros_server.log 2>&1) &
SRV=$!
sleep 2
rostopic echo -p /wearami_acc  > $W/acc.csv  2>/dev/null &
E1=$!
rostopic echo -p /wearami_gyro > $W/gyro.csv 2>/dev/null &
E2=$!
sleep 3
$G :mobile:testDebugUnitTest > $W/phone_test2.log 2>&1 || fail "phone test (ROS server)"
grep -E "\[phone\]|PASSED|FAILED|Exception|Error|BUILD" $W/phone_test2.log | head -20
sleep 2
kill $E1 $E2 $SRV 2>/dev/null; sleep 1; kill -9 $SRV 2>/dev/null
pkill -f rosmaster; pkill -f roscore; wait 2>/dev/null
nacc=$(($(wc -l < $W/acc.csv) - 1)); ngyro=$(($(wc -l < $W/gyro.csv) - 1))
sed 's/\\n/\n/g; s/\t/\n/g' $OSRR_PACKETS > $W/lines.txt
sent_a=$(grep -c '^a;' $W/lines.txt); sent_y=$(grep -c '^y;' $W/lines.txt)
echo "[demo] watch->phone samples: acc=$sent_a gyro=$sent_y (+1 zero 'a;000' sample before Start)"
echo "[demo] ROS /wearami_acc Pose msgs: $nacc, /wearami_gyro Pose msgs: $ngyro"
echo "[demo] first /wearami_acc messages (field.position.x,y,z):"
sed -n '2,5p' $W/acc.csv | awk -F, '{print "   "$2", "$3", "$4}'
echo "[demo] first accelerometer samples in prova.txt:"
head -3 /opt/py_sockets/src/prova.txt | sed 's/^/   /'
# exact value check: Pose x,y,z on ROS == the watch's float strings (in order, zero sample excluded)
match=$(python - $W/lines.txt $W/acc.csv $W/gyro.csv <<'PY'
import sys
L=[l.strip().split(';') for l in open(sys.argv[1]) if l[:2] in ('a;','y;')]
def ros(f): return [tuple(float(v) for v in r.split(',')[1:4]) for r in open(f).read().splitlines()[1:]]
A=[r for r in ros(sys.argv[2]) if r!=(0.0,0.0,0.0)]; Y=ros(sys.argv[3])
SA=[tuple(float(v) for v in l[2:5]) for l in L if l[0]=='a']; SY=[tuple(float(v) for v in l[2:5]) for l in L if l[0]=='y']
print("%d/%d %d/%d" % (sum(1 for a,b in zip(A,SA) if a==b), len(SA), sum(1 for a,b in zip(Y,SY) if a==b), len(SY)))
PY
)
echo "[demo] values identical to the watch samples (acc, gyro): $match"
[ "$match" = "$sent_a/$sent_a $sent_y/$sent_y" ] || fail "values differ"
[ "$nacc" -ge "$sent_a" ] && [ "$ngyro" -ge 1 ] || fail "ROS topics incomplete"
lost=$(( sent_a + 1 + sent_y - nacc - ngyro ))
echo "[demo] samples lost/garbled by the socket server: $lost"
echo "[demo] RESULT: $res"
[ $res = PASS ]
