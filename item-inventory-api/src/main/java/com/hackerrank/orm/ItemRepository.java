package com.hackerrank.orm;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface ItemRepository extends JpaRepository<Item, Integer> {
    List<Item> findByItemStatusAndItemEnteredByUserOrderByItemId(
            ItemStatus itemStatus, String itemEnteredByUser);

    @Modifying
    @Query("delete from Item item where item.itemId = :itemId")
    int deleteItem(@Param("itemId") int itemId);
}
