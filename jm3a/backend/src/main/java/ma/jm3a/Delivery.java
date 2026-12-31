package ma.jm3a;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.*;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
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

@RestController
@RequestMapping("/api/delivery")
@ConditionalOnProperty(name="jm3a.service",havingValue="delivery")
class Delivery {
    final JdbcTemplate db;
    final Messaging bus;
    final TransactionTemplate tx;
    final byte[] secret;
    final boolean demo;

    Delivery(JdbcTemplate db,Messaging bus,TransactionTemplate tx,
             @Value("${jm3a.proof-secret}") String secret,@Value("${jm3a.demo}") boolean demo) {
        this.db=db;this.bus=bus;this.tx=tx;this.secret=secret.getBytes(StandardCharsets.UTF_8);this.demo=demo;
    }

    record Assign(String courier,String reason) {}
    record Start(boolean simulation) {}
    record Position(Double latitude,Double longitude) {}

    static void validateCoordinates(Double lat,Double lon) {
        if(lat==null || lon==null || !Double.isFinite(lat) || !Double.isFinite(lon) ||
           Math.abs(lat)>90 || Math.abs(lon)>180) throw Errors.bad("Position invalide.");
    }
    record Proof(String code,int received) {}
    record Absent(String reason) {}
    record Progress(int percent) {}

    @RabbitListener(queues="jm3a.delivery")
    void create(Message message) {
        bus.handle(message,event -> {
            String batch=UUID.randomUUID().toString();
            int inserted=db.update("""
                insert into delivery_batch(id,slot_id,merchant,owner_id,point,handoff_at,state,courier_id,trip_fee,drop_lat,drop_lon)
                values(?,?,?,?,?, ?,case when cast(? as text) is null then 'WAITING' else 'ASSIGNED' end,?,?,?,?) on conflict(slot_id) do nothing
                """,batch,event.field("slot"),event.field("merchant"),event.field("owner"),event.field("point"),
                Timestamp.from(Instant.parse(event.field("handoff"))),event.field("courier"),event.field("courier"),event.payload().get("tripFee"),event.payload().get("dropLat"),event.payload().get("dropLon"));
            if(inserted==0) return;
            if(event.field("courier")!=null) {
                audit(event.field("courier"),"ASSIGN",batch,"Créneau accepté avant ouverture");
                bus.notice(event.field("courier"),"Course confirmée",event.field("merchant")+" · "+event.field("point"),"");
            }
            if(event.payload().get("orders") instanceof List<?> orders) for(Object item:orders) {
                var row=(Map<?,?>)item;
                db.update("insert into handoff(order_id,batch_id,customer,customer_name,due) values(?,?,?,?,?)",
                    row.get("id"),batch,row.get("customer"),row.get("customer_name"),row.get("due"));
            }
            bus.notice(event.field("owner"),"Lot à préparer","Le créneau est validé. Préparez un sac par panier.","");
        });
    }

    @GetMapping("/batches")
    List<Map<String,Object>> batches(Authentication auth) {
        String actor=Security.require(auth,"ADMIN","MERCHANT","COURIER");
        return db.queryForList("""
            select b.*, c.name courier_name,
            floor(extract(epoch from (b.finished_at-b.collected_at)))::bigint elapsed_seconds,
            (select coalesce(sum(received),0) from handoff h where h.batch_id=b.id) collected_cash,
            (select count(*) from handoff h where h.batch_id=b.id) bags,
            (select count(*) from handoff h where h.batch_id=b.id and h.state='DELIVERED') delivered
            from delivery_batch b left join courier c on b.courier_id=c.id
            where ? or b.owner_id=? or b.courier_id=? order by b.created_at desc limit 100
            """,Security.is(auth,"ADMIN"),actor,actor);
    }

    @GetMapping("/couriers")
    List<Map<String,Object>> couriers(Authentication auth) {
        Security.require(auth,"ADMIN");
        return db.queryForList("select * from courier order by last_seen desc limit 100");
    }

    @PostMapping("/couriers/presence")
    void presence(Authentication auth) {
        String user=Security.require(auth,"COURIER");
        String name=Optional.ofNullable(((Jwt)auth.getPrincipal()).getClaimAsString("given_name")).orElse("Livreur");
        db.update("insert into courier(id,name) values(?,?) on conflict(id) do update set name=excluded.name,last_seen=now()",user,name);
    }

    @GetMapping("/batches/{id}")
    Map<String,Object> details(Authentication auth,@PathVariable String id) {
        var batch=find(id,false);
        staff(auth,batch);
        batch.put("handoffs",db.queryForList("""
            select order_id,customer_name,due,received,state,recorded_at from handoff where batch_id=? order by customer_name
            """,id));
        attachTrace(batch);
        return batch;
    }

    @GetMapping("/track/{orderId}")
    Map<String,Object> track(Authentication auth,@PathVariable String orderId) {
        String customer=Security.require(auth,"CUSTOMER");
        var result=Orders.first(db.queryForList("""
            select b.id,b.drop_lat,b.drop_lon,b.point,b.merchant,b.state,b.prepared,b.handoff_at,b.simulated,b.arrived_at,
              case when b.state in ('EN_ROUTE','ARRIVED') and h.state='PENDING' then b.latitude end latitude,
              case when b.state in ('EN_ROUTE','ARRIVED') and h.state='PENDING' then b.longitude end longitude,
              b.route_progress,b.updated_at,c.name courier_name,h.state order_state,h.due,h.received
            from handoff h join delivery_batch b on h.batch_id=b.id left join courier c on c.id=b.courier_id
            where h.order_id=? and h.customer=?
            """,orderId,customer),"Suivi disponible dès qu’un lot est créé.");
        if("ARRIVED".equals(result.get("state")) && "PENDING".equals(result.get("order_state")) && proofAvailable(result))
            result.put("code",code(orderId));
        result.remove("arrived_at");
        attachTrace(result);
        return result;
    }

    private void attachTrace(Map<String,Object> result) {
        boolean simulated = Boolean.TRUE.equals(result.get("simulated"));
        if (demo && DemoRoute.matches(result) &&
            ("ASSIGNED".equals(result.get("state")) ||
                (simulated && result.get("latitude") != null))) {
            result.put("planned_route", DemoRoute.trace());
        }
        if (!"EN_ROUTE".equals(result.get("state")) ||
            !result.containsKey("latitude") || result.get("latitude")==null) return;
        result.put("position_at",db.queryForObject("select max(created_at) from movement where batch_id=?",Timestamp.class,result.get("id")));
        result.put("trace",db.queryForList("""
            select point_lat,point_lon from (select id, point_lat,point_lon from movement
            where batch_id=? and simulated=? order by id desc limit 60) recent order by id
            """,result.get("id"),simulated));
    }

    @Scheduled(fixedDelay=3_600_000)
    void purgeOldPositions() {
        db.update("delete from movement where created_at < now()-interval '7 days'");
        db.update("update delivery_batch set latitude=null,longitude=null where state='FINISHED' and latitude is not null and updated_at < now()-interval '7 days'");
    }

    @PostMapping("/batches/{id}/assign")
    void assign(Authentication auth,@PathVariable String id,@RequestBody Assign request) {
        String actor=Security.require(auth,"ADMIN");
        String courier=Errors.text(request.courier(),100,"Livreur");
        String reason=Errors.text(request.reason(),200,"Motif");
        tx.executeWithoutResult(s -> {
            var b=find(id,true);
            if(!List.of("WAITING","ASSIGNED").contains(b.get("state"))) throw Errors.conflict("Réassignation possible avant la collecte.");
            if(db.queryForObject("select count(*) from courier where id=?",Integer.class,courier)==0) throw Errors.missing("Livreur inconnu.");
            db.update("update delivery_batch set state='ASSIGNED',courier_id=?,updated_at=now() where id=?",courier,id);
            audit(actor,"ASSIGN",id,reason);
            bus.notice(courier,"Nouveau lot à livrer",(String)b.get("point"),"");
        });
    }

    @PostMapping("/batches/{id}/ready")
    void ready(Authentication auth,@PathVariable String id) {
        String actor=Security.require(auth,"MERCHANT");
        tx.executeWithoutResult(s -> {
            var b=find(id,true);
            if(!actor.equals(b.get("owner_id"))) throw Errors.forbidden();
            if(Boolean.TRUE.equals(b.get("prepared"))) return;
            if(!List.of("WAITING","ASSIGNED").contains(b.get("state"))) throw Errors.conflict("Ce lot a déjà été collecté.");
            db.update("update delivery_batch set prepared=true,updated_at=now() where id=?",id);
            audit(actor,"READY",id,"Sacs prêts pour la collecte");
        });
    }

    @PostMapping("/batches/{id}/collect")
    void collect(Authentication auth,@PathVariable String id,@RequestBody Start request) {
        String actor=Security.require(auth,"COURIER");
        if(request.simulation()&&!demo) throw Errors.forbidden();
        tx.executeWithoutResult(s -> {
            var b=ownedBatch(actor,id);
            Business.transition((String)b.get("state"),"ASSIGNED");
            if(!Boolean.TRUE.equals(b.get("prepared"))) throw Errors.conflict("Le commerçant doit marquer les sacs prêts.");
            db.update("update delivery_batch set state='EN_ROUTE',collected_at=now(),simulated=?,updated_at=now() where id=?",request.simulation(),id);
            if(request.simulation()) advance(b,0);
            audit(actor,"COLLECT",id,request.simulation()?"Simulation activée":"Collecte validée");
            broadcast(id,"EN_ROUTE","Votre livraison est en route","Suivez le trajet depuis votre commande.");
        });
    }

    @PostMapping("/batches/{id}/position")
    void position(Authentication auth,@PathVariable String id,@RequestBody Position p) {
        String actor=Security.require(auth,"COURIER");
        validateCoordinates(p.latitude(),p.longitude());
        tx.executeWithoutResult(s -> {
            var b=ownedBatch(actor,id);
            Business.transition((String)b.get("state"),"EN_ROUTE");
            if(Boolean.TRUE.equals(b.get("simulated"))) throw Errors.conflict("Ce trajet utilise une position simulée.");
            updatePosition(id,0,p.latitude(),p.longitude(),false);
        });
    }

    @PostMapping("/batches/{id}/simulate")
    void simulate(Authentication auth,@PathVariable String id,@RequestBody Progress progress) {
        String actor=Security.require(auth,"COURIER","ADMIN");
        if(!demo || progress.percent()<0 || progress.percent()>100) throw Errors.forbidden();
        tx.executeWithoutResult(s -> {
            var batch=find(id,true);
            if(!Security.is(auth,"ADMIN") && !actor.equals(batch.get("courier_id"))) throw Errors.forbidden();
            Business.transition((String)batch.get("state"),"EN_ROUTE");
            if(!Boolean.TRUE.equals(batch.get("simulated"))) throw Errors.conflict("Activez la simulation à la collecte.");
            advance(batch,Math.max(progress.percent(),(int)batch.get("route_progress")));
        });
    }

    @Scheduled(fixedDelay=3000)
    void simulationTick() {
        if(!demo) return;
        var ids=db.queryForList("select id from delivery_batch where simulated and state='EN_ROUTE' limit 50",String.class);
        for(String id:ids) tx.executeWithoutResult(s -> {
            var batch=find(id,true);
            if("EN_ROUTE".equals(batch.get("state"))) advance(batch,Math.min(100,(int)batch.get("route_progress")+(DemoRoute.matches(batch)?1:5)));
        });
    }

    private void advance(Map<String,Object> batch,int percent) {
        String id=(String)batch.get("id");
        if (DemoRoute.matches(batch)) {
            var position = DemoRoute.position(percent);
            updatePosition(id,percent,position[0],position[1],true);
            if(percent==100) arrive(id,"simulation");
            return;
        }
        double t=percent/100.0;
        double lat=batch.get("drop_lat") instanceof Number n?n.doubleValue():34.055;
        double lon=batch.get("drop_lon") instanceof Number n?n.doubleValue():-6.789;
        updatePosition(id,percent,lat-.006*(1-t),lon-.009*(1-t),true);
        if(percent==100) arrive(id,"simulation");
    }

    private void updatePosition(String id,int progress,double lat,double lon,boolean simulated) {
        db.update("update delivery_batch set latitude=?,longitude=?,route_progress=?,updated_at=now() where id=?",lat,lon,progress,id);
        db.update("insert into movement(batch_id,point_lat,point_lon,simulated,progress) values(?,?,?,?,?)",id,lat,lon,simulated,progress);
    }

    @PostMapping("/batches/{id}/arrive")
    void arrive(Authentication auth,@PathVariable String id) {
        String actor=Security.require(auth,"COURIER");
        tx.executeWithoutResult(s -> {
            var b=ownedBatch(actor,id);
            Business.transition((String)b.get("state"),"EN_ROUTE");
            arrive(id,actor);
        });
    }

    private void arrive(String id,String actor) {
        db.update("update delivery_batch set state='ARRIVED',route_progress=100,updated_at=now(),arrived_at=now() where id=?",id);
        audit(actor,"ARRIVE",id,"Arrivée au point de remise");
        broadcast(id,"ARRIVED","Le livreur est arrivé","Présentez votre code dans l’application.");
    }

    @PostMapping("/batches/{id}/handoffs/{order}/deliver")
    void deliver(Authentication auth,@PathVariable String id,@PathVariable String order,@RequestBody Proof proof) {
        String actor=Security.require(auth,"COURIER");
        String error=tx.execute(s -> {
            var b=ownedBatch(actor,id);
            Business.transition((String)b.get("state"),"ARRIVED");
            if (!proofAvailable(b)) return "Code de remise expiré. Contactez la supervision.";
            var h=lockedHandoff(id,order);
            Business.transition((String)h.get("state"),"PENDING");
            if (h.get("attempts_after") instanceof Timestamp until && until.toInstant().isAfter(Instant.now()))
                return "Trop de tentatives. Réessayez dans cinq minutes.";
            String attempt=proof.code()==null?"":proof.code();
            if(!MessageDigest.isEqual(code(order).getBytes(StandardCharsets.UTF_8),attempt.getBytes(StandardCharsets.UTF_8))) {
                db.update("""
                    update handoff set failed_proofs=case when attempts_after is not null then 1 else failed_proofs+1 end,
                    attempts_after=case when attempts_after is null and failed_proofs>=4 then now()+interval '5 minutes' end
                    where order_id=?
                    """,order);
                return "Code de remise incorrect.";
            }
            if(proof.received()!=(int)h.get("due")) return "Le montant encaissé doit correspondre au montant dû.";
            closeHandoff(id,order,h,actor,"DELIVERED",proof.received(),"Code validé et montant encaissé");
            return null;
        });
        if(error!=null) throw Errors.bad(error);
    }

    @PostMapping("/batches/{id}/handoffs/{order}/absent")
    void absent(Authentication auth,@PathVariable String id,@PathVariable String order,@RequestBody Absent request) {
        String actor=Security.require(auth,"COURIER","ADMIN");
        String reason=Errors.text(request.reason(),200,"Motif");
        tx.executeWithoutResult(s -> {
            var b=Security.is(auth,"ADMIN")?find(id,true):ownedBatch(actor,id);
            Business.transition((String)b.get("state"),"ARRIVED");
            var h=lockedHandoff(id,order);
            Business.transition((String)h.get("state"),"PENDING");
            closeHandoff(id,order,h,actor,"ABSENT",0,reason);
        });
    }

    @PostMapping("/batches/{id}/incident")
    void incident(Authentication auth,@PathVariable String id,@RequestBody Absent request) {
        String actor=Security.require(auth,"ADMIN");
        String reason=Errors.text(request.reason(),200,"Motif de l’incident");
        tx.executeWithoutResult(s -> {
            var batch=find(id,true);
            if(!List.of("ASSIGNED","EN_ROUTE","ARRIVED").contains(batch.get("state")))
                throw Errors.conflict("Aucune opération active à suspendre.");
            db.update("""
                update delivery_batch set resume_state=state,state='INCIDENT',incident_reason=?,updated_at=now()
                where id=?
                """,reason,id);
            audit(actor,"INCIDENT",id,reason);
            notifyIncident(id,"Livraison temporairement suspendue","L’équipe suit votre livraison. Le créneau peut reprendre.");
        });
    }

    @PostMapping("/batches/{id}/resume")
    void resume(Authentication auth,@PathVariable String id,@RequestBody Absent request) {
        String actor=Security.require(auth,"ADMIN");
        String reason=Errors.text(request.reason(),200,"Motif de la reprise");
        tx.executeWithoutResult(s -> {
            var batch=find(id,true);
            Business.transition((String)batch.get("state"),"INCIDENT");
            db.update("""
                update delivery_batch set state=resume_state,resume_state=null,incident_reason=null,updated_at=now()
                where id=?
                """,id);
            audit(actor,"RESUME",id,reason);
            notifyIncident(id,"Votre livraison reprend","Le statut est disponible dans le suivi de votre panier.");
        });
    }

    private void notifyIncident(String batch,String title,String body) {
        for(var order:db.queryForList("select order_id,customer from handoff where batch_id=? and state='PENDING'",batch))
            bus.notice((String)order.get("customer"),title,body,(String)order.get("order_id"));
    }

    private boolean proofAvailable(Map<String,Object> batch) {
        return batch.get("arrived_at") instanceof Timestamp arrival &&
            arrival.toInstant().plusSeconds(4*3600).isAfter(Instant.now());
    }

    private Map<String,Object> lockedHandoff(String id,String order) {
        return Orders.first(db.queryForList("select * from handoff where batch_id=? and order_id=? for update",id,order),"Remise introuvable.");
    }

    private void closeHandoff(String id,String order,Map<String,Object> h,String actor,String state,int received,String reason) {
        db.update("update handoff set state=?,received=?,recorded_at=now() where order_id=?",state,received,order);
        audit(actor,state,order,reason);
        change(order,(String)h.get("customer"),state,
            state.equals("DELIVERED")?"Panier remis":"Remise manquée",
            state.equals("DELIVERED")?"Votre paiement a été enregistré.":reason);
        if(db.queryForObject("select count(*) from handoff where batch_id=? and state='PENDING'",Integer.class,id)==0)
            db.update("update delivery_batch set state='FINISHED',finished_at=now(),updated_at=now() where id=?",id);
    }

    private void broadcast(String batch,String state,String title,String body) {
        for(var h:db.queryForList("select order_id,customer from handoff where batch_id=? and state='PENDING'",batch))
            change((String)h.get("order_id"),(String)h.get("customer"),state,title,body);
    }

    private void change(String order,String customer,String state,String title,String body) {
        bus.publish("order.delivery.state",Map.of("order",order,"state",state));
        bus.notice(customer,title,body,order);
    }

    private Map<String,Object> find(String id,boolean lock) {
        return Orders.first(db.queryForList("select * from delivery_batch where id=?"+(lock?" for update":""),id),"Lot introuvable.");
    }

    private Map<String,Object> ownedBatch(String actor,String id) {
        var b=find(id,true);
        if(!actor.equals(b.get("courier_id"))) throw Errors.forbidden();
        return b;
    }

    private void staff(Authentication auth,Map<String,Object> batch) {
        String actor=Security.require(auth,"ADMIN","MERCHANT","COURIER");
        if(!Security.is(auth,"ADMIN") && !actor.equals(batch.get("owner_id")) && !actor.equals(batch.get("courier_id"))) throw Errors.forbidden();
    }

    private String code(String order) {
        try {
            Mac hmac=Mac.getInstance("HmacSHA256");
            hmac.init(new SecretKeySpec(secret,"HmacSHA256"));
            int number=ByteBuffer.wrap(hmac.doFinal(order.getBytes(StandardCharsets.UTF_8))).getInt();
            return "%06d".formatted(Math.floorMod(number,1_000_000));
        } catch(GeneralSecurityException e) { throw new IllegalStateException(e); }
    }

    @GetMapping("/audit")
    List<Map<String,Object>> audit(Authentication auth) {
        Security.require(auth,"ADMIN");
        return db.queryForList("select * from audit order by occurred_at desc limit 150");
    }

    private void audit(String user,String action,String target,String reason) {
        db.update("insert into audit(actor,action,target,reason) values(?,?,?,?)",user,action,target,reason);
    }
}
