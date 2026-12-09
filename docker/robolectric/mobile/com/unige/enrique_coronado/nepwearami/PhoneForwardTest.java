package com.unige.enrique_coronado.nepwearami;

import android.net.Uri;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.TextView;

import com.google.android.gms.wearable.MessageEvent;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import org.robolectric.shadows.ShadowLooper;

import java.io.BufferedReader;
import java.io.FileReader;
import java.io.InputStreamReader;
import java.net.ServerSocket;
import java.net.Socket;
import java.util.ArrayList;
import java.util.List;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

/**
 * OSRR replication: drives the UNMODIFIED phone app on the JVM (Robolectric).
 * The Wearable messages captured from the watch app ($OSRR_PACKETS) are delivered to
 * ListenerService.onMessageReceived() (as Google Play services would do); the service
 * broadcasts them to MainActivity.MessageReceiver, which forwards them over TCP to the server
 * typed in the IP field (port 8080, hard-coded). With -Dosrr.ownServer=true the test listens on
 * 8080 itself and checks the received lines; otherwise an external server (py_sockets
 * ros_server.py) must listen on 127.0.0.1:8080.
 */
@RunWith(RobolectricTestRunner.class)
@Config(constants = BuildConfig.class, sdk = 23)
public class PhoneForwardTest {

    static MessageEvent msg(final String path, final String payload) {
        return new MessageEvent() {
            public int getRequestId() { return 0; }
            public String getPath() { return path; }
            public byte[] getData() { return payload.getBytes(); }
            public String getSourceNodeId() { return "watch-node"; }
        };
    }

    @Test
    public void phoneForwardsWatchMessagesOverTcp() throws Exception {
        final boolean own = Boolean.getBoolean("osrr.ownServer");
        final List<String> received = new ArrayList<String>();
        Thread srv = null;
        if (own) {
            final ServerSocket ss = new ServerSocket(8080);
            srv = new Thread(new Runnable() { public void run() {
                try {
                    ss.setSoTimeout(20000);
                    Socket c = ss.accept();
                    c.setSoTimeout(3000);
                    BufferedReader in = new BufferedReader(new InputStreamReader(c.getInputStream()));
                    String l;
                    try { while ((l = in.readLine()) != null) synchronized (received) { received.add(l); } }
                    catch (java.net.SocketTimeoutException e) { }
                    c.close(); ss.close();
                } catch (Exception e) { e.printStackTrace(); }
            }});
            srv.start();
        }

        MainActivity act = Robolectric.setupActivity(MainActivity.class);
        ((EditText) act.findViewById(R.id.ipText)).setText("127.0.0.1");
        ((CheckBox) act.findViewById(R.id.checkBoxData)).setChecked(true);
        ListenerService svc = Robolectric.setupService(ListenerService.class);

        List<String[]> packets = new ArrayList<String[]>();
        String in = System.getenv("OSRR_PACKETS") != null ? System.getenv("OSRR_PACKETS") : "/tmp/osrr_packets.txt";
        BufferedReader r = new BufferedReader(new FileReader(in));
        String line;
        while ((line = r.readLine()) != null) {
            String[] p = line.split("\t", 2);
            packets.add(new String[]{p[0], p[1].replace("\\n", "\n")});
        }
        r.close();
        assertTrue("no packets from the wear test", packets.size() > 0);

        // 1) "robot not allowed to move": Send-data box unchecked -> zero sample sent instead
        svc.onMessageReceived(msg(packets.get(0)[0], packets.get(0)[1]));
        ShadowLooper.runUiThreadTasks();
        Thread.sleep(300);
        // 2) Start button (android:onClick="buttonClickStart")
        act.findViewById(R.id.button2).performClick();
        Thread.sleep(300);
        // 3) stream all watch packets, ~ the watch rate (10 samples at SENSOR_DELAY_GAME ~ 0.2 s)
        int nLines = 0;
        for (String[] p : packets) {
            svc.onMessageReceived(msg(p[0], p[1]));
            ShadowLooper.runUiThreadTasks();
            nLines += p[1].trim().split("\n").length;
            Thread.sleep(100);
        }
        // 4) Stop button (android:onClick="buttonClickStop")
        act.findViewById(R.id.button).performClick();
        Thread.sleep(500);
        String shown = ((TextView) act.findViewById(R.id.dato)).getText().toString();
        System.out.println("[phone] forwarded " + packets.size() + " watch messages (" + nLines
                + " sample lines) + start/stop to 127.0.0.1:8080");
        System.out.println("[phone] screen 'dato' shows: " + shown.replace("\n", " | "));
        assertTrue(shown.startsWith("IP :127.0.0.1"));
        act.buttonClickReset(null); // closes the socket
        if (own) {
            srv.join(30000);
            int a = 0, y = 0, zero = 0, start = 0, stop = 0;
            for (String l : received) {
                if (l.startsWith("a;000;")) zero++;
                else if (l.startsWith("a;")) a++;
                else if (l.startsWith("y;")) y++;
                else if (l.startsWith("start;")) start++;
                else if (l.startsWith("stop;")) stop++;
            }
            System.out.println("[phone] own server received: a=" + a + " y=" + y + " zero=" + zero
                    + " start=" + start + " stop=" + stop);
            assertEquals(1, zero); assertEquals(1, start); assertEquals(1, stop);
            assertEquals(nLines, a + y);
        }
    }
}
