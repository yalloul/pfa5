package ma.jm3a;

import java.util.List;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class BusinessTest {
    @Test void validatesGps() {
        assertDoesNotThrow(() -> Delivery.validateCoordinates(34.048,-6.813));
        assertDoesNotThrow(() -> Delivery.validateCoordinates(-90.0,180.0));
        for(Double lat:new Double[]{null,91.0,-91.0,Double.NaN,Double.POSITIVE_INFINITY})
            assertThrows(RuntimeException.class,()->Delivery.validateCoordinates(lat,0.0));
        for(Double lon:new Double[]{null,181.0,-181.0,Double.NaN,Double.NEGATIVE_INFINITY})
            assertThrows(RuntimeException.class,()->Delivery.validateCoordinates(0.0,lon));
    }

    @Test void splitsExactlyAndDeterministically() {
        assertEquals(Business.split(1501,List.of("c","b","a")),Business.split(1501,List.of("a","c","b")));
        var amounts = Business.split(1501,List.of("c","b","a"));
        assertEquals(1501,amounts.values().stream().mapToInt(Integer::intValue).sum());
        assertEquals(501,amounts.get("a"));
        assertTrue(amounts.values().stream().allMatch(x -> x <= Business.ceiling(1501,3)));
    }
    @Test void rejectsEmptyAndDuplicateBasketIds() {
        assertThrows(IllegalArgumentException.class, () -> Business.split(1500,List.of()));
        assertThrows(IllegalArgumentException.class, () -> Business.split(1500,List.of("a","a")));
    }
    @Test void invalidTransitionIsRejected() {
        assertThrows(org.springframework.web.server.ResponseStatusException.class, () -> Business.transition("COLLECTED","ASSIGNED"));
    }
}
