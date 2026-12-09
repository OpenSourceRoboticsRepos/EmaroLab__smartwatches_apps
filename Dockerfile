#### Headless build + end-to-end streaming demo for EmaroLab/smartwatches_apps (NepWearAmi),
#### the Android Wear + phone apps of "Gesture-based robot control: Design challenges and
#### evaluation with humans" (Coronado et al., ICRA 2017).
####
#### What the image contains (era-pinned, all from archived sources):
####   * Ubuntu 16.04 + ROS Kinetic (ros:kinetic-ros-base-xenial) for the ROS side
####   * OpenJDK 8 (xenial), Gradle 2.8 (project wrapper), Android Gradle plugin 1.5.0
####   * Android SDK packages of late 2015: platform android-23 r03, build-tools 23.0.2,
####     extras android_m2repository r25 (support 23.1.x) and google_m2repository r24
####     (play-services 8.3.0, wearable 1.3.0), installed from dl.google.com archive zips
####   * the companion ROS socket server EmaroLab/py_sockets (wearami_sockets, commit 922d620),
####     which receives the phone's TCP stream on port 8080 and publishes geometry_msgs/Pose on
####     /wearami_acc and /wearami_gyro
####   * both APKs (mobile-debug.apk, wear-debug.apk; the wear APK is embedded in the mobile
####     release APK as the Android Wear micro-app) built at image build time
####
#### Build (from the repository root):
####   docker build --progress=plain -t osrr/emarolab__smartwatches_apps:demo .
####
#### Run the headless demo (no emulator, no device; ~2 min on 3 CPUs):
####   docker run --rm --cpus=3 --name osrr_smartwatch -e ROS_DOMAIN_ID=434 \
####     osrr/emarolab__smartwatches_apps:demo
####   1. checks the built APKs with aapt (package, SDK levels, permissions, wear micro-app)
####   2. runs Robolectric JVM tests of the UNMODIFIED app classes (docker/robolectric/):
####      wear MainActivity packetises accelerometer/gyroscope SensorEvents into 10-sample
####      "a;ts;x;y;z" / "y;ts;x;y;z" messages; phone ListenerService + MainActivity forward
####      Wearable messages over TCP to a server (here the py_sockets ROS server)
####   3. starts roscore (port 11734) + py_sockets/src/ros_server.py and checks that the phone
####      code's TCP stream arrives as Pose messages on /wearami_acc and /wearami_gyro
####   prints "[demo] RESULT: PASS|FAIL".
####
#### Copy the APKs out (to install on a real phone / watch):
####   docker run --rm -v $PWD/out:/out osrr/emarolab__smartwatches_apps:demo \
####     bash -c 'cp /opt/NepWearAmi/*/build/outputs/apk/*.apk /out/'
FROM ros:kinetic-ros-base-xenial

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8

# The ROS apt key in the base image has expired: use only the Ubuntu xenial sources.
# aapt/zipalign of build-tools 23.0.2 are 32-bit binaries -> i386 runtime libraries.
RUN dpkg --add-architecture i386 && \
    apt-get -o Dir::Etc::sourceparts=- update && \
    apt-get -o Dir::Etc::sourceparts=- install -y --no-install-recommends \
      openjdk-8-jdk-headless unzip curl ca-certificates libc6:i386 libstdc++6:i386 zlib1g:i386 \
      netcat-openbsd && \
    rm -rf /var/lib/apt/lists/*

ENV ANDROID_HOME=/opt/android-sdk JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
RUN set -e; mkdir -p $ANDROID_HOME/platforms $ANDROID_HOME/build-tools $ANDROID_HOME/extras/android $ANDROID_HOME/extras/google /tmp/dl; cd /tmp/dl; \
    B=https://dl.google.com/android/repository; \
    for f in platform-23_r03.zip build-tools_r23.0.2-linux.zip android_m2repository_r25.zip google_m2repository_r24.zip; do \
      curl -fsSL --retry 3 -o $f $B/$f; done; \
    printf '%s\n' \
      '4b4bcddead3319708275c54c76294707bfaa953d767e34f1a5b599f3edd0076c  platform-23_r03.zip' \
      '82754f551a6e36eaf516fbdd00c95ff0ccd19f81d1e134125b6ac4916f7ed9b6  build-tools_r23.0.2-linux.zip' \
      '1877f0f49982015e27538853a8340f4ca14c283a301c3143f7bf1548b030791f  android_m2repository_r25.zip' \
      '1085f0e3f73effe4ca2315c5ee0fe11faf8081f2fa680faa064d58dd03e03e85  google_m2repository_r24.zip' | sha256sum -c -; \
    unzip -q platform-23_r03.zip && mv android-6.0 $ANDROID_HOME/platforms/android-23; \
    unzip -q build-tools_r23.0.2-linux.zip && mv android-6.0 $ANDROID_HOME/build-tools/23.0.2; \
    unzip -q android_m2repository_r25.zip -d $ANDROID_HOME/extras/android; \
    unzip -q google_m2repository_r24.zip -d $ANDROID_HOME/extras/google; \
    cd / && rm -rf /tmp/dl

# Companion ROS side (same author/lab): socket server -> ROS topics
RUN git clone -q https://github.com/EmaroLab/py_sockets.git /opt/py_sockets && \
    cd /opt/py_sockets && git checkout -q 922d620

# Robolectric 3.1.4 runtime jars for API 23 (fetched by Robolectric at test time, here offline)
RUN mkdir -p /opt/robolectric && cd /opt/robolectric && M=https://repo1.maven.org/maven2/org/robolectric && \
    curl -fsSL --retry 3 -O $M/android-all/6.0.0_r1-robolectric-0/android-all-6.0.0_r1-robolectric-0.jar && \
    curl -fsSL --retry 3 -O $M/shadows-core-v23/3.1.4/shadows-core-v23-3.1.4.jar && \
    printf '%s\n' "ae05eb8f25e9ec919c029f04164994f3c53e255d  android-all-6.0.0_r1-robolectric-0.jar" \
      "6d50553020fe6335189324ace0ac5c129aa88a9c  shadows-core-v23-3.1.4.jar" | sha1sum -c - && \
    mkdir x && cd x && unzip -q ../android-all-6.0.0_r1-robolectric-0.jar 'javax/microedition/*' && \
    $JAVA_HOME/bin/jar cf ../javax-microedition-from-android-all.jar javax && cd .. && rm -rf x

COPY NepWearAmi /opt/NepWearAmi
COPY docker/init.gradle /opt/osrr/init.gradle
COPY docker/robolectric /opt/osrr/robolectric
WORKDIR /opt/NepWearAmi
# Gradle 2.8 (wrapper) + AGP 1.5.0; jcenter() of the build files is kept (see the log),
# Maven Central is added first by docker/init.gradle. At most 3 workers.
RUN echo "sdk.dir=$ANDROID_HOME" > local.properties && \
    ./gradlew --no-daemon -I /opt/osrr/init.gradle -Dorg.gradle.workers.max=3 assembleDebug assembleRelease 2>&1 | tail -40 && \
    ls -la mobile/build/outputs/apk wear/build/outputs/apk && \
    ./gradlew --no-daemon -I /opt/osrr/init.gradle -Dorg.gradle.workers.max=3 \
      :wear:compileDebugUnitTestJavaWithJavac :mobile:compileDebugUnitTestJavaWithJavac 2>&1 | tail -15

COPY docker/*.sh /opt/osrr/
CMD ["/opt/osrr/run_demo.sh"]
