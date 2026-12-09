# CLAUDE.md

## What this is

`smartwatches_apps` (EmaroLab, University of Genoa; author L. E. Coronado, June 2016) holds
**NepWearAmi**, the Android Studio project of the smartwatch interface used in
"Gesture-based robot control: Design challenges and evaluation with humans" (Coronado,
Villalobos, Bruno, Mastrogiovanni, ICRA 2017). There is no README.

- `NepWearAmi/wear`: Android Wear app (minSdk 21). `MainActivity` registers the accelerometer
  and gyroscope (`SENSOR_DELAY_GAME`), formats each sample as `a;<timestamp ns>;x;y;z` /
  `y;<timestamp ns>;x;y;z`, groups 10 samples per message and sends them with the Wearable
  `MessageApi` to the paired phone node on paths `/motion1` (acc) and `/motion4` (gyro, only if the
  "Gyro Data" check box is ticked). Start/Stop buttons enable/disable sending.
- `NepWearAmi/mobile`: phone app (minSdk 15). `ListenerService` (WearableListenerService)
  receives the messages and re-broadcasts them locally; `MainActivity.MessageReceiver` forwards
  each message over a plain TCP socket (`PrintStream.println`) to the PC whose IP is typed in the
  UI, **port 8080 hard-coded**. Start/Stop buttons send `start;000;0.0;0.0;0.0` /
  `stop;000;...`; while "Send data" is unchecked it sends `a;000;0.0;0.0;0.0` instead of data.
- The ROS side is NOT in this repo: it is `EmaroLab/py_sockets` (catkin package
  `wearami_sockets`, Python 2, rospy): `src/ros_server.py` listens on 8080 and publishes
  `geometry_msgs/Pose` (position = x,y,z) on `/wearami_acc` and `/wearami_gyro`;
  `src/sim_client.py` replays `src/prova.txt` (real watch accelerometer samples). The gesture
  recognition and robot controllers of the paper are not published with this repo.

## Build

Gradle wrapper 2.8, Android Gradle plugin 1.5.0 (`jcenter()`), compileSdk 23, build-tools
23.0.2, support libs 23.1.x, play-services 8.3.0, wearable 1.3.0. JDK 8. Needs the SDK
extras m2repositories (android r25, google r24) or Google's maven.

```
echo "sdk.dir=$ANDROID_HOME" > NepWearAmi/local.properties
cd NepWearAmi && ./gradlew assembleDebug assembleRelease
```
The wear APK is embedded in the mobile **release** APK (`res/raw/android_wear_micro_apk.apk`).

## Docker (replication, untracked files only)

- `Dockerfile`: ros:kinetic-ros-base-xenial + OpenJDK 8 + archived SDK zips (sha256-checked)
  + py_sockets@922d620 + Robolectric android-all 6.0.0; builds all APKs at image build time.
- `docker/init.gradle`: adds Maven Central before jcenter and the Robolectric tests of
  `docker/robolectric/<module>` to each module's test source set (no upstream file changed).
- `docker/robolectric/wear/.../WearPacketTest.java`: feeds SensorEvents (prova.txt acc +
  synthetic gyro) to the unmodified wear `MainActivity`, records `Wearable.MessageApi` calls,
  writes the messages to `$OSRR_PACKETS`.
- `docker/robolectric/mobile/.../PhoneForwardTest.java`: delivers those messages to the
  unmodified `ListenerService`, presses Start/Stop, lets `MainActivity` forward to
  127.0.0.1:8080 (own server with `-Dosrr.ownServer=true`, else py_sockets).
- `docker/verify_apks.sh`: aapt checks; `docker/run_demo.sh`: full demo, prints
  `[demo] RESULT: PASS|FAIL`.

```
docker build --progress=plain -t osrr/emarolab__smartwatches_apps:demo .
docker run --rm --cpus=3 --name osrr_smartwatch -e ROS_DOMAIN_ID=434 osrr/emarolab__smartwatches_apps:demo
```
No emulator is used (no KVM/GPU needed). The user studies with humans and the real robot
of the paper cannot be reproduced.
