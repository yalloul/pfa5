package com.hackerrank.orm;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Set;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class ItemService {
    private static final Set<String> SORT_FIELDS = Set.of(
            "itemId", "itemName", "itemEnteredByUser", "itemEnteredDate",
            "itemBuyingPrice", "itemSellingPrice", "itemLastModifiedDate",
            "itemLastModifiedByUser", "itemStatus");

    private final ItemRepository repository;
    private final JdbcTemplate jdbc;

    public ItemService(ItemRepository repository, JdbcTemplate jdbc) {
        this.repository = repository;
        this.jdbc = jdbc;
    }

    @Transactional
    public Item create(Item item) {
        if (item.getItemId() == null) {
            int id;
            do {
                id = jdbc.queryForObject("SELECT NEXT VALUE FOR inventory_item_id_seq", Integer.class);
            } while (repository.existsById(id));
            item.setItemId(id);
        } else if (repository.existsById(item.getItemId())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Item ID already exists");
        }

        Instant now = Instant.now().truncatedTo(ChronoUnit.MILLIS);
        if (item.getItemEnteredDate() == null) {
            item.setItemEnteredDate(now);
        }
        if (item.getItemLastModifiedDate() == null) {
            item.setItemLastModifiedDate(now);
        }
        if (item.getItemStatus() == null) {
            item.setItemStatus(ItemStatus.AVAILABLE);
        }

        try {
            return repository.saveAndFlush(item);
        } catch (DataIntegrityViolationException ex) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Could not insert item", ex);
        }
    }

    @Transactional
    public Item update(int itemId, Item changes) {
        Item item = get(itemId);
        if (changes.getItemName() != null) {
            item.setItemName(changes.getItemName());
        }
        if (changes.getItemEnteredByUser() != null) {
            item.setItemEnteredByUser(changes.getItemEnteredByUser());
        }
        if (changes.getItemEnteredDate() != null) {
            item.setItemEnteredDate(changes.getItemEnteredDate());
        }
        if (changes.getItemBuyingPrice() != null) {
            item.setItemBuyingPrice(changes.getItemBuyingPrice());
        }
        if (changes.getItemSellingPrice() != null) {
            item.setItemSellingPrice(changes.getItemSellingPrice());
        }
        if (changes.getItemLastModifiedByUser() != null) {
            item.setItemLastModifiedByUser(changes.getItemLastModifiedByUser());
        }
        if (changes.getItemStatus() != null) {
            item.setItemStatus(changes.getItemStatus());
        }
        Instant modifiedAt = changes.getItemLastModifiedDate();
        if (modifiedAt == null) {
            modifiedAt = Instant.now().truncatedTo(ChronoUnit.MILLIS);
        }
        item.setItemLastModifiedDate(modifiedAt);
        return item;
    }

    @Transactional
    public void delete(int itemId) {
        if (repository.deleteItem(itemId) == 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Item ID does not exist");
        }
    }

    @Transactional
    public void deleteAll() {
        repository.deleteAllInBatch();
    }

    public Item get(int itemId) {
        return repository.findById(itemId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Item ID does not exist"));
    }

    public List<Item> list() {
        return repository.findAll(Sort.by("itemId"));
    }

    public List<Item> filter(ItemStatus status, String enteredBy) {
        return repository.findByItemStatusAndItemEnteredByUserOrderByItemId(status, enteredBy);
    }

    public List<Item> page(int pageSize, int page, String sortBy) {
        if (pageSize < 1 || page < 0 || !SORT_FIELDS.contains(sortBy)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid pagination or sort field");
        }

        Sort sort = Sort.by(sortBy);
        if (!"itemId".equals(sortBy)) {
            sort = sort.and(Sort.by("itemId"));
        }
        return repository.findAll(PageRequest.of(page, pageSize, sort)).getContent();
    }
}
