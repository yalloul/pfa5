package ma.jm3a;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@EnableScheduling
public class Application {
    public static void main(String[] args) {
        SpringApplication.run(Application.class, args);
    }
}

record Event(String id, String type, java.util.Map<String,Object> payload) {
    String field(String key) { return (String) payload.get(key); }
}

final class Json {
    private Json() {}
    static String write(ObjectMapper json, Object value) {
        try { return json.writeValueAsString(value); }
        catch (com.fasterxml.jackson.core.JsonProcessingException e) { throw new IllegalArgumentException(e); }
    }
    static <T> T read(ObjectMapper json, String data, Class<T> type) {
        try { return json.readValue(data, type); }
        catch (com.fasterxml.jackson.core.JsonProcessingException e) { throw new IllegalArgumentException(e); }
    }
    static Object value(ObjectMapper json, String data) { return read(json, data, Object.class); }
}
