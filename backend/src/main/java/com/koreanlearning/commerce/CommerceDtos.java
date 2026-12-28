package com.koreanlearning.commerce;

import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.UUID;

final class CommerceDtos {
    enum Status { PENDING, PAID, FAILED, CANCELED, EXPIRED, REFUNDED }
    enum DemoOutcome { PAID, FAILED, CANCELED }
    enum ReturnChannel { WEB, MOBILE }

    record Product(UUID id, UUID deckId, String name, long priceMinor, String currency, boolean active,
                   int version, boolean purchased, boolean checkoutAvailable, String providerProductId) {}
    record ProductWrite(@NotNull UUID deckId, @NotBlank @Size(max=120) String name,
                        @Min(1) @Max(999_999_999) long priceMinor,
                        @NotBlank @Pattern(regexp="[A-Z]{3}") String currency, boolean active,
                        @Size(max=120) String providerProductId, @Positive Integer version) {}
    record Order(UUID id, UUID userId, UUID productId, UUID deckId, String productName, String provider,
                 long amountMinor, String currency, Status status, Instant createdAt, Instant updatedAt,
                 boolean demoCheckoutAvailable, String checkoutUrl) {}
    record NewOrder(@NotNull UUID requestId, @NotNull UUID productId, ReturnChannel returnChannel) {
        ReturnChannel channel() { return returnChannel == null ? ReturnChannel.WEB : returnChannel; }
    }
    record Verify(@NotNull UUID orderId) {}
    record DemoPayment(@NotNull DemoOutcome outcome) {}
    record Entitlement(UUID deckId, UUID productId, String productName, String status, Instant startsAt, Instant revokedAt) {}
    record RestoreResult(int checked, int active) {}
    record Revenue(String provider, String currency, long grossMinor, long refundedMinor, long netMinor, long paidCount,
                   long refundedCount, long pendingCount) {}
    record ProviderEvent(@NotBlank @Size(max=120) String eventId, @NotNull UUID orderId) {}
}
