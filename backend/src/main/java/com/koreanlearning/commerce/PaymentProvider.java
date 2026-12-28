package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import java.util.UUID;

interface PaymentProvider {
    record Confirmation(UUID orderId, UUID userId, UUID productId, String reference, long amountMinor,
                        String currency, Status status) {}

    String name();
    void begin(Order order, String clientIp);
    default void begin(Order order, String clientIp, ReturnChannel channel) { begin(order, clientIp); }
    Confirmation verify(Order order);
}
