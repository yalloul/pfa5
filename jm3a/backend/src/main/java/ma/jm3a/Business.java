package ma.jm3a;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

final class Business {
    private Business() {}

    static int ceiling(int cents, int min) {
        return (cents + min - 1) / min;
    }

    static Map<String,Integer> split(int cents, List<String> ids) {
        if (cents < 0 || ids.isEmpty() || ids.stream().distinct().count() != ids.size())
            throw new IllegalArgumentException("Trajet ou paniers invalides");
        var sorted = ids.stream().sorted().toList();
        var shares = new LinkedHashMap<String,Integer>();
        for (int i=0;i<sorted.size();i++)
            shares.put(sorted.get(i),cents / sorted.size() + (i < cents % sorted.size() ? 1 : 0));
        return shares;
    }

    static void transition(String state, String expected) {
        if (!expected.equals(state)) throw Errors.conflict("Cette action est incompatible avec l’état actuel.");
    }
}
