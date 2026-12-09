package com.unige.enrique_coronado.nepwearami;

import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.view.View;
import android.widget.CheckBox;

import com.google.android.gms.common.api.GoogleApiClient;
import com.google.android.gms.common.api.PendingResult;
import com.google.android.gms.wearable.MessageApi;
import com.google.android.gms.wearable.Wearable;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import org.robolectric.util.ReflectionHelpers;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.FileWriter;
import java.io.PrintWriter;
import java.lang.reflect.Field;
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

/**
 * OSRR replication: drives the UNMODIFIED wear MainActivity on the JVM (Robolectric).
 * Real accelerometer samples (py_sockets/src/prova.txt, recorded from a smartwatch) and a
 * synthetic gyroscope signal are fed as SensorEvents; Wearable.MessageApi is replaced by a
 * recorder, so the exact Wearable messages (path + payload) the watch would send are captured
 * and written to $OSRR_PACKETS for the phone-side test.
 */
@RunWith(RobolectricTestRunner.class)
@Config(constants = BuildConfig.class, sdk = 23)
public class WearPacketTest {

    static final List<String[]> sent = Collections.synchronizedList(new ArrayList<String[]>());

    static void setStatic(Class<?> c, String name, Object value) throws Exception {
        Field f = c.getDeclaredField(name);
        f.setAccessible(true);
        Field mod = Field.class.getDeclaredField("modifiers");
        mod.setAccessible(true);
        mod.setInt(f, f.getModifiers() & ~Modifier.FINAL);
        f.set(null, value);
    }

    static SensorEvent event(int type, long ts, float x, float y, float z) throws Exception {
        SensorEvent e = ReflectionHelpers.callConstructor(SensorEvent.class,
                ReflectionHelpers.ClassParameter.from(int.class, 3));
        Sensor s = ReflectionHelpers.callConstructor(Sensor.class);
        ReflectionHelpers.setField(s, "mType", type);
        e.sensor = s;
        e.timestamp = ts;
        e.values[0] = x; e.values[1] = y; e.values[2] = z;
        return e;
    }

    @Test
    public void watchPacketisesAndSendsImuData() throws Exception {
        // Recorder for Wearable.MessageApi.sendMessage(client, nodeId, path, bytes)
        MessageApi recorder = (MessageApi) Proxy.newProxyInstance(MessageApi.class.getClassLoader(),
                new Class[]{MessageApi.class}, new InvocationHandler() {
                    public Object invoke(Object p, Method m, Object[] a) {
                        if (m.getName().equals("sendMessage")) {
                            sent.add(new String[]{(String) a[2], new String((byte[]) a[3])});
                        }
                        return null; // PendingResult is ignored by the app
                    }
                });
        setStatic(Wearable.class, "MessageApi", recorder);

        // Only onCreate(): a full setupActivity() (attach to window + traversal) recurses forever
        // between Robolectric 3.1's ShadowViewGroup.addView and WatchViewStub (StackOverflowError).
        MainActivity act = Robolectric.buildActivity(MainActivity.class).create().get();
        // Measure the WatchViewStub off-window: it inflates rect_activity_main and calls the
        // app's OnLayoutInflatedListener, which wires the Start/Stop buttons.
        View stub = act.findViewById(R.id.watch_view_stub);
        int spec = View.MeasureSpec.makeMeasureSpec(320, View.MeasureSpec.EXACTLY);
        stub.measure(spec, spec);
        // the paired phone node (normally found via NodeApi in retrieveDeviceNode())
        ReflectionHelpers.setField(act, "nodeId", "phone-node");

        // Start button of the WatchViewStub layout; gyro check box enabled
        View start = act.findViewById(R.id.btnWearStart);
        CheckBox gyroBox = (CheckBox) act.findViewById(R.id.checkBox1);
        System.out.println("[wear] WatchViewStub inflated: " + (start != null));
        if (start != null) {
            gyroBox.setChecked(true);
            start.performClick();
        } else { // layout not inflated: emulate the Start button's effect
            ReflectionHelpers.setField(act, "writeEnabled", true);
        }

        String data = System.getProperty("osrr.accdata", "/opt/py_sockets/src/prova.txt");
        BufferedReader r = new BufferedReader(new FileReader(data));
        String line; int nAcc = 0, nGyro = 0; long t0 = 0;
        List<String> accSamples = new ArrayList<String>();
        while ((line = r.readLine()) != null && nAcc < 200) {
            String[] f = line.trim().split(";");
            if (f.length != 5 || !f[0].equals("a")) continue;
            long ts = Long.parseLong(f[1]) * 1000000L; // ms -> ns, as SensorEvent.timestamp
            if (t0 == 0) t0 = ts;
            act.onSensorChanged(event(Sensor.TYPE_ACCELEROMETER, ts,
                    Float.parseFloat(f[2]), Float.parseFloat(f[3]), Float.parseFloat(f[4])));
            accSamples.add(f[2] + ";" + f[3] + ";" + f[4]);
            nAcc++;
            double t = (ts - t0) / 1e9;
            act.onSensorChanged(event(Sensor.TYPE_GYROSCOPE, ts, (float) Math.sin(t), (float) Math.cos(t), 0.1f));
            nGyro++;
        }
        r.close();
        Thread.sleep(2000); // sendMessage() runs in background threads (blockingConnect 150 ms)

        int m1 = 0, m4 = 0, lines = 0;
        List<String[]> copy;
        synchronized (sent) { copy = new ArrayList<String[]>(sent); }
        String out = System.getenv("OSRR_PACKETS") != null ? System.getenv("OSRR_PACKETS") : "/tmp/osrr_packets.txt";
        new File(out).getParentFile().mkdirs();
        PrintWriter w = new PrintWriter(new FileWriter(out));
        for (String[] s : copy) {
            if (s[0].equals("/motion1")) m1++;
            if (s[0].equals("/motion4")) m4++;
            for (String l : s[1].split("\n")) {
                assertTrue("bad line " + l, l.matches("[ay];\\d+;-?[0-9.E-]+;-?[0-9.E-]+;-?[0-9.E-]+"));
                lines++;
            }
            w.println(s[0] + "\t" + s[1].replace("\n", "\\n"));
        }
        w.close();
        System.out.println("[wear] fed " + nAcc + " acc + " + nGyro + " gyro SensorEvents");
        System.out.println("[wear] captured " + copy.size() + " Wearable messages: /motion1=" + m1
                + " /motion4=" + m4 + ", " + lines + " sample lines -> " + out);
        if (!copy.isEmpty()) System.out.println("[wear] first message " + copy.get(0)[0] + ":\n" + copy.get(0)[1]);
        assertEquals(nAcc / 10, m1);
        if (start != null) assertEquals(nGyro / 10, m4);
    }
}
