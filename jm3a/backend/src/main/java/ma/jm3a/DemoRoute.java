package ma.jm3a;

import java.io.InputStream;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilderFactory;

final class DemoRoute {
    private record Point(double lat, double lon) {}
    private static final List<Point> POINTS = load();
    private static final double[] DISTANCES = distances();
    private static final List<Map<String, Double>> TRACE = POINTS.stream()
        .map(p -> Map.of("point_lat", p.lat(), "point_lon", p.lon())).toList();

    private DemoRoute() {}

    static boolean matches(Map<String, Object> batch) {
        Point end = POINTS.getLast();
        return batch.get("drop_lat") instanceof Number lat &&
            batch.get("drop_lon") instanceof Number lon &&
            Math.abs(lat.doubleValue() - end.lat()) < 0.000001 &&
            Math.abs(lon.doubleValue() - end.lon()) < 0.000001;
    }

    static List<Map<String, Double>> trace() {
        return TRACE;
    }

    static double[] position(int percent) {
        double target = DISTANCES[DISTANCES.length - 1] * percent / 100.0;
        int index = Arrays.binarySearch(DISTANCES, target);
        if (percent == 0 || percent == 100 || index >= 0) {
            Point p = POINTS.get(percent == 0 ? 0 : percent == 100 ? POINTS.size() - 1 : index);
            return new double[]{p.lat(), p.lon()};
        }
        int next = -index - 1;
        int previous = next - 1;
        double fraction = (target - DISTANCES[previous]) / (DISTANCES[next] - DISTANCES[previous]);
        Point a = POINTS.get(previous), b = POINTS.get(next);
        return new double[]{a.lat() + fraction * (b.lat() - a.lat()),
            a.lon() + fraction * (b.lon() - a.lon())};
    }

    private static double[] distances() {
        double[] result = new double[POINTS.size()];
        for (int i = 1; i < POINTS.size(); i++) {
            Point a = POINTS.get(i - 1), b = POINTS.get(i);
            double latitude = Math.toRadians((a.lat() + b.lat()) / 2);
            result[i] = result[i - 1] + Math.hypot(b.lat() - a.lat(),
                (b.lon() - a.lon()) * Math.cos(latitude));
        }
        return result;
    }

    private static List<Point> load() {
        try (InputStream file = DemoRoute.class.getResourceAsStream("/routes/carrefour-tabriquet.kml")) {
            var factory = DocumentBuilderFactory.newInstance();
            factory.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
            factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "");
            factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");
            var xml = factory.newDocumentBuilder().parse(file);
            return Arrays.stream(xml.getElementsByTagName("coordinates").item(0).getTextContent().trim().split("\\s+"))
                .map(value -> value.split(","))
                .map(pair -> new Point(Double.parseDouble(pair[1]), Double.parseDouble(pair[0])))
                .toList();
        } catch (Exception e) {
            throw new IllegalStateException("Impossible de lire le parcours de démonstration.", e);
        }
    }
}
