package ma.jm3a;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.*;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.security.core.Authentication;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.client.*;

@RestController
@RequestMapping("/api/orders")
@ConditionalOnProperty(name="jm3a.service",havingValue="orders")
class Orders {
    final JdbcTemplate db;
    final Messaging bus;
    final TransactionTemplate tx;
    final ObjectMapper json;
    final RestClient catalog;
    final boolean demo;

    Orders(JdbcTemplate db, Messaging bus, TransactionTemplate tx, ObjectMapper json, RestClient.Builder builder,
           @Value("${jm3a.internal-token}") String token,@Value("${jm3a.demo}") boolean demo) {
        this.db=db; this.bus=bus; this.tx=tx; this.json=json; this.demo=demo;
        var requestFactory=new org.springframework.http.client.SimpleClientHttpRequestFactory();
        requestFactory.setConnectTimeout(java.time.Duration.ofSeconds(3));
        requestFactory.setReadTimeout(java.time.Duration.ofSeconds(5));
        this.catalog=builder.baseUrl("http://catalog:8080/internal/catalog")
            .defaultHeader("X-Jm3a-Service",token).requestFactory(requestFactory).build();
    }

    record SlotRequest(String point,int closeInMinutes,int handoffInMinutes,int minimum,int capacity,int tripFee,String handoffAt,Double dropLat,Double dropLon) {}
    record Checkout(String requestKey,List<Catalog.Item> items) {}
    record Intervention(String reason) {}

    private static final String SLOT_VIEW="""
        select s.id,s.drop_lat,s.drop_lon,s.merchant_id,s.merchant_name,s.zone,s.point,s.closes_at,s.handoff_at,
        s.minimum,s.capacity,s.trip_fee,s.status,(select display_name from audience where account=s.courier_id) courier_name,(s.trip_fee+s.minimum-1)/s.minimum max_fee,
        (select count(*) from basket b where b.slot_id=s.id and b.status in ('CONFIRMED','EN_ROUTE','ARRIVED','DELIVERED','ABSENT')) joined
        from slot s
        """;

    private String zone(String actor,String kind) {
        var rows=db.queryForList("select zone from audience where account=? and kind=?",String.class,actor,kind);
        if(rows.isEmpty()) throw Errors.forbidden();
        return rows.getFirst();
    }

    @GetMapping("/slots/list")
    List<Map<String,Object>> slots(Authentication auth) {
        String customer=Security.require(auth,"CUSTOMER");
        return db.queryForList(SLOT_VIEW+" where s.zone=? and s.status='OPEN' and s.closes_at>now() order by s.handoff_at limit 60",zone(customer,"CUSTOMER"));
    }

    @GetMapping("/slots/{id}")
    Map<String,Object> invitation(Authentication auth,@PathVariable String id) {
        String customer=Security.require(auth,"CUSTOMER");
        return first(db.queryForList(SLOT_VIEW+" where s.id=? and s.zone=? and s.status<>'OFFERED'",id,zone(customer,"CUSTOMER")),"Créneau introuvable.");
    }

    private Map<String,Object> slot(String id) {
        return first(db.queryForList(SLOT_VIEW+" where s.id=?",id),"Créneau introuvable.");
    }

    private void invite(String kind,String id,String title,String body,String area) {
        for(String user:db.queryForList("select account from audience where zone=? and kind=?",String.class,area,kind))
            bus.publish("notice.user",Map.of("user",user,"title",title,"body",body,"orderId","","slotId",id));
    }

    @GetMapping("/offers")
    List<Map<String,Object>> offers(Authentication auth) {
        String rider=Security.require(auth,"COURIER");
        return db.queryForList(SLOT_VIEW+" where s.zone=? and (s.status='OFFERED' or (s.status='OPEN' and s.courier_id=?)) and s.closes_at>now() order by s.handoff_at",zone(rider,"COURIER"),rider);
    }

    @PostMapping("/offers/{id}/accept")
    Map<String,Object> accept(Authentication auth,@PathVariable String id) {
        String rider=Security.require(auth,"COURIER");
        String area=zone(rider,"COURIER");
        return tx.execute(s -> {
            var offer=lockedSlot(id);
            if(!area.equals(offer.get("zone"))) throw Errors.forbidden();
            if(rider.equals(offer.get("courier_id")) && open(offer)) return slot(id);
            if(db.update("update slot set status='OPEN', courier_id=? where id=? and status='OFFERED' and closes_at>clock_timestamp()",rider,id)!=1)
                throw Errors.conflict("Cette course est déjà réservée ou expirée.");
            audit(rider,"ACCEPT",id,"Course à prix fixe");
            var when=((Timestamp)offer.get("handoff_at")).toInstant().atZone(java.time.ZoneId.of("Africa/Casablanca"));
            String date=when.format(java.time.format.DateTimeFormatter.ofPattern("dd/MM à HH:mm"));
            invite("CUSTOMER",id,offer.get("merchant_name")+" · "+date,offer.get("point")+" · Rejoindre la livraison",area);
            bus.notice((String)offer.get("owner_id"),"Livreur réservé","Les invitations sont envoyées aux habitants.","");
            return slot(id);
        });
    }

    @GetMapping("/manage/slots")
    List<Map<String,Object>> managed(Authentication auth) {
        Security.require(auth,"MERCHANT","ADMIN");
        return db.queryForList(SLOT_VIEW+" where (s.owner_id=? or ?) order by s.created_at desc limit 100",auth.getName(),Security.is(auth,"ADMIN"));
    }

    @PostMapping("/manage/slots")
    Map<String,Object> publish(Authentication auth,@RequestBody SlotRequest r) {
        String user=Security.require(auth,"MERCHANT");
        String point=Errors.text(r.point(),150,"Point de remise");
        Instant now=Instant.now();
        Instant handoff=now.plusSeconds(60L*r.handoffInMinutes());
        Instant cutoff=now.plusSeconds(60L*r.closeInMinutes());
        if(r.handoffAt()!=null) {
            try { handoff=Instant.parse(r.handoffAt()); }
            catch(java.time.DateTimeException ex) { throw Errors.bad("Date invalide."); }
            cutoff=handoff.minusSeconds(1800);
        }
        if (!cutoff.isAfter(now) || !handoff.isAfter(cutoff) || handoff.isAfter(now.plusSeconds(8*86400)) ||
            r.minimum()<2 || r.capacity()!=r.minimum() || r.capacity()>80 || r.tripFee()<=0 || r.tripFee()>20_000 || r.tripFee()%r.capacity()!=0)
            throw Errors.bad("Choisissez une remise dans les 8 jours, un nombre fixe et un tarif divisible en centimes.");
        Timestamp closes=Timestamp.from(cutoff), delivery=Timestamp.from(handoff);
        if(r.dropLat()!=null || r.dropLon()!=null) Delivery.validateCoordinates(r.dropLat(),r.dropLon());
        var owner=merchant(user);
        String id=UUID.randomUUID().toString();
        return tx.execute(s -> {
            db.update("""
                insert into slot(id,merchant_id,owner_id,merchant_name,zone,point,closes_at,handoff_at,minimum,capacity,trip_fee,drop_lat,drop_lon,status)
                values(?,?,?,?,?,?,?,?,?,?,?,?,?,'OFFERED')
                """,id,owner.get("id"),user,owner.get("name"),owner.get("zone"),point,closes,delivery,
                r.minimum(),r.capacity(),r.tripFee(),r.dropLat(),r.dropLon());
            audit(user,"PUBLISH",id,"Proposition aux livreurs");
            invite("COURIER",id,"Nouvelle course · "+owner.get("name"),point+" · Voir le tarif et accepter",(String)owner.get("zone"));
            return slot(id);
        });
    }

    @SuppressWarnings("unchecked")
    private Map<String,Object> merchant(String user) {
        try { return catalog.get().uri(uri -> uri.path("/merchant").queryParam("owner",user).build()).retrieve().body(Map.class); }
        catch (HttpClientErrorException.Forbidden e) { throw Errors.forbidden(); }
        catch (RestClientException e) { throw Errors.unavailable(); }
    }

    @PostMapping("/checkout/{slotId}")
    Map<String,Object> checkout(Authentication auth,@PathVariable String slotId,@RequestBody Checkout request) {
        String customer=Security.require(auth,"CUSTOMER");
        String name=Optional.ofNullable(((Jwt)auth.getPrincipal()).getClaimAsString("given_name")).orElse("Habitant");
        String key=Errors.text(request.requestKey(),90,"Identifiant de commande");
        List<Catalog.Item> items=validatedItems(request.items());
        String payload=Json.write(json,Map.of("slot",slotId,"items",items));
        if(!zone(customer,"CUSTOMER").equals(slot(slotId).get("zone"))) throw Errors.forbidden();
        var staged=tx.execute(s -> stage(slotId,customer,name,key,payload));
        String id=(String)staged.get("id");
        if(!"RESERVING".equals(staged.get("status"))) return getBasket(id);
        Catalog.Reservation reserve;
        try {
            reserve=catalog.post().uri("/reserve/{id}",id).body(new Catalog.Reserve((String)staged.get("merchant_id"),items))
                .retrieve().body(Catalog.Reservation.class);
        } catch (HttpClientErrorException.Conflict e) {
            tx.executeWithoutResult(s -> refuse(id));
            throw Errors.conflict("Un prix ou une disponibilité a changé. Vérifiez votre panier.");
        } catch (RestClientException e) { throw Errors.unavailable(); }
        if (reserve == null) throw Errors.unavailable();
        boolean accepted=Boolean.TRUE.equals(tx.execute(s -> complete(slotId,id,items,reserve)));
        if(!accepted) throw Errors.conflict("Le créneau est fermé ou complet. Aucune commande n’a été confirmée.");
        return getBasket(id);
    }

    private List<Catalog.Item> validatedItems(List<Catalog.Item> items) {
        if (items==null || items.isEmpty() || items.size()>25) throw Errors.bad("Le panier contient de 1 à 25 produits.");
        var ids=new HashSet<String>();
        for(var item:items) {
            if(item==null || item.quantity()<1 || item.quantity()>99 || item.price()<1 || item.price()>100_000 ||
                !ids.add(Errors.text(item.productId(),90,"Produit"))) throw Errors.bad("Produit ou quantité invalide.");
        }
        return items.stream().sorted(Comparator.comparing(Catalog.Item::productId)).toList();
    }

    private Map<String,Object> stage(String slotId,String customer,String name,String key,String body) {
        var slot=lockedSlot(slotId);
        var previous=db.queryForList("""
            select id,status,request_body=?::jsonb as same from basket where customer=? and request_key=?
            """,body,customer,key);
        if(!previous.isEmpty()) return previousRequest(previous.getFirst(),slot.get("merchant_id"));
        if(!open(slot) || countConfirmed(slotId)>=(int)slot.get("capacity")) throw Errors.conflict("Ce créneau est fermé ou complet.");
        String id=UUID.randomUUID().toString();
        int changed=db.update("""
            insert into basket(id,slot_id,customer,customer_name,request_key,request_body,status,max_fee)
            values(?,?,?,?,?,?::jsonb,'RESERVING',?) on conflict do nothing
            """,id,slotId,customer,name,key,body,Business.ceiling((int)slot.get("trip_fee"),(int)slot.get("minimum")));
        if(changed==0) {
            previous=db.queryForList("select id,status,request_body=?::jsonb as same from basket where customer=? and request_key=?",body,customer,key);
            if(!previous.isEmpty()) return previousRequest(previous.getFirst(),slot.get("merchant_id"));
            throw Errors.conflict("Vous avez déjà un panier sur ce créneau.");
        }
        return Map.of("id",id,"status","RESERVING","merchant_id",slot.get("merchant_id"));
    }

    private Map<String,Object> previousRequest(Map<String,Object> old,Object merchant) {
        if(!Boolean.TRUE.equals(old.get("same"))) throw Errors.conflict("Cette référence est associée à une autre demande.");
        if("REJECTED".equals(old.get("status"))) throw Errors.conflict("Cette tentative a été refusée. Recommencez avec un panier actualisé.");
        old.put("merchant_id",merchant);
        return old;
    }

    private boolean complete(String slotId,String id,List<Catalog.Item> items,Catalog.Reservation reserve) {
        var slot=lockedSlot(slotId);
        String status=db.queryForObject("select status from basket where id=? for update",String.class,id);
        if(!"RESERVING".equals(status)) return !"REJECTED".equals(status);
        if(!open(slot) || !"RESERVED".equals(reserve.status()) || countConfirmed(slotId)>=(int)slot.get("capacity")) {
            refuse(id);
            return false;
        }
        int total=items.stream().mapToInt(i->i.quantity()*i.price()).sum();
        db.update("update basket set status='CONFIRMED',subtotal=?,items=?::jsonb where id=?",total,Json.write(json,reserve.lines()),id);
        if(countConfirmed(slotId)==(int)slot.get("capacity")) finish(slot,"system","Tous les paniers sont confirmés");
        return true;
    }

    private void refuse(String id) {
        if(db.update("update basket set status='REJECTED' where id=? and status='RESERVING'",id)==1)
            bus.publish("stock.release",Map.of("order",id));
    }

    private Map<String,Object> lockedSlot(String id) {
        return first(db.queryForList("select * from slot where id=? for update",id),"Créneau introuvable.");
    }

    private boolean open(Map<String,Object> slot) {
        Instant until=((Timestamp)slot.get("closes_at")).toInstant();
        return "OPEN".equals(slot.get("status")) && db.queryForObject("select clock_timestamp()",Timestamp.class).toInstant().isBefore(until);
    }

    private int countConfirmed(String slot) {
        return db.queryForObject("select count(*) from basket where slot_id=? and status='CONFIRMED'",Integer.class,slot);
    }

    @GetMapping("/mine")
    List<Map<String,Object>> mine(Authentication auth) {
        String user=Security.require(auth,"CUSTOMER");
        return baskets("where b.customer=? order by b.created_at desc limit 70",user);
    }

    @PostMapping("/mine/{id}/withdraw")
    void withdraw(Authentication auth,@PathVariable String id) {
        String user=Security.require(auth,"CUSTOMER");
        tx.executeWithoutResult(t -> {
            var row=first(db.queryForList("select slot_id from basket where id=? and customer=?",id,user),"Panier introuvable.");
            var slot=lockedSlot((String)row.get("slot_id"));
            if(!open(slot) || db.update("update basket set status='CANCELLED' where id=? and customer=? and status='CONFIRMED'",id,user)!=1)
                throw Errors.conflict("Annulation impossible. Actualisez vos paniers.");
            bus.publish("stock.release",Map.of("order",id));
            bus.notice(user,"Panier annulé","Votre place a été libérée.",id);
            audit(user,"WITHDRAW",id,"Annulation avant clôture");
        });
    }

    record Feedback(int stars,Boolean spontaneous) {}

    @PostMapping("/mine/{id}/feedback")
    void feedback(Authentication auth,@PathVariable String id,@RequestBody Feedback response) {
        String user=Security.require(auth,"CUSTOMER");
        if(response.stars()<1 || response.stars()>5) throw Errors.bad("Note attendue entre 1 et 5.");
        if(db.update("""
            insert into feedback(basket_id,stars,spontaneous)
            select id,?,? from basket where id=? and customer=? and status='DELIVERED'
            on conflict do nothing
            """,response.stars(),response.spontaneous(),id,user)!=1)
            throw Errors.conflict("Avis déjà envoyé ou panier non livré à ce compte.");
    }

    @GetMapping("/manage/impact")
    Map<String,Object> impact(Authentication auth) {
        String actor=Security.require(auth,"MERCHANT","ADMIN");
        return db.queryForMap("""
            with scope as (select * from slot where ? or owner_id=?)
            select (select count(*) from scope where status='VALIDATED') validated,
                   (select count(*) from scope where status='CANCELLED') cancelled,
                   count(*) delivered, coalesce(sum(b.subtotal),0) sales,
                   coalesce(sum(b.final_fee),0) fees,
                   count(f.stars) reviews, round(avg(f.stars),1) rating,
                   count(f.spontaneous) answers, count(*) filter(where f.spontaneous) spontaneous,
                   coalesce(sum(b.subtotal) filter(where f.spontaneous),0) spontaneous_sales
            from basket b join scope s on b.slot_id=s.id left join feedback f on b.id=f.basket_id
            where b.status='DELIVERED'
            """,Security.is(auth,"ADMIN"),actor);
    }

    @GetMapping("/manage/slots/{id}/baskets")
    List<Map<String,Object>> preparation(Authentication auth,@PathVariable String id) {
        Security.require(auth,"MERCHANT","ADMIN");
        var slot=first(db.queryForList("select owner_id from slot where id=?",id),"Créneau introuvable.");
        if(!Security.is(auth,"ADMIN") && !auth.getName().equals(slot.get("owner_id"))) throw Errors.forbidden();
        return baskets("where b.slot_id=? and b.status not in ('RESERVING','REJECTED') order by b.created_at",id);
    }

    private Map<String,Object> getBasket(String id) {
        return first(baskets("where b.id=?",id),"Panier introuvable.");
    }

    private List<Map<String,Object>> baskets(String where,Object arg) {
        var result=db.queryForList("""
            select b.id,b.slot_id,b.status,b.subtotal,b.max_fee,b.final_fee,b.customer_name,b.items::text,
            s.point,s.merchant_name,s.handoff_at,s.status slot_status,
            exists(select 1 from feedback f where f.basket_id=b.id) reviewed,
            (s.status='OPEN' and s.closes_at>now() and b.status='CONFIRMED') can_withdraw
            from basket b join slot s on s.id=b.slot_id
            """+" "+where,arg);
        for(var row:result) row.put("items",Json.value(json,(String)row.get("items")));
        return result;
    }

    @PostMapping("/manage/slots/{id}/close")
    Map<String,Object> close(Authentication auth,@PathVariable String id,
                             @RequestParam(defaultValue="false") boolean simulation) {
        Security.require(auth,"MERCHANT","ADMIN");
        tx.executeWithoutResult(s -> {
            var slot=lockedSlot(id);
            if(!Security.is(auth,"ADMIN") && !auth.getName().equals(slot.get("owner_id"))) throw Errors.forbidden();
            if (simulation && !demo) throw Errors.forbidden();
            if (open(slot) && !simulation) throw Errors.conflict("L’heure limite n’est pas encore atteinte.");
            finish(slot,auth.getName(),simulation?"Clôture de simulation":"Clôture manuelle");
        });
        return slot(id);
    }

    @PostMapping("/manage/slots/{id}/cancel")
    Map<String,Object> cancel(Authentication auth,@PathVariable String id,@RequestBody Intervention action) {
        String actor=Security.require(auth,"MERCHANT","ADMIN");
        String reason=Errors.text(action.reason(),200,"Motif");
        tx.executeWithoutResult(s -> {
            var slot=lockedSlot(id);
            if(!Security.is(auth,"ADMIN") && !actor.equals(slot.get("owner_id"))) throw Errors.forbidden();
            if(!List.of("OPEN","OFFERED").contains(slot.get("status"))) throw Errors.conflict("Créneau déjà clôturé.");
            cancelSlot(id,reason);
            audit(actor,"CANCEL",id,reason);
        });
        return slot(id);
    }

    @Scheduled(fixedDelay=4000)
    void due() {
        var due=db.queryForList("select id from slot where status in ('OFFERED','OPEN') and closes_at<=now() order by closes_at limit 30",String.class);
        for(String id:due) tx.executeWithoutResult(s -> finish(lockedSlot(id),"scheduler","Heure limite atteinte"));
    }

    @Scheduled(fixedDelay=15000)
    void recoverPending() {
        var stale=db.queryForList("select id,slot_id from basket where status='RESERVING' and created_at < now()-interval '3 minutes' limit 50");
        for(var row:stale) tx.executeWithoutResult(s -> {
            lockedSlot((String)row.get("slot_id"));
            refuse((String)row.get("id"));
        });
    }

    private void finish(Map<String,Object> slot,String actor,String why) {
        if("OFFERED".equals(slot.get("status"))) {
            if("scheduler".equals(actor)) cancelSlot((String)slot.get("id"),"Aucun livreur disponible.");
            else throw Errors.conflict("En attente d’un livreur.");
            return;
        }
        if(!"OPEN".equals(slot.get("status"))) return;
        String id=(String)slot.get("id");
        var orders=db.queryForList("select id,customer,customer_name,subtotal from basket where slot_id=? and status='CONFIRMED' order by id",id);
        refusePending(id);
        if(orders.size()<(int)slot.get("minimum")) {
            cancelSlot(id,"Le minimum de paniers n’a pas été atteint.");
            audit(actor,"CLOSE_CANCELLED",id,why);
            return;
        }
        var shares=Business.split((int)slot.get("trip_fee"),orders.stream().map(o->(String)o.get("id")).toList());
        db.update("update slot set status='VALIDATED' where id=?",id);
        for(var order:orders) {
            String oid=(String)order.get("id"), customer=(String)order.get("customer");
            int share=shares.get(oid);
            db.update("update basket set final_fee=? where id=?",share,oid);
            order.put("due",(int)order.get("subtotal")+share);
            bus.publish("stock.consume",Map.of("order",oid));
            bus.notice(customer,"Votre créneau est confirmé","Votre panier est prévu pour le départ groupé.",oid);
        }
        var payload=new HashMap<String,Object>();
        if(slot.get("courier_id")!=null) payload.put("courier",slot.get("courier_id"));
        if(slot.get("drop_lat")!=null) {
            payload.put("dropLat",slot.get("drop_lat"));
            payload.put("dropLon",slot.get("drop_lon"));
        }
        payload.put("tripFee",slot.get("trip_fee"));
        payload.putAll(Map.of("slot",id,"merchant",slot.get("merchant_name"),"owner",slot.get("owner_id"),
            "point",slot.get("point"),"orders",orders,"handoff",((Timestamp)slot.get("handoff_at")).toInstant().toString()));
        bus.publish("slot.validated",payload);
        audit(actor,"CLOSE_VALIDATED",id,why);
    }

    private void refusePending(String slot) {
        var pending=db.queryForList("select id from basket where slot_id=? and status='RESERVING'",String.class,slot);
        for(String id:pending) refuse(id);
    }

    private void cancelSlot(String slot,String reason) {
        refusePending(slot);
        db.update("update slot set status='CANCELLED' where id=?",slot);
        var info=lockedSlot(slot);
        if(info.get("courier_id")!=null) bus.notice((String)info.get("courier_id"),"Course annulée",reason,"");
        bus.notice((String)info.get("owner_id"),"Créneau annulé",reason,"");
        var changed=db.queryForList("update basket set status='CANCELLED' where slot_id=? and status='CONFIRMED' returning id,customer",slot);
        for(var row:changed) {
            var id=(String)row.get("id");
            bus.publish("stock.release",Map.of("order",id));
            bus.notice((String)row.get("customer"),"Créneau annulé",reason,id);
        }
    }

    @RabbitListener(queues="jm3a.orders")
    void syncDelivery(Message message) {
        bus.handle(message,event -> {
            String state=event.field("state");
            var known=Map.of("EN_ROUTE",List.of("CONFIRMED"),"ARRIVED",List.of("CONFIRMED","EN_ROUTE"),
                             "DELIVERED",List.of("CONFIRMED","EN_ROUTE","ARRIVED"),"ABSENT",List.of("CONFIRMED","EN_ROUTE","ARRIVED"));
            var previous=known.get(state);
            if(previous!=null) db.update("update basket set status=? where id=? and status=any(string_to_array(?,','))",
                state,event.field("order"),String.join(",",previous));
        });
    }

    @GetMapping("/manage/audit")
    List<Map<String,Object>> audit(Authentication auth) {
        Security.require(auth,"ADMIN");
        return db.queryForList("select * from audit order by occurred_at desc limit 150");
    }

    private void audit(String actor,String action,String target,String reason) {
        db.update("insert into audit(actor,action,target,reason) values(?,?,?,?)",actor,action,target,reason);
    }

    static Map<String,Object> first(List<Map<String,Object>> rows,String message) {
        if(rows.isEmpty()) throw Errors.missing(message);
        return rows.getFirst();
    }
}
