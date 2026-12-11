package com.hackerrank.orm;

import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/app/item")
public class ItemController {
    private final ItemService service;

    public ItemController(ItemService service) {
        this.service = service;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Item create(@RequestBody Item item) {
        return service.create(item);
    }

    @PutMapping("/{itemId}")
    public Item update(@PathVariable("itemId") int itemId, @RequestBody Item changes) {
        return service.update(itemId, changes);
    }

    @DeleteMapping("/{itemId}")
    public void delete(@PathVariable("itemId") int itemId) {
        service.delete(itemId);
    }

    @DeleteMapping
    public void deleteAll() {
        service.deleteAll();
    }

    @GetMapping("/{itemId}")
    public Item get(@PathVariable("itemId") int itemId) {
        return service.get(itemId);
    }

    @GetMapping
    public List<Item> list() {
        return service.list();
    }

    @GetMapping(params = {"itemStatus", "itemEnteredByUser", "!page"})
    public List<Item> filter(@RequestParam("itemStatus") ItemStatus status,
                             @RequestParam("itemEnteredByUser") String enteredBy) {
        return service.filter(status, enteredBy);
    }

    @GetMapping(params = {"pageSize", "page", "sortBy"})
    public List<Item> page(@RequestParam("pageSize") int pageSize,
                           @RequestParam("page") int page,
                           @RequestParam("sortBy") String sortBy) {
        return service.page(pageSize, page, sortBy);
    }
}
