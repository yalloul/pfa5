package ma.jm3a;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.*;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

@RestController
@ConditionalOnProperty(name="jm3a.service",havingValue="catalog")
class Catalog {
    final JdbcTemplate db;
    final Messaging bus;
    final ObjectMapper json;

    Catalog(JdbcTemplate db, Messaging bus, ObjectMapper json) { this.db=db; this.bus=bus; this.json=json; }

    record Item(String productId,int quantity,int price) {}
    record Reserve(String merchantId, List<Item> items) {}
    record Line(String productId,String name,int quantity,int price) {}
    record Reservation(String status,List<Line> lines) {}
    record Store(String ownerId,String name,String zone) {}
    record Update(String name,String unit,String category,int price,int stock,boolean available) {}

    @GetMapping("/api/catalog/products")
    List<Map<String,Object>> products(@RequestParam(defaultValue="epicerie-amal") String merchant) {
        return db.queryForList("""
            select id,name,unit,category,price,description,photo,stock-reserved as remaining
            from product where merchant_id=? and available order by category,name
            """,merchant);
    }

    @GetMapping("/api/catalog/manage")
    List<Map<String,Object>> manage(Authentication auth) {
        Security.require(auth,"MERCHANT","ADMIN");
        return db.queryForList("""
            select p.*, m.name merchant_name from product p join merchant m on m.id=p.merchant_id
            where m.owner_id=? or ? order by p.name
            """,auth.getName(),Security.is(auth,"ADMIN"));
    }

    @PostMapping("/api/catalog/manage")
    @Transactional
    Map<String,String> create(Authentication auth, @RequestBody Update request) {
        Security.require(auth,"MERCHANT");
        var owners=db.queryForList("select id from merchant where owner_id=?",String.class,auth.getName());
        if (owners.isEmpty()) throw Errors.forbidden();
        validate(request);
        String id=UUID.randomUUID().toString();
        db.update("insert into product(id,merchant_id,name,unit,category,price,stock,available) values(?,?,?,?,?,?,?,?)",
            id,owners.getFirst(),request.name().strip(),request.unit().strip(),request.category().strip(),
            request.price(),request.stock(),request.available());
        return Map.of("id",id);
    }

    @PutMapping("/api/catalog/manage/{id}")
    @Transactional
    Map<String,String> update(Authentication auth,@PathVariable String id,@RequestBody Update request) {
        Security.require(auth,"MERCHANT","ADMIN");
        validate(request);
        int updated=db.update("""
            update product p set name=?,unit=?,category=?,price=?,stock=?,available=? from merchant m
            where m.id=p.merchant_id and p.id=? and (m.owner_id=? or ?) and p.reserved<=?
            """,request.name().strip(),request.unit().strip(),request.category().strip(),request.price(),request.stock(),
            request.available(),id,auth.getName(),Security.is(auth,"ADMIN"),request.stock());
        if(updated==0) throw Errors.conflict("Produit indisponible ou stock inférieur aux réservations.");
        return Map.of("id",id);
    }

    private static void validate(Update r) {
        Errors.text(r.name(),80,"Nom");
        Errors.text(r.unit(),35,"Unité");
        Errors.text(r.category(),45,"Catégorie");
        if (r.price()<1 || r.price()>100_000 || r.stock()<0 || r.stock()>100_000) throw Errors.bad("Prix ou stock hors limites.");
    }

    @GetMapping("/api/catalog/stores")
    List<Map<String,Object>> stores(Authentication auth) {
        Security.require(auth,"ADMIN");
        return db.queryForList("select id,owner_id,name,zone from merchant order by zone,name");
    }

    @PostMapping("/api/catalog/stores")
    @Transactional
    Map<String,String> addStore(Authentication auth,@RequestBody Store request) {
        String actor=Security.require(auth,"ADMIN");
        String owner=Errors.text(request.ownerId(),36,"Identifiant Keycloak");
        try { owner=UUID.fromString(owner).toString(); }
        catch(IllegalArgumentException e) { throw Errors.bad("Identifiant Keycloak invalide."); }
        String name=Errors.text(request.name(),80,"Nom");
        String zone=Errors.text(request.zone(),80,"Zone");
        String id=UUID.randomUUID().toString();
        if(db.update("insert into merchant(id,owner_id,name,zone) values(?,?,?,?) on conflict(owner_id) do nothing",id,owner,name,zone)!=1)
            throw Errors.conflict("Ce compte gère déjà un commerce.");
        db.update("insert into catalog_audit(actor,target,action) values(?,?,'STORE_CREATED')",actor,id);
        return Map.of("id",id);
    }

    @GetMapping("/internal/catalog/merchant")
    Map<String,Object> merchant(@RequestParam String owner) {
        var rows=db.queryForList("select * from merchant where owner_id=?",owner);
        if(rows.isEmpty()) throw Errors.forbidden();
        return rows.getFirst();
    }

    @PostMapping("/internal/catalog/reserve/{orderId}")
    @Transactional
    Reservation reserve(@PathVariable String orderId,@RequestBody Reserve request) {
        int created=db.update("insert into reservation(order_id,status) values (?,'RESERVED') on conflict do nothing",orderId);
        if (created==0) return existing(orderId);
        var lines=new ArrayList<Line>();
        for (Item item : request.items().stream().sorted(Comparator.comparing(Item::productId)).toList()) {
            var rows=db.queryForList("""
                update product set reserved=reserved+? where id=? and merchant_id=? and available and price=?
                and stock-reserved>=? returning id,name,price
                """,item.quantity(),item.productId(),request.merchantId(),item.price(),item.quantity());
            if(rows.isEmpty()) throw Errors.conflict("Un produit a changé de prix ou n’est plus disponible.");
            var row=rows.getFirst();
            lines.add(new Line(item.productId(),(String)row.get("name"),item.quantity(),(int)row.get("price")));
        }
        db.update("update reservation set lines=?::jsonb where order_id=?",Json.write(json,lines),orderId);
        return new Reservation("RESERVED",lines);
    }

    private Reservation existing(String orderId) {
        var row=db.queryForMap("select status,lines::text from reservation where order_id=? for update",orderId);
        return new Reservation((String)row.get("status"),List.of(Json.read(json,(String)row.get("lines"),Line[].class)));
    }

    @RabbitListener(queues="jm3a.catalog")
    void stock(Message message) {
        bus.handle(message,event -> {
            String order=event.field("order");
            boolean consume=event.type().equals("stock.consume");
            if (!consume && db.update("insert into reservation(order_id,status) values (?,'RELEASED') on conflict do nothing",order)==1) return;
            Reservation current=existing(order);
            if(!current.status().equals("RESERVED")) return;
            for(Line line: current.lines()) {
                db.update("update product set reserved=reserved-?, stock=stock-? where id=?",
                    line.quantity(),consume?line.quantity():0,line.productId());
            }
            db.update("update reservation set status=? where order_id=?",consume?"CONSUMED":"RELEASED",order);
        });
    }
}
