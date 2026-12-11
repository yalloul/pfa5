import java.io.*;
import java.util.*;

interface IProduct {
    void setId(int id);
    int getId();
    void setName(String name);
    String getName();
    void setCategory(String category);
    String getCategory();
    void setPrice(int price);
    int getPrice();
}

interface IShoppingCart {
    void addProduct(IProduct product, int quantity);
    void removeProduct(IProduct product, int quantity);
    int checkout();
    Map<String, Integer> productCategoryWithPrice();
    List<ProductCount> productWithCount();
}

class ProductCount {
    String name;
    int quantity;
    int price;
    
    ProductCount(String name, int quantity, int price) {
        this.name = name;
        this.quantity = quantity;
        this.price = price;
    }
}

class Product implements IProduct {
    private int id;
    private String name;
    private String category;
    private int price;
    
    @Override
    public int getId(){
        return id;
    }
    
    public void setId(int id){
        this.id= id;
    }
    
    public String getName(){
        return name;
    }
    
    public void setName(String name){
        this.name = name;
    }
    public String getCategory(){
        return category;
    }
    public void setCategory(String category){
        this.category = category;
    }
    public int getPrice(){
        return price;
    }
    public void setPrice(int price){
        this.price=price;
    }
}








class ShoppingCart implements IShoppingCart {
    
    private Map<IProduct, Integer> cart = new HashMap<IProduct, Integer>();
    
    public void  addProduct(IProduct product, int quantity){
        if(quantity<=0){
            return;
        }
        
        if (cart.containsKey(product)){
            cart.put(product, cart.get(product)+ quantity);
        }else{
            cart.put(product, quantity);
            }
            
        
    }
    
    public void removeProduct(IProduct product , int quantity){
        if (!cart.containsKey(product) || quantity<=0){
            return;
        }
        
        int remaining = cart.get(product)-quantity;
        
        if (remaining<=0){
            cart.remove(product);
        }else{
            cart.put(product,remaining);
        }
    }
    
    public int checkout(){
        int total = 0;
        for (Map.Entry<IProduct,Integer> entry : cart.entrySet()){
            total += entry.getKey().getPrice()*entry.getValue();
        }
        
        return total;
    }
    public Map<String , Integer> productCategoryWithPrice(){
        Map<String , Integer> result= new TreeMap<String,Integer>();
        
        for (Map.Entry<IProduct, Integer> entry : cart.entrySet()){
            IProduct product = entry.getKey();
            String category = product.getCategory();
            int total = product.getPrice()*entry.getValue();
            
            if (result.containsKey(category)){
                result.put(category,result.get(category)+total);
            }else{
                result.put(category,total);
            }
        }
        return result;
    }
    
    @Override
    public List<ProductCount> productWithCount() {
        List<ProductCount> result = new ArrayList<>();
        List<IProduct> products = new ArrayList<>(cart.keySet());
        Collections.sort(products, Comparator.comparing(IProduct::getName));

        for (IProduct product : products) {
            result.add(new ProductCount(product.getName(), cart.get(product), product.getPrice()));
        }
        return result;
    }
}

public class Solution {
    public static void main(String[] args) throws IOException {
        BufferedReader br = new BufferedReader(new InputStreamReader(System.in));
        PrintWriter out = new PrintWriter(System.out);

        List<IProduct> products = new ArrayList<>();

        int pCount = Integer.parseInt(br.readLine().trim());
        for (int i = 1; i <= pCount; i++) {
            String[] a = br.readLine().trim().split(" ");
            IProduct e = new Product();
            e.setId(Integer.parseInt(a[0]));
            e.setName(a[1]);
            e.setCategory(a[2]);
            e.setPrice(Integer.parseInt(a[3]));
            products.add(e);
        }

        IShoppingCart cart = new ShoppingCart();

        int sCount = Integer.parseInt(br.readLine().trim());
        for (int i = 1; i <= sCount; i++) {
            String[] a = br.readLine().trim().split(" ");
            int productId = Integer.parseInt(a[0]);
            int quantity = Integer.parseInt(a[1]);
            IProduct p = null;
            for (IProduct product : products) {
                if (product.getId() == productId) {
                    p = product;
                    break;
                }
            }
            if (p != null) {
                cart.addProduct(p, quantity);
            }
        }

        int totalAmount = cart.checkout();
        out.println("Total Amount:" + totalAmount);

        Map<String, Integer> productCategoryWithPrice = cart.productCategoryWithPrice();
        for (Map.Entry<String, Integer> item : productCategoryWithPrice.entrySet()) {
            out.println(item.getKey() + ": " + item.getValue());
        }

        List<ProductCount> productWithCount = cart.productWithCount();
        for (ProductCount item : productWithCount) {
            out.println(item.name + "(" + item.quantity + "): " + item.price);
        }

        out.flush();
        out.close();
    }
}
