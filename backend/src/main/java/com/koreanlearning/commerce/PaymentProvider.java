package com.koreanlearning.commerce;

import static com.koreanlearning.commerce.CommerceDtos.*;

import java.util.UUID;

interface PaymentProvider {
    record Confirmation(UUID orderId, UUID userId, UUID productId, String reference, long amountMinor,
                        String currency, Status status) {}

    String name();
    void begin(Order order, String clientIp);
    Confirmation verify(Order order);
}
