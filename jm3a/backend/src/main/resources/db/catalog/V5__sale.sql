update merchant set name='Carrefour Market',zone='Résidence Amal · Tabriquet, Salé' where id='epicerie-amal';
insert into merchant values ('market-sale','12000000-0000-4000-8000-000000000007','Market Salé','Résidence Amal · Tabriquet, Salé');
alter table product add column photo integer check(photo between 0 and 8);
alter table product add column description text not null default '';
insert into product (id,merchant_id,name,unit,category,price,stock) values
('oeufs','epicerie-amal','Œufs frais','Boîte de 6','Frais',1250,60),
('bananes','epicerie-amal','Bananes','1 kg','Fruits',1450,42),
('miel','epicerie-amal','Miel de fleurs','250 g','Épicerie',3900,30);
update product p set photo=t.photo,description=t.description from (values
('oranges',0,'Douces et juteuses, à presser ou à déguster en quartiers.'),
('tomates',1,'Tomates en grappe, idéales pour une salade ou une chakchouka.'),
('pain',2,'Pain rond au sésame, croûte dorée et mie tendre.'),
('olives',3,'Olives vertes et violettes marinées aux herbes.'),
('lait',4,'Lait entier pasteurisé. À conserver au frais.'),
('menthe',5,'Un bouquet parfumé pour le thé à la marocaine.'),
('oeufs',6,'Six œufs de poule de calibre moyen.'),
('bananes',7,'Chair fondante, pour le goûter ou un jus maison.'),
('miel',8,'Miel ambré et floral pour les crêpes et les baghrirs.')
) as t(id,photo,description) where p.id=t.id;
insert into product(id,merchant_id,name,unit,category,price,stock,photo,description)
select 'sale-'||id,'market-sale',name,unit,category,price+50,50,photo,description from product where merchant_id='epicerie-amal' and photo is not null;
