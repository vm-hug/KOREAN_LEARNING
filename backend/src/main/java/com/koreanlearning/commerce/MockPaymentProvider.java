package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import java.time.Clock;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.simple.JdbcClient;

final class MockPaymentProvider implements PaymentProvider {
    private final JdbcClient jdbc;
    private final Clock clock;

    MockPaymentProvider(JdbcClient jdbc, Clock clock) { this.jdbc=jdbc; this.clock=clock; }

    @Override public String name() { return "FAKE_DEMO"; }

    @Override public void begin(Order order, String clientIp) {
        jdbc.sql("""
                INSERT INTO mock_checkouts(order_id,status,user_id,product_id,amount_minor,currency,expires_at)
                VALUES (:id,'PENDING',:user,:product,:amount,:currency,:expires)
                """).param("id",order.id()).param("user",order.userId()).param("product",order.productId())
                .param("amount",order.amountMinor()).param("currency",order.currency())
                .param("expires",OffsetDateTime.ofInstant(clock.instant(),ZoneOffset.UTC).plusMinutes(30)).update();
    }

    @Override public Confirmation verify(Order order) {
        return jdbc.sql("""
                SELECT *,CASE WHEN status='PENDING' AND expires_at<=:now THEN 'EXPIRED' ELSE status END AS effective_status
                FROM mock_checkouts WHERE order_id=:id
                """).param("id",order.id()).param("now",OffsetDateTime.ofInstant(clock.instant(),ZoneOffset.UTC))
                .query((rs,n) -> new Confirmation(rs.getObject("order_id",UUID.class),rs.getObject("user_id",UUID.class),
                        rs.getObject("product_id",UUID.class),rs.getString("transaction_id"),rs.getLong("amount_minor"),
                        rs.getString("currency"),Status.valueOf(rs.getString("effective_status"))))
                .optional().orElseThrow(CommerceErrors::missing);
    }

    void setOutcome(Order order, Status outcome) {
        var confirmed=verify(order);
        if (confirmed.status() == outcome) return;
        if (outcome == Status.REFUNDED ? confirmed.status() != Status.PAID : confirmed.status() != Status.PENDING) {
            throw CommerceErrors.changed("Giao dịch mô phỏng đã có kết quả. Hãy tải lại.");
        }
        jdbc.sql("UPDATE mock_checkouts SET status=:status,updated_at=now() WHERE order_id=:id")
                .param("id",order.id()).param("status",outcome.name()).update();
    }

    List<UUID> expiring() {
        return jdbc.sql("""
                SELECT m.order_id FROM mock_checkouts m JOIN orders o ON o.id=m.order_id
                WHERE o.status='PENDING' AND m.expires_at<=:now ORDER BY m.expires_at,m.order_id LIMIT 100
                """).param("now",OffsetDateTime.ofInstant(clock.instant(),ZoneOffset.UTC)).query(UUID.class).list();
    }
}
