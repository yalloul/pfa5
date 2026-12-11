package ma.jm3a;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.util.*;
import org.slf4j.LoggerFactory;
import org.springframework.amqp.core.*;
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.amqp.rabbit.connection.CorrelationData;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeoutException;
import org.springframework.context.annotation.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

@Configuration
class BrokerTopology {
    static final String TOPIC = "jm3a.events";
    static final String DEAD = "jm3a.dead";

    @Bean
    Declarables declarables() {
        var topic = new TopicExchange(TOPIC);
        var dead = new TopicExchange(DEAD);
        var failed = QueueBuilder.durable("jm3a.failed").build();
        var declarations = new ArrayList<Declarable>(List.of(topic,dead,failed,BindingBuilder.bind(failed).to(dead).with("#")));
        Map.of("catalog", List.of("stock.#"), "delivery",List.of("slot.validated"),
               "notifications", List.of("notice.#"), "orders", List.of("order.delivery.#"))
            .forEach((service,routes) -> {
                var queue = QueueBuilder.durable("jm3a."+service).deadLetterExchange(DEAD).build();
                declarations.add(queue);
                for (String route : routes) declarations.add(BindingBuilder.bind(queue).to(topic).with(route));
            });
        return new Declarables(declarations);
    }
}

@Component
class Messaging {
    private static final org.slf4j.Logger LOG = LoggerFactory.getLogger(Messaging.class);
    final JdbcTemplate db;
    final ObjectMapper json;
    final TransactionTemplate tx;
    private final RabbitTemplate rabbit;

    Messaging(JdbcTemplate db, ObjectMapper json, TransactionTemplate tx, RabbitTemplate rabbit) {
        this.db=db; this.json=json; this.tx=tx; this.rabbit=rabbit;
    }

    void publish(String type, Map<String,?> data) {
        db.update("insert into outbox(id,route,payload) values (?,?,?::jsonb)",
            UUID.randomUUID().toString(),type,Json.write(json,data));
    }

    void notice(String customer, String title, String body, String orderId) {
        publish("notice.user", Map.of("user",customer,"title",title,"body",body,"orderId",orderId));
    }

    void handle(Message message, java.util.function.Consumer<Event> action) {
        Event event = decode(message);
        tx.executeWithoutResult(s -> {
            if (db.update("insert into inbox(id) values (?) on conflict do nothing",event.id())==1) action.accept(event);
        });
    }

    Event decode(Message message) {
        return Json.read(json,new String(message.getBody(),StandardCharsets.UTF_8),Event.class);
    }

    @Scheduled(fixedDelay = 650)
    void relay() {
        for (int i=0;i<12;i++) {
            try {
                if (!Boolean.TRUE.equals(tx.execute(s -> sendOne()))) return;
            } catch (RuntimeException e) {
                LOG.warn("La publication sera retentée : {}", e.getClass().getSimpleName());
                return;
            }
        }
    }

    private boolean sendOne() {
        var rows=db.queryForList("select id,route,payload::text from outbox where sent_at is null order by created_at limit 1 for update skip locked");
        if (rows.isEmpty()) return false;
        var row=rows.getFirst();
        String wire="{\"id\":"+Json.write(json,row.get("id"))+",\"type\":"+Json.write(json,row.get("route"))+",\"payload\":"+row.get("payload")+"}";
        var message=MessageBuilder.withBody(wire.getBytes(StandardCharsets.UTF_8))
            .setContentType("application/json").setDeliveryMode(MessageDeliveryMode.PERSISTENT).build();
        var correlation=new CorrelationData((String)row.get("id"));
        rabbit.send(BrokerTopology.TOPIC,(String)row.get("route"),message,correlation);
        try {
            if (!correlation.getFuture().get(4,TimeUnit.SECONDS).isAck() || correlation.getReturned()!=null)
                throw new IllegalStateException("Publication non confirmée ou sans route");
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("Publication interrompue",e);
        } catch (ExecutionException | TimeoutException e) {
            throw new IllegalStateException("Confirmation de publication indisponible",e);
        }
        db.update("update outbox set sent_at=now() where id=?",row.get("id"));
        return true;
    }
}
