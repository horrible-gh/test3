package routines;

import java.io.*;
import java.lang.reflect.Field;
import java.lang.reflect.Modifier;
import java.nio.file.*;

public class test {

    public static void copyAndQuote(Object in, Object out, String datePattern) throws Exception {
        for (Field of : out.getClass().getFields()) {
            if (Modifier.isStatic(of.getModifiers())) continue;
            Object v = in.getClass().getField(of.getName()).get(in);
            if (v != null && of.getType() == String.class) {
                String s;
                if (v instanceof java.util.Date) {
                    s = new java.text.SimpleDateFormat(datePattern).format((java.util.Date) v);
                } else if (v instanceof java.math.BigDecimal) {
                    s = ((java.math.BigDecimal) v).toPlainString();
                } else {
                    s = v.toString();
                }
                v = "\"" + s.replace("\"", "\"\"") + "\"";
            }
            of.set(out, v);
        }
    }

    public static void quoteHeader(String path, String sep, String charset) throws Exception {
        Path src = Paths.get(path);
        Path tmp = Paths.get(path + ".tmp");
        try (InputStream is = new BufferedInputStream(Files.newInputStream(src));
             OutputStream os = new BufferedOutputStream(Files.newOutputStream(tmp))) {
            ByteArrayOutputStream first = new ByteArrayOutputStream();
            int b;
            while ((b = is.read()) != -1 && b != '\n') first.write(b);
            String line = new String(first.toByteArray(), charset);
            String cr = line.endsWith("\r") ? "\r" : "";
            line = line.substring(0, line.length() - cr.length());
            if (!line.isEmpty() && !line.startsWith("\"")) {
                line = "\"" + line.replace(sep, "\"" + sep + "\"") + "\"";
            }
            os.write((line + cr).getBytes(charset));
            if (b == '\n') os.write('\n');
            byte[] buf = new byte[8192];
            int n;
            while ((n = is.read(buf)) != -1) os.write(buf, 0, n);
        }
        Files.move(tmp, src, StandardCopyOption.REPLACE_EXISTING);
    }
}
