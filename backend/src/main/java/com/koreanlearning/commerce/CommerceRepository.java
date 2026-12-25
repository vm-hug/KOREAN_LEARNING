package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import com.koreanlearning.common.Page;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

@Repository
class CommerceRepository {
    private static final String PRODUCT_SELECT = """
            SELECT p.*,EXISTS(SELECT 1 FROM entitlements e WHERE e.user_id=:user AND e.product_id=p.id
                    AND e.status='ACTIVE' AND e.starts_at<=now() AND (e.expires_at IS NULL OR e.expires_at>now())) AS purchased,
                   d.owner_id IS NULL AND d.publication_status='PUBLISHED' AND d.access_type='PAID' AS sellable,
                   mapping.provider_product_id
            FROM products p JOIN decks d ON d.id=p.deck_id
            LEFT JOIN product_provider_ids mapping ON mapping.product_id=p.id AND mapping.provider=:provider
            """;
    private static final String ORDER_SELECT = "SELECT o.*,p.deck_id,v.checkout_url FROM orders o JOIN products p ON p.id=o.product_id LEFT JOIN vnpay_checkouts v ON v.order_id=o.id ";
    private final JdbcClient jdbc;

    record ProductRow(Product product, boolean sellable) {}
    record Payment(UUID id, UUID orderId, String provider, String reference, long amount, String currency, Status status) {}

    CommerceRepository(JdbcClient jdbc) { this.jdbc = jdbc; }

    Page<Product> products(UUID user, UUID deck, String provider, boolean checkout, boolean staff, int page, int size) {
        long offset = Page.offset(page,size);
        String filter = """
                WHERE (CAST(:deck AS uuid) IS NULL OR p.deck_id=:deck)
                  AND (:staff OR (p.active AND d.owner_id IS NULL AND d.publication_status='PUBLISHED' AND d.access_type='PAID'))
                """;
        var items = jdbc.sql(PRODUCT_SELECT + filter + " ORDER BY p.updated_at DESC,p.id LIMIT :size OFFSET :offset")
                .param("user",user).param("provider",provider).param("deck",deck).param("staff",staff)
                .param("size",size).param("offset",offset).query((rs,n) -> product(rs,checkout).product()).list();
        long total = jdbc.sql("SELECT count(*) FROM products p JOIN decks d ON d.id=p.deck_id " + filter)
                .param("deck",deck).param("staff",staff).query(Long.class).single();
        return new Page<>(items,page,size,total);
    }

    Optional<ProductRow> product(UUID user, UUID id, String provider, boolean checkout, boolean lock) {
        return jdbc.sql(PRODUCT_SELECT + " WHERE p.id=:id" + (lock ? " FOR UPDATE OF p" : ""))
                .param("id",id).param("user",user).param("provider",provider).query((rs,n) -> product(rs,checkout)).optional();
    }

    boolean paidSharedDeck(UUID deck) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM decks WHERE id=:id AND owner_id IS NULL AND access_type='PAID')")
                .param("id",deck).query(Boolean.class).single();
    }

    UUID createProduct(ProductWrite input, String currency) {
        return jdbc.sql("""
                INSERT INTO products(deck_id,name,price_minor,currency,active)
                VALUES (:deck,:name,:price,:currency,:active)
                ON CONFLICT (deck_id) DO NOTHING RETURNING id
                """).param("deck",input.deckId()).param("name",input.name().strip()).param("price",input.priceMinor())
                .param("currency",currency).param("active",input.active()).query(UUID.class).optional()
                .orElseThrow(() -> CommerceErrors.changed("Bộ thẻ này đã có sản phẩm."));
    }

    void updateProduct(UUID id, ProductWrite input, String currency) {
        jdbc.sql("""
                UPDATE products SET name=:name,price_minor=:price,currency=:currency,active=:active,
                    version=version+1,updated_at=now() WHERE id=:id
                """).param("id",id).param("name",input.name().strip()).param("price",input.priceMinor())
                .param("currency",currency).param("active",input.active()).update();
    }

    void saveProviderMapping(UUID id, String provider, String mapping) {
        if (mapping == null || mapping.isBlank()) {
            jdbc.sql("DELETE FROM product_provider_ids WHERE product_id=:id AND provider=:provider")
                    .param("id",id).param("provider",provider).update();
        } else {
            jdbc.sql("""
                    INSERT INTO product_provider_ids(product_id,provider,provider_product_id)
                    VALUES (:id,:provider,:mapping) ON CONFLICT (product_id,provider)
                    DO UPDATE SET provider_product_id=EXCLUDED.provider_product_id
                    """).param("id",id).param("provider",provider).param("mapping",mapping.strip()).update();
        }
    }

    void lockUser(UUID user) {
        jdbc.sql("SELECT user_id FROM user_settings WHERE user_id=:id FOR UPDATE")
                .param("id",user).query(UUID.class).single();
    }

    Optional<UUID> orderForRequest(UUID user, UUID request) {
        return jdbc.sql("SELECT order_id FROM order_requests WHERE user_id=:user AND request_id=:request")
                .param("user",user).param("request",request).query(UUID.class).optional();
    }

    Optional<UUID> pending(UUID user, UUID product, String provider) {
        return jdbc.sql("SELECT id FROM orders WHERE user_id=:user AND product_id=:product AND provider=:provider AND status='PENDING'")
                .param("user",user).param("product",product).param("provider",provider).query(UUID.class).optional();
    }

    UUID createOrder(UUID user, Product price, String provider) {
        return jdbc.sql("""
                INSERT INTO orders(user_id,product_id,product_name,provider,amount_minor,currency,status)
                VALUES (:user,:product,:name,:provider,:amount,:currency,'PENDING') RETURNING id
                """).param("user",user).param("product",price.id()).param("name",price.name()).param("provider",provider)
                .param("amount",price.priceMinor()).param("currency",price.currency()).query(UUID.class).single();
    }

    void recordRequest(UUID user, UUID request, UUID product, UUID order) {
        jdbc.sql("INSERT INTO order_requests(user_id,request_id,product_id,order_id) VALUES (:user,:request,:product,:order)")
                .param("user",user).param("request",request).param("product",product).param("order",order).update();
    }

    Optional<Order> order(UUID id, UUID user, boolean lock, String selectedProvider) {
        return jdbc.sql(ORDER_SELECT + """
                WHERE o.id=:id AND (CAST(:user AS uuid) IS NULL OR o.user_id=:user)
                """ + (lock ? " FOR UPDATE OF o" : "")).param("id",id).param("user",user).query((rs,n) -> order(rs,selectedProvider)).optional();
    }

    Page<Order> orders(UUID user, Status status, int page, int size, String selectedProvider) {
        long offset = Page.offset(page,size);
        String filter = """
                WHERE (CAST(:user AS uuid) IS NULL OR o.user_id=:user)
                  AND (CAST(:status AS text) IS NULL OR o.status=:status)
                """;
        String label=status == null ? null : status.name();
        var items = jdbc.sql(ORDER_SELECT + filter + " ORDER BY o.created_at DESC,o.id LIMIT :size OFFSET :offset")
                .param("user",user).param("status",label).param("size",size).param("offset",offset)
                .query((rs,n) -> order(rs,selectedProvider)).list();
        long total=jdbc.sql("SELECT count(*) FROM orders o " + filter).param("user",user).param("status",label)
                .query(Long.class).single();
        return new Page<>(items,page,size,total);
    }

    void orderStatus(UUID order, Status status) {
        jdbc.sql("UPDATE orders SET status=:status,updated_at=now() WHERE id=:id")
                .param("id",order).param("status",status.name()).update();
    }

    Optional<Payment> paymentForOrder(UUID orderId) {
        return jdbc.sql("SELECT * FROM payments WHERE order_id=:id").param("id",orderId)
                .query((rs,n) -> new Payment(uuid(rs,"id"),uuid(rs,"order_id"),rs.getString("provider"),
                        rs.getString("provider_transaction_id"),rs.getLong("amount_minor"),rs.getString("currency"),
                        Status.valueOf(rs.getString("status")))).optional();
    }

    Optional<Payment> payment(String provider, String reference) {
        return jdbc.sql("SELECT * FROM payments WHERE provider=:provider AND provider_transaction_id=:tx")
                .param("provider",provider).param("tx",reference).query((rs,n) -> new Payment(uuid(rs,"id"),uuid(rs,"order_id"),
                        provider,reference,rs.getLong("amount_minor"),rs.getString("currency"),Status.valueOf(rs.getString("status")))).optional();
    }

    UUID payment(Order order, String reference, boolean refunded) {
        return jdbc.sql("""
                INSERT INTO payments(order_id,provider,provider_transaction_id,amount_minor,currency,status,refunded_at)
                VALUES (:order,:provider,:tx,:amount,:currency,:status,CASE WHEN :refund THEN now() END)
                ON CONFLICT DO NOTHING RETURNING id
                """).param("order",order.id()).param("provider",order.provider()).param("tx",reference)
                .param("amount",order.amountMinor()).param("currency",order.currency())
                .param("status",refunded ? Status.REFUNDED.name() : Status.PAID.name()).param("refund",refunded)
                .query(UUID.class).optional().orElseThrow(() -> CommerceErrors.changed("Giao dịch đã được gắn với đơn khác."));
    }

    void grant(Order order, UUID payment) {
        jdbc.sql("""
                INSERT INTO entitlements(user_id,product_id,payment_id,status) VALUES (:user,:product,:payment,'ACTIVE')
                ON CONFLICT DO NOTHING
                """).param("user",order.userId()).param("product",order.productId()).param("payment",payment).update();
    }

    void refund(UUID payment) {
        jdbc.sql("UPDATE payments SET status='REFUNDED',refunded_at=now() WHERE id=:id AND status='PAID'")
                .param("id",payment).update();
        jdbc.sql("UPDATE entitlements SET status='REVOKED',revoked_at=now() WHERE payment_id=:id AND status='ACTIVE'")
                .param("id",payment).update();
    }

    boolean applyEvent(String provider, String event, UUID order) {
        int inserted=jdbc.sql("""
                INSERT INTO payment_events(provider,provider_event_id,order_id) VALUES (:provider,:event,:order)
                ON CONFLICT DO NOTHING
                """).param("provider",provider).param("event",event).param("order",order).update();
        if (inserted == 1) return true;
        var source=jdbc.sql("SELECT order_id FROM payment_events WHERE provider=:provider AND provider_event_id=:event")
                .param("provider",provider).param("event",event).query(UUID.class).single();
        if (!source.equals(order)) throw CommerceErrors.changed("Sự kiện đã được gắn với đơn khác.");
        return false;
    }

    Page<Entitlement> entitlements(UUID user, int page, int size) {
        long offset=Page.offset(page,size);
        long total=jdbc.sql("SELECT count(*) FROM entitlements WHERE user_id=:user").param("user",user).query(Long.class).single();
        var items=jdbc.sql("""
                SELECT p.deck_id,e.product_id,p.name,e.status,e.starts_at,e.revoked_at
                FROM entitlements e JOIN products p ON p.id=e.product_id WHERE e.user_id=:user
                ORDER BY e.starts_at DESC,e.id LIMIT :size OFFSET :offset
                """).param("user",user).param("size",size).param("offset",offset)
                .query((rs,n) -> new Entitlement(uuid(rs,"deck_id"),uuid(rs,"product_id"),rs.getString("name"),
                        rs.getString("status"),instant(rs,"starts_at"),instant(rs,"revoked_at"))).list();
        return new Page<>(items,page,size,total);
    }

    List<UUID> restoreIds(UUID user, String provider) {
        return jdbc.sql("""
                SELECT id FROM orders WHERE user_id=:user AND provider=:provider AND status IN ('PENDING','PAID')
                ORDER BY id
                """).param("user",user).param("provider",provider).query(UUID.class).list();
    }

    int activeCount(UUID user) {
        return jdbc.sql("SELECT count(*) FROM entitlements WHERE user_id=:user AND status='ACTIVE'")
                .param("user",user).query(Integer.class).single();
    }

    List<Revenue> revenue() {
        return jdbc.sql("""
                SELECT o.provider,o.currency,
                  coalesce(sum(p.amount_minor) FILTER (WHERE p.status IN ('PAID','REFUNDED')),0) AS gross,
                  coalesce(sum(p.amount_minor) FILTER (WHERE p.status='REFUNDED'),0) AS refunded,
                  count(*) FILTER (WHERE p.status='PAID') AS paid_count,
                  count(*) FILTER (WHERE p.status='REFUNDED') AS refund_count,
                  count(*) FILTER (WHERE o.status='PENDING') AS pending_count
                FROM orders o LEFT JOIN payments p ON p.order_id=o.id
                GROUP BY o.provider,o.currency ORDER BY o.provider,o.currency
                """).query((rs,n) -> new Revenue(rs.getString("provider"),rs.getString("currency"),rs.getLong("gross"),
                        rs.getLong("refunded"),rs.getLong("gross")-rs.getLong("refunded"),rs.getLong("paid_count"),
                        rs.getLong("refund_count"),rs.getLong("pending_count"))).list();
    }

    private static ProductRow product(ResultSet rs, boolean checkout) throws SQLException {
        boolean sellable=rs.getBoolean("sellable");
        return new ProductRow(new Product(uuid(rs,"id"),uuid(rs,"deck_id"),rs.getString("name"),
                rs.getLong("price_minor"),rs.getString("currency"),rs.getBoolean("active"),rs.getInt("version"),
                rs.getBoolean("purchased"),checkout && sellable && rs.getBoolean("active"),rs.getString("provider_product_id")),sellable);
    }

    private static Order order(ResultSet rs, String selectedProvider) throws SQLException {
        String provider=rs.getString("provider");
        Status status=Status.valueOf(rs.getString("status"));
        return new Order(uuid(rs,"id"),uuid(rs,"user_id"),uuid(rs,"product_id"),uuid(rs,"deck_id"),rs.getString("product_name"),
                provider,rs.getLong("amount_minor"),rs.getString("currency"),status,instant(rs,"created_at"),
                instant(rs,"updated_at"),"FAKE_DEMO".equals(selectedProvider) && selectedProvider.equals(provider) && status==Status.PENDING,
                "VNPAY_SANDBOX".equals(selectedProvider) && selectedProvider.equals(provider) && status==Status.PENDING
                        ? rs.getString("checkout_url") : null);
    }

    private static UUID uuid(ResultSet rs,String name) throws SQLException { return rs.getObject(name,UUID.class); }
    private static Instant instant(ResultSet rs,String name) throws SQLException {
        var value=rs.getObject(name,OffsetDateTime.class);
        return value == null ? null : value.toInstant();
    }
}
