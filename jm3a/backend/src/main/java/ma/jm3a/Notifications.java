package ma.jm3a;

import java.util.*;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/notifications")
@ConditionalOnProperty(name="jm3a.service",havingValue="notifications")
class Notifications {
    private final JdbcTemplate db;
    private final Messaging bus;
    Notifications(JdbcTemplate db,Messaging bus) {this.db=db;this.bus=bus;}

    @RabbitListener(queues="jm3a.notifications")
    void receive(Message message) {
        bus.handle(message, e -> db.update("insert into notification(id,recipient,title,body,order_id,slot_id) values(?,?,?,?,?,?)",
            e.id(),e.field("user"),e.field("title"),e.field("body"),e.field("orderId"),e.field("slotId")));
    }

    @GetMapping("/inbox")
    List<Map<String,Object>> list(Authentication auth) {
        return db.queryForList("""
            select id,title,body,order_id,slot_id,created_at,read_at from notification
            where recipient=? order by created_at desc limit 80
            """,auth.getName());
    }

    @PostMapping("/inbox/{id}/read")
    void read(Authentication auth,@PathVariable String id) {
        db.update("update notification set read_at=coalesce(read_at,now()) where recipient=? and id=?",auth.getName(),id);
    }
}
