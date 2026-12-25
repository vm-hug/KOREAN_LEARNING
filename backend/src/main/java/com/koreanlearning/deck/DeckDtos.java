package com.koreanlearning.deck;

import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.constraints.*;
import java.util.UUID;

final class DeckDtos {
    enum Direction { KO_VI, VI_KO }
    enum Access { FREE, PAID }
    enum Visibility { PRIVATE, PUBLIC, PUBLISHED_CATALOG }

    record Write(@NotBlank @Size(max=100) String title, @Size(max=600) String description,
                 @NotNull Level level, UUID categoryId, UUID coverMediaId, Access accessType,
                 Visibility visibility, Boolean allowCopy, Integer version) {}

    record Offer(UUID productId, long priceMinor, String currency) {}

    record Summary(UUID id, String title, String description, Level level, UUID categoryId, UUID coverMediaId,
                   Visibility visibility, Publication status, Access accessType, int version, int cardCount,
                   boolean owner, boolean editable, boolean canStudy, boolean allowCopy, boolean canCopy,
                   boolean saved, boolean favorite, boolean purchased, Offer offer) {}

    record Card(UUID id, UUID wordId, Direction direction, String front, String back, String exampleKo,
                String exampleVi, int position, boolean preview) {}

    record AddCard(UUID wordId, UUID meaningId, @NotNull Direction direction, @Size(max=250) String front,
                   @Size(max=250) String back, @Size(max=250) String exampleKo, @Size(max=250) String exampleVi,
                   boolean preview) {}
    record EditCard(@Min(0) Integer position, Boolean preview) {}
    record Stage(@NotNull Publication status) {}
    record Save(Boolean favorite) {}
}
