---
venue: ICRA
year: 2017
repo: EmaroLab__smartwatches_apps
url: https://github.com/EmaroLab/smartwatches_apps
commit: 181a720
paper: "Gesture-based robot control: Design challenges and evaluation with humans"
languages: Java (Android / Android Wear); companion ROS side in Python 2
ros: ROS 1 Kinetic (companion EmaroLab/py_sockets server; the apps themselves have no ROS)
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/init.gradle, docker/verify_apks.sh, docker/run_demo.sh, docker/robolectric/wear/.../WearPacketTest.java, docker/robolectric/mobile/.../PhoneForwardTest.java
base_image: ros:kinetic-ros-base-xenial
gpu_required: "no"
data: bundled (py_sockets/src/prova.txt, real smartwatch accelerometer recording; gyroscope synthetic)
demo: builds the wear and phone APKs with the 2015 toolchain (Gradle 2.8, AGP 1.5.0, SDK 23, build-tools 23.0.2), checks them with aapt, runs the unmodified watch and phone classes on the JVM (Robolectric) and streams watch IMU messages through the phone code over TCP into the EmaroLab py_sockets ROS server
run_command: docker build --progress=plain -t osrr/emarolab__smartwatches_apps:demo . && docker run --rm --cpus=3 --name osrr_smartwatch -e ROS_DOMAIN_ID=434 osrr/emarolab__smartwatches_apps:demo
result: partial
result_detail: "4 APKs built unmodified (mobile/wear debug+release, wear micro-app embedded), 5/5 aapt checks; Robolectric: watch app packed 200 acc + 200 gyro SensorEvents into 40 Wearable messages, phone app forwarded them over TCP and py_sockets ros_server.py published 201 /wearami_acc + 200 /wearami_gyro Pose msgs, values 200/200 + 200/200 identical, 0 lost; upstream ExampleUnitTest passes; gesture recognition, robot control and user studies not reproducible"
fixes: archived SDK zips (platform-23 r03, build-tools 23.0.2, android m2repository r25, google m2repository r24) with sha256; i386 libs for 32-bit aapt; Maven Central added before jcenter via init script; no emulator, unmodified app classes driven in Robolectric 3.1.4 (offline android-all + shadows jars; javax.microedition classes added because AGP 1.5's mockable android.jar lacks opengles.GL; activity only created and WatchViewStub measured off-window to avoid a StackOverflowError); Wearable.MessageApi replaced by a recorder; ROS apt source skipped (expired key)
image_size: 2.16 GB
build_minutes: 7
work_minutes: 75
date: "2026-12-09"
---

## Summary

The repository holds only the Android Studio project **NepWearAmi**: an Android Wear app that
reads the watch accelerometer and gyroscope and sends them to the phone, and a phone app that
forwards them over a raw TCP socket (port 8080) to a PC. It has no README and no instructions.
Both APKs build unmodified in Docker with the late-2015 toolchain they ask for (Gradle 2.8,
Android Gradle plugin 1.5.0, compileSdk 23, build-tools 23.0.2, support 23.1, play-services 8.3.0),
installed from Google's archived SDK zips. No emulator is used.
Instead, the **unmodified** watch and phone classes run on the JVM under Robolectric:

1. real watch accelerometer samples are fed into the watch `MainActivity`, and the Wearable
   messages it would send are captured;
2. those messages go to the phone's `ListenerService` and `MainActivity`, which forward them over TCP;
3. the receiver is the lab's companion ROS 1 server (`EmaroLab/py_sockets`, `ros_server.py`),
   which publishes them as ROS topics.

All 400 samples arrive on `/wearami_acc` and `/wearami_gyro` with identical values.

The result is `partial` because the paper is about gesture-based robot control evaluated with
human users and a real robot. The gesture recognition (EmaroLab/HMPy, a Keras/GMM library, not
part of this repository) and the robot controllers are not in this repository. The user studies
cannot be reproduced. What is replicated is the paper's smartwatch data-acquisition and streaming
front end, from the IMU to ROS.

## Repository

- `NepWearAmi/wear` (minSdk 21): `MainActivity` registers `TYPE_ACCELEROMETER` and
  `TYPE_GYROSCOPE` at `SENSOR_DELAY_GAME`.
  - Each sample becomes `a;<SensorEvent.timestamp ns>;x;y;z` or `y;...`.
  - Every 10 samples are joined with `\n` and sent with `Wearable.MessageApi.sendMessage` to the
    nearby node on `/motion1` (acc) or `/motion4` (gyro, only if the "Gyro Data" box is ticked).
  - The Start and Stop buttons toggle sending.
- `NepWearAmi/mobile` (minSdk 15): the `ListenerService` (`WearableListenerService`) broadcasts
  each message locally. `MainActivity.MessageReceiver` then `println`s it on a socket to
  `<IP from the text field>:8080` (default IP `130.251.13.125`, port hard-coded).
  - Start and Stop send `start;000;0.0;0.0;0.0` and `stop;000;...`.
  - While "Send data" is unchecked, it sends `a;000;0.0;0.0;0.0` ("the robot is not allowed to move").
  - It shows the last acceleration on screen.
- Upstream tests: the default Android Studio `ExampleUnitTest` (2+2) and `ApplicationTest`.
- Companion repositories of the lab (checked 2026-12-09):
  - `EmaroLab/py_sockets` (catkin package `wearami_sockets`, last commit 2017-06) is the receiving
    end. `ros_server.py` listens on 8080 and publishes `geometry_msgs/Pose` (position = x,y,z) on
    `/wearami_acc` and `/wearami_gyro`. It also has `sim_client.py`, which replays `prova.txt`, a
    real watch recording, plus a GUI server and a simulation server.
    Its `package.xml` declares Baxter dependencies that `ros_server.py` does not use.
  - `EmaroLab/HMPy` (Feb 2017): Python gesture-modelling/recognition library (GMM, Keras DNN/RNN).
  - Later successors: `imu_stream` (2018, MQTT), `mqtt_ros_bridge`, `gesture-based-controller`
    (2019), `wearable_control_hrp` (2017).
  - The exact robot-control nodes used in the paper's experiments are not identifiable as a
    published repository.

## Steps

1. Read the sources: 3 Java classes, the Gradle files and the manifests. No README.
   - `build.gradle`: AGP 1.5.0 from `jcenter()`; Gradle wrapper 2.8.
   - Dependencies: `appcompat-v7:23.1.1`, `design:23.1.0`, `play-services:8.3.0`;
     wear `com.google.android.support:wearable:1.3.0`, `play-services-wearable:8.3.0`.
2. Checked availability (2026-12-09):
   - Available: AGP 1.5.0 on Maven Central, and still on jcenter.bintray.com (HTTP 200);
     support libraries and play-services 8.3.0 on Google's maven.
   - Not on Google's maven: `wearable:1.3.0` (404).
   - All three are in the archived SDK extras zips `android_m2repository_r25.zip` and
     `google_m2repository_r24.zip` (Dec 2015). AGP 1.5 adds these repositories automatically from
     `$ANDROID_HOME/extras`, as Android Studio did in 2016.
   - `platform-23_r03.zip`, `build-tools_r23.0.2-linux.zip` and `gradle-2.8-all.zip` are all
     still downloadable.
3. Dockerfile on `ros:kinetic-ros-base-xenial`, which provides xenial's OpenJDK 8 and is also the
   right ROS for py_sockets (Python 2, rospy):
   - The ROS apt source is skipped because its key has expired.
   - The aapt and zipalign of build-tools 23.0.2 are 32-bit, so `libc6:i386`, `libstdc++6:i386`
     and `zlib1g:i386` are installed.
   - The SDK zips are checked with sha256.
   - `docker/init.gradle` adds Maven Central before jcenter.
   - First build: `assembleDebug assembleRelease` -> **BUILD SUCCESSFUL in 3 min 14 s**, with no
     change to any upstream file. It produced `mobile-debug.apk`, `mobile-release-unsigned.apk`,
     `wear-debug.apk` and `wear-release-unsigned.apk`.
4. No emulator (no KVM in the container). The APKs are checked with `aapt` instead
   (`docker/verify_apks.sh`):
   - package and SDK levels;
   - watch feature and `BODY_SENSORS`;
   - `BIND_LISTENER` service;
   - wear micro-app embedded as `res/raw/android_wear_micro_apk.apk` in the release phone APK;
   - INTERNET permission.
5. Robolectric 3.1.4 tests, added through the init script as an extra test source dir
   (`docker/robolectric/<module>`). Errors and fixes:
   - `Path is not a file: /opt/robolectric/shadows-core-v23-3.1.4.jar`: with
     `robolectric.offline=true`, the shadows jar must be pre-downloaded too, not only `android-all`.
   - `ClassNotFoundException: javax.microedition.khronos.opengles.GL` (from `Canvas.<clinit>`):
     AGP 1.5's generated `mockable-android-23.jar` contains only `javax/microedition/khronos/egl`,
     and Robolectric loads `javax.*` from the parent class loader. Fix: a small jar with
     `javax/microedition/**` extracted from android-all, put on the test classpath.
   - `StackOverflowError` in `WatchViewStub.onAttachedToWindow -> requestApplyInsets` and
     `ShadowViewGroup.addView -> runPaused -> ViewRootImpl.performTraversals`. Robolectric 3.1's
     layout traversal and the wearable 1.3.0 `WatchViewStub` recurse into each other.
     Fix: only `create()` the activity, then `measure()` the stub off-window (320x320). That
     inflates `rect_activity_main` and calls the app's own `OnLayoutInflatedListener`, which wires
     the real Start/Stop buttons and the gyro check box (`[wear] WatchViewStub inflated: true`).
   - Google Play services is not available on the JVM, so `Wearable.MessageApi` (a static
     interface field) is replaced by a recording proxy and `nodeId` is set as the paired phone.
     The app's own `sendMessage` threads still run (including `GoogleApiClient.blockingConnect`,
     which just times out).
6. The phone test delivers the captured messages to the real `ListenerService.onMessageReceived`
   with a `MessageEvent`. Through `LocalBroadcastManager`, the real `MessageReceiver` gets them.
   The test then presses Start (`android:onClick="buttonClickStart"`) and later Stop.
   - Messages are spaced 100 ms apart. A real watch at `SENSOR_DELAY_GAME` produces a 10-sample
     packet about every 0.2 s per sensor.
   - The app opens one socket per message thread whenever `client == null`, so back-to-back
     messages race.
   - It runs twice: once with its own Java server on 8080 (line counts asserted), and once against
     `py_sockets/src/ros_server.py` under `roscore -p 11734`, with `rostopic echo -p` on both topics.
7. Final image build and run of the default command: PASS, 65 s wall time.

## Result

```
[apk] OK   mobile package com.unige.enrique_coronado.nepwearami, minSdk 15, target 23
[apk] OK   wear minSdk 21, feature android.hardware.type.watch, BODY_SENSORS permission
[apk] OK   mobile declares ListenerService with BIND_LISTENER intent filter
[apk] OK   mobile release APK embeds the wear micro-app (res/raw/android_wear_micro_apk.apk)
[apk] OK   mobile has INTERNET permission (needed for the TCP socket to the PC)
[demo] 2/4 wear app on the JVM (Robolectric): SensorEvents -> Wearable messages
    [wear] WatchViewStub inflated: true
    [wear] fed 200 acc + 200 gyro SensorEvents
    [wear] captured 40 Wearable messages: /motion1=20 /motion4=20, 400 sample lines -> /tmp/osrr/packets.txt
com.unige.enrique_coronado.nepwearami.WearPacketTest > watchPacketisesAndSendsImuData PASSED
[demo] 3/4 phone app on the JVM: Wearable messages -> TCP 8080 (test's own server)
com.unige.enrique_coronado.nepwearami.ExampleUnitTest > addition_isCorrect PASSED
    [phone] forwarded 40 watch messages (400 sample lines) + start/stop to 127.0.0.1:8080
    [phone] screen 'dato' shows: IP :127.0.0.1 | port :8080 | x: -8.091934 | y: 1.153595 | z: 2.987732
    [phone] own server received: a=200 y=200 zero=1 start=1 stop=1
com.unige.enrique_coronado.nepwearami.PhoneForwardTest > phoneForwardsWatchMessagesOverTcp PASSED
[demo] 4/4 phone app -> py_sockets ros_server.py (EmaroLab) -> ROS topics
[demo] watch->phone samples: acc=200 gyro=200 (+1 zero 'a;000' sample before Start)
[demo] ROS /wearami_acc Pose msgs: 201, /wearami_gyro Pose msgs: 200
[demo] first /wearami_acc messages (field.position.x,y,z):
   0.0, 0.0, 0.0
   9.616959, -1.8690338, 2.0541534
   9.501968, -1.357544, 2.3350067
[demo] first accelerometer samples in prova.txt:
   a;1456241788488;9.616959;-1.8690338;2.0541534
   a;1456241788510;9.501968;-1.357544;2.3350067
[demo] values identical to the watch samples (acc, gyro): 200/200 200/200
[demo] samples lost/garbled by the socket server: 0
[demo] RESULT: PASS
```

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/EmaroLab__smartwatches_apps.git
cd EmaroLab__smartwatches_apps
docker build --progress=plain -t osrr/emarolab__smartwatches_apps:demo .
docker run --rm --cpus=3 --name osrr_smartwatch -e ROS_DOMAIN_ID=434 osrr/emarolab__smartwatches_apps:demo
# copy the APKs out, e.g. to install on a real phone + Wear OS watch
docker run --rm -v $PWD/out:/out osrr/emarolab__smartwatches_apps:demo \
  bash -c 'cp /opt/NepWearAmi/*/build/outputs/apk/*.apk /out/'
```
The build downloads about 340 MB of archived Android SDK zips from dl.google.com, Gradle 2.8,
the Maven dependencies and the Robolectric jars (about 62 MB).

## Limitations / notes

- **Not reproduced:** the paper's gesture recognition, the robot control and the experiments with
  human participants and a real robot. Neither the trained gesture models nor the controller code
  are in this repository.
- **No emulator and no real devices.** The 2016 Wearable Data Layer (Google Play services 8.3
  `MessageApi`) cannot be exercised without Google Play services. It is replaced by a recorder, so
  watch-to-phone transport is simulated. Everything else (packetising, message paths, the phone's
  forwarding logic and TCP format, the ROS server) is the original code.
- The installed APKs were not run on Android. Current Wear OS needs `targetSdk` >= 30 or so, and
  it removed the embedded micro-app mechanism and `MessageApi` (replaced by `MessageClient` in
  play-services 11.8+). On a 2026 device they would likely not install from the Play Store, and
  sideloading needs an older Wear OS 1.x/2.x watch.
- Code observations (from reading the code, not changed):
  - `MessageReceiver` compares strings with `==` (`getStringExtra("type")=="1"`). It only works
    because the intent is delivered in-process with the same interned literal.
  - The phone creates sockets from several threads without synchronization.
  - The watch builds a new `GoogleApiClient` for every 10-sample packet.
  - `ros_server.py` splits each `recv(1024)` chunk on `\n`. A sample cut across two chunks would be
    dropped or truncated, although no loss was seen at the realistic rate.
  - `ros_server.py` puts each connection in `outputs` and never drains it, so after the first data
    `select` always returns at once (busy loop).
  - `ros_server.py` is Python 2 only.
- jcenter still answered in Dec 2026 but is read-only since 2021. The image puts Maven Central first.
- py_sockets is cloned at commit 922d620 (its last commit).

## Comparison with Try to Start It! (2018)

In the RA-L 2019 study this repository is ref. [30]. The text names it, with [18], as one of the
repositories with "absolutely no information at all" (no prerequisites, build or run
instructions). Table V ("ongoing work") records that for two repositories "the development
platforms (Android, Windows) are not supported yet". This Android project is the Android case, so
in 2018 it ended without a working image.

- **Still the same:** the repository is unchanged since June 2016, with two commits, still no
  README and no link to the paper or to the ROS side. Nothing says which SDK or Gradle version to
  use or where the PC-side receiver is; the hard-coded lab IP and port 8080 are the only hints.
- **Changed / new problems:**
  - The 2015 Android toolchain is no longer the default anywhere. jcenter is read-only.
  - `wearable:1.3.0` is not on Google's maven and is only in the archived SDK extras zips.
  - aapt in build-tools 23 is 32-bit.
  - Current Android Studio and Gradle cannot open AGP 1.5 projects, so the era-pinned toolchain
    has to be rebuilt by hand.
  - The Wearable `MessageApi` it relies on is deprecated and the Wear 1.x micro-app model is gone,
    so the APKs are of little use on current watches.
- **Now available that was not then:** Docker handles the Android platform without problems
  (headless SDK from the archived zips). Robolectric lets the unmodified app logic run without an
  emulator. The companion `EmaroLab/py_sockets` server already existed in 2018 (last commit June 2017) but
  is not linked from this repository. It can be identified from the message format and port 8080,
  and it closes the loop to ROS.
- **Not available then or now:** instructions; the gesture-recognition models and robot-control
  code of the paper's experiments (HMPy is a separate, related library); the experimental data of
  the user study. The human-robot evaluation itself cannot be reproduced.
