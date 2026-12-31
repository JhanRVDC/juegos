package reuniones;

import java.io.File;
import java.util.ArrayList;
import java.util.List;

/**
 * Arranca el servidor de XMage en su carpeta y lo cierra cuando se cierra Reuniones Magicas.
 * Uso: java -cp reuniones.jar reuniones.Arranque (carpeta server) (pid del juego)
 */
public class Arranque {
    public static void main(String[] a) throws Exception {
        File dir = new File(a[0]);
        long pid = Long.parseLong(a[1]);
        boolean win = System.getProperty("os.name").startsWith("Windows");
        List<String> c = new ArrayList<>();
        c.add(new File(System.getProperty("java.home"), win ? "bin/javaw.exe" : "bin/java").getPath());
        c.add("-Xmx1500m");
        c.add("-Dxmage.replays=false");
        if (System.getProperty("reuniones.pruebas") != null) {
            c.add("-Dxmage.testMode=true");
        }
        c.add("-cp");
        // lo nuestro va delante para que mande sobre lo suyo
        c.add("reuniones.jar" + File.pathSeparator + "lib" + File.separator + "*");
        c.add("reuniones.Principal");
        Process p = new ProcessBuilder(c).directory(dir).redirectErrorStream(true).redirectOutput(new File(dir, "motor.log")).start();
        Runtime.getRuntime().addShutdownHook(new Thread(p::destroyForcibly));
        ProcessHandle.of(pid).ifPresent(h -> h.onExit().thenRun(() -> { p.destroyForcibly(); System.exit(0); }));
        System.exit(p.waitFor());
    }
}
